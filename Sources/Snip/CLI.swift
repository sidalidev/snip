import CoreMedia
import Foundation
import SnipCore

/// Headless mode, sharing the app's export and update code. Used by the tests.
///
///   Snip --export IN [--trim START-END] [--crop X,Y,W,H] OUT
///   Snip --verify-update ZIP SIG
///   Snip --check-update ZIP SIG VERSION
///   Snip --version
enum CLI {
    static func handles(_ args: [String]) -> Bool {
        guard let first = args.first else { return false }
        return ["--export", "--verify-update", "--check-update", "--version", "--help"].contains(first)
    }

    static func run(_ args: [String]) -> Int32 {
        switch args.first {
        case "--version":
            print(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
            return 0
        case "--export":
            return export(Array(args.dropFirst()))
        case "--verify-update":
            guard args.count == 3, let zip = try? Data(contentsOf: URL(fileURLWithPath: args[1])),
                  let sig = try? String(contentsOfFile: args[2], encoding: .utf8) else { return usage() }
            let ok = UpdateCheck.verifySignature(of: zip, signatureBase64: sig)
            print(ok ? "valid" : "invalid")
            return ok ? 0 : 1
        case "--check-update":
            guard args.count == 4, let sig = try? String(contentsOfFile: args[2], encoding: .utf8) else { return usage() }
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("snip-check-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: work) }
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                let app = try UpdateCheck.checkDownloaded(zip: URL(fileURLWithPath: args[1]), signature: sig,
                                                          expectedVersion: args[3], workFolder: work)
                print("ok: \(app.lastPathComponent) \(args[3])")
                return 0
            } catch {
                print("refused: \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
                return 1
            }
        default:
            return usage()
        }
    }

    private static func usage() -> Int32 {
        let text = """
        Usage:
          Snip --export IN [--trim START-END] [--crop X,Y,W,H] OUT
          Snip --verify-update ZIP SIG
          Snip --check-update ZIP SIG VERSION
          Snip --version
        Times are in seconds. The crop is in pixels of the upright picture, from the top left.

        """
        FileHandle.standardError.write(Data(text.utf8))
        return 2
    }

    private static func export(_ args: [String]) -> Int32 {
        var positional: [String] = []
        var trim: CMTimeRange?
        var crop: CGRect?
        var i = 0
        while i < args.count {
            switch args[i] {
            case "--trim":
                guard i + 1 < args.count else { return usage() }
                let parts = args[i + 1].split(separator: "-").compactMap { Double($0) }
                guard parts.count == 2, parts[1] > parts[0] else { return usage() }
                trim = CMTimeRange(start: CMTime(seconds: parts[0], preferredTimescale: 600),
                                   end: CMTime(seconds: parts[1], preferredTimescale: 600))
                i += 2
            case "--crop":
                guard i + 1 < args.count else { return usage() }
                let n = args[i + 1].split(separator: ",").compactMap { Double($0) }
                guard n.count == 4 else { return usage() }
                crop = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
                i += 2
            default:
                positional.append(args[i])
                i += 1
            }
        }
        guard positional.count == 2 else { return usage() }
        let source = URL(fileURLWithPath: positional[0])
        let destination = URL(fileURLWithPath: positional[1])
        try? FileManager.default.removeItem(at: destination)

        let job = ExportJob(source: source, destination: destination, trim: trim, crop: crop)
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var failure: Error?
        Task.detached {
            do { try await job.run { _ in } } catch { failure = error }
            done.signal()
        }
        done.wait()
        if let failure {
            FileHandle.standardError.write(Data("Export failed: \((failure as? LocalizedError)?.errorDescription ?? "\(failure)")\n".utf8))
            return 1
        }
        print(destination.path)
        return 0
    }
}
