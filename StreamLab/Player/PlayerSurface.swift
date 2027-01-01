import AVFoundation
import SwiftUI

/// Shows an AVPlayer's picture and nothing else: no buttons, no seek bar.
///
/// SwiftUI has no view for this, so we wrap a UIView whose backing layer is an
/// AVPlayerLayer. The layer draws video frames straight from the decoder.
struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    /// Lesson 5 needs the layer itself to start Picture in Picture.
    var onLayerCreated: (AVPlayerLayer) -> Void = { _ in }

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
        onLayerCreated(view.playerLayer)
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
    }
}

final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}
