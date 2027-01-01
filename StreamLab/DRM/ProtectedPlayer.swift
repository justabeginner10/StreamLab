import AVFoundation
import Observation

/// Joins the player from Section 1 with a key loader.
@MainActor
@Observable
final class ProtectedPlayer {
    let engine = PlayerEngine()
    private(set) var keys: FairPlayKeyLoader?
    @ObservationIgnored private var reload: (() -> Void)?

    /// `file` plays a downloaded copy. `store` uses and saves offline keys.
    /// `maximumHeight` keeps AVPlayer away from levels that are taller.
    func play(
        _ stream: ProtectedStream,
        file: URL? = nil,
        store: KeyStore? = nil,
        maximumHeight: Double? = nil,
        startAt time: Double = 0
    ) {
        guard FairPlaySupport.isAvailable else { return }
        // A new loader each time, so that nothing is left from a failed try.
        let keys = FairPlayKeyLoader(server: stream.server, store: store)
        let asset = AVURLAsset(url: file ?? stream.video.url)
        keys.attach(to: asset)
        self.keys = keys
        engine.load(asset, startAt: time)
        if let maximumHeight {
            engine.item?.preferredMaximumResolution = CGSize(width: maximumHeight * 16 / 9, height: maximumHeight)
        }
        engine.play()
        reload = { [weak self] in
            guard let self else { return }
            play(stream, file: file, store: store, maximumHeight: maximumHeight, startAt: engine.currentTime)
        }
    }

    /// Lesson 16 switches between protected and plain streams.
    func playUnprotected(_ url: URL) {
        keys = nil
        engine.load(url)
        engine.play()
        reload = { [weak self] in self?.engine.retry() }
    }

    /// The engine's own retry knows nothing about keys, so DRM needs this one.
    func retry() {
        reload?()
    }
}
