import AVFoundation
import Foundation

/// What Snip knows about a video once it is loaded.
public struct VideoInfo: @unchecked Sendable {
    public let naturalSize: CGSize
    public let preferredTransform: CGAffineTransform
    public let displaySize: CGSize
    public let duration: CMTime
    public let frameDuration: CMTime
    public let isHEVC: Bool
    public let hasAudio: Bool

    public static func load(_ asset: AVAsset) async throws -> VideoInfo {
        let duration: CMTime
        let videoTracks: [AVAssetTrack]
        let audioTracks: [AVAssetTrack]
        do {
            duration = try await asset.load(.duration)
            videoTracks = try await asset.loadTracks(withMediaType: .video)
            audioTracks = try await asset.loadTracks(withMediaType: .audio)
        } catch {
            throw ExportError.unreadable
        }
        guard let track = videoTracks.first else { throw ExportError.noVideoTrack }
        let (natural, transform, fps, formats) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate, .formatDescriptions)
        let hevc = formats.contains { CMFormatDescriptionGetMediaSubType($0) == kCMVideoCodecType_HEVC }
        let frame = fps > 0 ? CMTime(value: 1, timescale: CMTimeScale(max(1, fps.rounded()))) : CMTime(value: 1, timescale: 30)
        return VideoInfo(naturalSize: natural, preferredTransform: transform,
                         displaySize: CropGeometry.displaySize(natural: natural, preferred: transform),
                         duration: duration, frameDuration: frame, isHEVC: hevc, hasAudio: !audioTracks.isEmpty)
    }
}

/// Errors worded for people, not for logs.
public enum ExportError: LocalizedError, Equatable {
    case unreadable
    case noVideoTrack
    case notAVideo
    case destinationExists
    case cannotWrite
    case diskFull
    case failed
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .unreadable: "Snip can't read this file. It may be damaged, still downloading, or in a format macOS doesn't play."
        case .noVideoTrack: "This file has no picture to trim or crop."
        case .notAVideo: "Snip opens videos only, such as .mov and .mp4 files."
        case .destinationExists: "A file with the export name already exists."
        case .cannotWrite: "Snip can't save next to the original. Check that the folder isn't read-only, then try again."
        case .diskFull: "There isn't enough free space on this disk to save the video."
        case .failed: "The export didn't finish. Try again, or try a slightly different crop."
        case .cancelled: "Export stopped."
        }
    }
}

/// One export: trim, crop, or both.
public final class ExportJob: @unchecked Sendable {
    public let source: URL
    public let destination: URL
    public let trim: CMTimeRange?
    /// Crop rectangle in display pixels (orientation applied, origin top left).
    public let crop: CGRect?

    private let lock = NSLock()
    private var session: AVAssetExportSession?
    private var cancelled = false

    public init(source: URL, destination: URL, trim: CMTimeRange?, crop: CGRect?) {
        self.source = source
        self.destination = destination
        self.trim = trim
        self.crop = crop
    }

    /// The extension the export will have: the source's for a lossless trim of mov/mp4/m4v, mp4 otherwise.
    public static func outputExtension(source: URL, cropping: Bool) -> String {
        if cropping { return "mp4" }
        let ext = source.pathExtension.lowercased()
        return ["mov", "mp4", "m4v"].contains(ext) ? ext : "mov"
    }

    /// "<name> (snip).<ext>", then "<name> (snip 2).<ext>" and so on, next to the source.
    public static func destination(for source: URL, cropping: Bool, fileManager: FileManager = .default) -> URL {
        let folder = source.deletingLastPathComponent()
        let name = source.deletingPathExtension().lastPathComponent
        let ext = outputExtension(source: source, cropping: cropping)
        var n = 1
        while true {
            let suffix = n == 1 ? "(snip)" : "(snip \(n))"
            let url = folder.appendingPathComponent("\(name) \(suffix).\(ext)")
            if !fileManager.fileExists(atPath: url.path) { return url }
            n += 1
        }
    }

    public func cancel() {
        let s = lock.withLock { () -> AVAssetExportSession? in
            cancelled = true
            return session
        }
        s?.cancelExport()
    }

    public func run(progress: @escaping @Sendable (Double) -> Void) async throws {
        let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let info = try await VideoInfo.load(asset)

        let full = CMTimeRange(start: .zero, duration: info.duration)
        var range = full
        if let trim {
            range = trim.intersection(full)
            if range.duration.seconds <= 0 { range = full }
        }

        let preset: String
        let fileType: AVFileType
        var composition: AVMutableVideoComposition?

        if let crop {
            let rect = CropGeometry.evenRect(crop, in: info.displaySize)
            guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.noVideoTrack }
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = full
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
            layer.setTransform(CropGeometry.cropTransform(natural: info.naturalSize, preferred: info.preferredTransform, crop: rect), at: .zero)
            instruction.layerInstructions = [layer]
            let c = AVMutableVideoComposition()
            c.renderSize = rect.size
            c.frameDuration = info.frameDuration
            c.instructions = [instruction]
            composition = c
            let compatible = await Self.compatiblePresets(asset)
            preset = info.isHEVC && compatible.contains(AVAssetExportPresetHEVCHighestQuality)
                ? AVAssetExportPresetHEVCHighestQuality : AVAssetExportPresetHighestQuality
            fileType = .mp4
        } else {
            preset = AVAssetExportPresetPassthrough
            switch destination.pathExtension.lowercased() {
            case "mp4": fileType = .mp4
            case "m4v": fileType = .m4v
            default: fileType = .mov
            }
        }

        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { throw ExportError.failed }
        session.outputURL = destination
        session.outputFileType = session.supportedFileTypes.contains(fileType) ? fileType : (session.supportedFileTypes.first ?? fileType)
        session.timeRange = range
        session.videoComposition = composition
        session.shouldOptimizeForNetworkUse = fileType == .mp4

        let stopEarly = lock.withLock { () -> Bool in
            self.session = session
            return cancelled
        }
        if stopEarly { throw ExportError.cancelled }

        if FileManager.default.fileExists(atPath: destination.path) { throw ExportError.destinationExists }

        let poller = Task {
            while !Task.isCancelled {
                progress(Double(session.progress))
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { done.resume() }
        }
        poller.cancel()

        switch session.status {
        case .completed:
            progress(1)
        case .cancelled:
            try? FileManager.default.removeItem(at: destination)
            throw ExportError.cancelled
        default:
            try? FileManager.default.removeItem(at: destination)
            throw Self.humanError(session.error)
        }
    }

    private static func compatiblePresets(_ asset: AVAsset) async -> [String] {
        await withCheckedContinuation { c in
            AVAssetExportSession.determineCompatibility(ofExportPreset: AVAssetExportPresetHEVCHighestQuality, with: asset, outputFileType: .mp4) { ok in
                c.resume(returning: ok ? [AVAssetExportPresetHEVCHighestQuality] : [])
            }
        }
    }

    static func humanError(_ error: Error?) -> ExportError {
        guard let error = error as NSError? else { return .failed }
        let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError
        let codes = [error.code, underlying?.code ?? 0]
        if codes.contains(NSFileWriteOutOfSpaceError) || codes.contains(Int(ENOSPC)) || codes.contains(AVError.diskFull.rawValue) { return .diskFull }
        if codes.contains(NSFileWriteNoPermissionError) || codes.contains(Int(EACCES)) || codes.contains(Int(EPERM)) { return .cannotWrite }
        if error.domain == AVFoundationErrorDomain, error.code == AVError.fileAlreadyExists.rawValue { return .destinationExists }
        return .failed
    }
}
