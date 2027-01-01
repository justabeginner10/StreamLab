import AVFoundation

/// The one answer to "what is the player doing?" that the screen needs.
///
/// AVPlayer spreads this over several properties: the item's `status`, the
/// player's `timeControlStatus`, an error and an end-of-video notification.
/// Combining them in one place keeps the views simple.
enum PlaybackPhase: Equatable, Sendable {
    case idle
    case loading
    case playing
    case paused
    case buffering
    case ended
    case failed(String)

    static func derive(
        itemStatus: AVPlayerItem.Status?,
        timeControl: AVPlayer.TimeControlStatus,
        didReachEnd: Bool,
        errorMessage: String?
    ) -> PlaybackPhase {
        guard let itemStatus else { return .idle }
        if itemStatus == .failed || errorMessage != nil {
            return .failed(errorMessage ?? "This video can't be played.")
        }
        if itemStatus == .unknown { return .loading }
        if didReachEnd { return .ended }

        switch timeControl {
        case .playing: return .playing
        case .paused: return .paused
        // We asked for playback, but there isn't enough video buffered yet.
        case .waitingToPlayAtSpecifiedRate: return .buffering
        @unknown default: return .paused
        }
    }
}
