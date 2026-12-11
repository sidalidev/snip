import AppKit
import AVFoundation
import AVKit
import Observation
import SnipCore
import UniformTypeIdentifiers

struct Notice: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let message: String
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    enum ExportState: Equatable {
        case idle
        case running(Double)
        case saved(URL)
    }

    private(set) var url: URL?
    private(set) var player: AVPlayer?
    private(set) var info: VideoInfo?
    private(set) var loading = false

    var trimIn: CMTime?
    var trimOut: CMTime?
    private(set) var isTrimming = false

    private(set) var cropOn = false
    var crop: CGRect = .zero
    private(set) var aspect: AspectPreset = .free

    private(set) var exportState: ExportState = .idle
    var notice: Notice?

    @ObservationIgnored weak var playerView: AVPlayerView?
    @ObservationIgnored private var job: ExportJob?
    @ObservationIgnored private var savedClear: Task<Void, Never>?

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    var hasVideo: Bool { player != nil && info != nil }
    var isExporting: Bool { if case .running = exportState { true } else { false } }

    // MARK: Opening

    func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.allowsMultipleSelection = false
        panel.message = "Choose a video to trim or crop."
        panel.prompt = "Open"
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    func open(_ url: URL) {
        guard !isExporting else {
            notice = Notice(title: "An export is running", message: "Wait for it to finish, or cancel it, then open the next video.")
            return
        }
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
            ?? UTType(filenameExtension: url.pathExtension)
        guard let type, type.conforms(to: .movie) || type.conforms(to: .audiovisualContent) else {
            notice = Notice(title: "Snip can't open this file", message: ExportError.notAVideo.errorDescription ?? "")
            return
        }
        loading = true
        Task {
            let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            do {
                let info = try await VideoInfo.load(asset)
                self.player?.pause()
                self.url = url
                self.info = info
                self.player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                self.trimIn = nil
                self.trimOut = nil
                self.isTrimming = false
                self.cropOn = false
                self.aspect = .free
                self.crop = CropGeometry.fitted(ratio: nil, in: info.displaySize)
                self.exportState = .idle
                NSDocumentController.shared.noteNewRecentDocumentURL(url)
            } catch {
                self.notice = Notice(title: "Snip can't open this file",
                                     message: (error as? LocalizedError)?.errorDescription ?? ExportError.unreadable.errorDescription!)
            }
            self.loading = false
        }
    }

    // MARK: Playback

    func togglePlay() {
        guard let player else { return }
        if player.rate == 0 {
            let end = effectiveOut ?? duration
            let current = player.currentTime()
            if current >= end - frame || current < effectiveIn {
                player.seek(to: effectiveIn, toleranceBefore: .zero, toleranceAfter: .zero)
            }
            player.play()
        } else {
            player.pause()
        }
    }

    private var frame: CMTime { info?.frameDuration ?? CMTime(value: 1, timescale: 30) }

    func step(_ frames: Int) {
        guard let item = player?.currentItem else { return }
        player?.pause()
        item.step(byCount: frames)
    }

    // MARK: Trim

    var duration: CMTime { info?.duration ?? .zero }
    var effectiveIn: CMTime { liveTrim.0 ?? .zero }
    var effectiveOut: CMTime? { liveTrim.1 }

    /// While the trim bar is open, AVPlayerView keeps the range on the player item.
    private var liveTrim: (CMTime?, CMTime?) {
        if isTrimming, let item = player?.currentItem {
            return (item.reversePlaybackEndTime.isValid ? item.reversePlaybackEndTime : nil,
                    item.forwardPlaybackEndTime.isValid ? item.forwardPlaybackEndTime : nil)
        }
        return (trimIn, trimOut)
    }

    /// The range to export, or nil for the whole video.
    var trimRange: CMTimeRange? {
        let start = max(.zero, effectiveIn)
        let end = min(effectiveOut ?? duration, duration)
        guard end > start else { return nil }
        if start.seconds < 0.001 && abs((end - duration).seconds) < 0.001 { return nil }
        return CMTimeRange(start: start, end: end)
    }

    var trimSummary: String {
        let start = effectiveIn
        let end = min(effectiveOut ?? duration, duration)
        return "\(Self.clock(start)) to \(Self.clock(end))  ·  \(Self.clock(max(.zero, end - start)))"
    }

    func setIn() {
        guard let player, let item = player.currentItem else { return }
        let t = player.currentTime()
        guard t < (trimOut ?? duration) - frame else { NSSound.beep(); return }
        trimIn = t
        item.reversePlaybackEndTime = t
    }

    func setOut() {
        guard let player, let item = player.currentItem else { return }
        let t = player.currentTime()
        guard t > (trimIn ?? .zero) + frame else { NSSound.beep(); return }
        trimOut = t
        item.forwardPlaybackEndTime = t
    }

    func clearTrim() {
        trimIn = nil
        trimOut = nil
        player?.currentItem?.reversePlaybackEndTime = .invalid
        player?.currentItem?.forwardPlaybackEndTime = .invalid
    }

    var canTrim: Bool { hasVideo && !cropOn && !isTrimming && !isExporting }

    func beginTrim() {
        guard canTrim, let view = playerView, view.canBeginTrimming else { return }
        isTrimming = true
        view.beginTrimming { [weak self] _ in
            Task { @MainActor in
                guard let self, let item = self.player?.currentItem else { return }
                self.trimIn = item.reversePlaybackEndTime.isValid ? item.reversePlaybackEndTime : nil
                self.trimOut = item.forwardPlaybackEndTime.isValid ? item.forwardPlaybackEndTime : nil
                self.isTrimming = false
            }
        }
    }

    // MARK: Crop

    func toggleCrop() {
        guard hasVideo, !isTrimming, !isExporting else { return }
        cropOn.toggle()
        if cropOn, let info {
            player?.pause()
            if crop.width >= info.displaySize.width && crop.height >= info.displaySize.height && aspect == .free {
                let inset = CGRect(origin: .zero, size: info.displaySize).insetBy(dx: info.displaySize.width * 0.1, dy: info.displaySize.height * 0.1)
                crop = inset
            }
        }
    }

    func setAspect(_ preset: AspectPreset) {
        guard let info else { return }
        aspect = preset
        guard let ratio = preset.ratio(for: info.displaySize) else { return }
        // Keep the centre and as much of the current area as fits.
        let bounds = info.displaySize
        var w = min(crop.width, crop.height * ratio)
        w = max(w, min(bounds.width, bounds.height * ratio) * 0.5)
        var h = w / ratio
        let maxFit = CropGeometry.fitted(ratio: ratio, in: bounds)
        if w > maxFit.width || h > maxFit.height { w = maxFit.width; h = maxFit.height }
        var x = crop.midX - w / 2, y = crop.midY - h / 2
        x = min(max(0, x), bounds.width - w)
        y = min(max(0, y), bounds.height - h)
        crop = CGRect(x: x, y: y, width: w, height: h)
    }

    var aspectRatio: CGFloat? { info.flatMap { aspect.ratio(for: $0.displaySize) } }

    var exportCrop: CGRect? {
        guard cropOn, let info else { return nil }
        let r = CropGeometry.evenRect(crop, in: info.displaySize)
        if r.size == CropGeometry.evenRect(CGRect(origin: .zero, size: info.displaySize), in: info.displaySize).size { return nil }
        return r
    }

    var outputSize: CGSize {
        guard let info else { return .zero }
        return exportCrop?.size ?? info.displaySize
    }

    // MARK: Export

    func export() {
        guard let url, hasVideo, !isExporting else { return }
        let crop = exportCrop
        let range = trimRange
        if crop == nil && range == nil {
            notice = Notice(title: "Nothing to export yet",
                            message: "Set a start or end with I and O, use Trim, or turn on Crop, then export.")
            return
        }
        player?.pause()
        let destination = ExportJob.destination(for: url, cropping: crop != nil)
        let job = ExportJob(source: url, destination: destination, trim: range, crop: crop)
        self.job = job
        savedClear?.cancel()
        exportState = .running(0)
        Task {
            do {
                try await job.run { value in
                    Task { @MainActor in
                        if case .running = AppModel.shared.exportState { AppModel.shared.exportState = .running(value) }
                    }
                }
                exportState = .saved(destination)
                NSWorkspace.shared.activateFileViewerSelecting([destination])
                savedClear = Task {
                    try? await Task.sleep(nanoseconds: 8_000_000_000)
                    if !Task.isCancelled, case .saved = exportState { exportState = .idle }
                }
            } catch ExportError.cancelled {
                exportState = .idle
            } catch {
                exportState = .idle
                notice = Notice(title: "Export didn't finish",
                                message: (error as? LocalizedError)?.errorDescription ?? ExportError.failed.errorDescription!)
            }
            self.job = nil
            Updater.shared.exportFinished()
        }
    }

    func cancelExport() {
        job?.cancel()
    }

    // MARK: Formatting

    static func clock(_ time: CMTime) -> String {
        let s = max(0, time.seconds.isFinite ? time.seconds : 0)
        let minutes = Int(s) / 60
        let seconds = s - Double(minutes * 60)
        return String(format: "%d:%05.2f", minutes, seconds)
    }
}
