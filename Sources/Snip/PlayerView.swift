import AVKit
import SwiftUI

/// AVPlayerView with its native controls and trim bar.
struct PlayerContainer: NSViewRepresentable {
    let player: AVPlayer
    let cropOn: Bool

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .inline
        view.videoGravity = .resizeAspect
        view.showsFrameSteppingButtons = true
        view.showsFullScreenToggleButton = false
        view.allowsPictureInPicturePlayback = false
        AppModel.shared.playerView = view
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
        // While cropping, the controls step aside so the overlay maps onto the whole picture.
        let style: AVPlayerViewControlsStyle = cropOn ? .none : .inline
        if view.controlsStyle != style { view.controlsStyle = style }
        AppModel.shared.playerView = view
    }
}
