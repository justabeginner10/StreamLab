import AVKit
import Observation

/// Starts and stops the small floating video window.
@MainActor
@Observable
final class PictureInPicture: NSObject {
    private(set) var isPossible = false
    private(set) var isActive = false
    private(set) var errorMessage: String?
    let isSupported = AVPictureInPictureController.isPictureInPictureSupported()

    @ObservationIgnored private var controller: AVPictureInPictureController?
    @ObservationIgnored private var observation: NSKeyValueObservation?

    func attach(to layer: AVPlayerLayer) {
        guard isSupported, let controller = AVPictureInPictureController(playerLayer: layer) else { return }
        controller.delegate = self
        // Going to the Home Screen while playing starts PiP without a tap.
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        observation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] _, change in
            let possible = change.newValue ?? false
            Task { @MainActor [weak self] in self?.isPossible = possible }
        }
        self.controller = controller
    }

    func toggle() {
        errorMessage = nil
        isActive ? controller?.stopPictureInPicture() : controller?.startPictureInPicture()
    }
}

extension PictureInPicture: @MainActor AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        isActive = true
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        isActive = false
    }

    func pictureInPictureController(
        _ controller: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: any Error
    ) {
        errorMessage = error.localizedDescription
    }
}
