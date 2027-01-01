import AVFoundation
import MediaPlayer

/// Connects a PlayerEngine to the lock screen, Control Center and headphones.
@MainActor
final class NowPlaying {
    private let engine: PlayerEngine
    private let title: String
    private var commandTargets: [(MPRemoteCommand, Any)] = []
    private var interruptionToken: (any NSObjectProtocol)?
    private var isRunning = false

    init(engine: PlayerEngine, title: String) {
        self.engine = engine
        self.title = title
    }

    /// Waits until iOS is ready to play sound, so start the video after this.
    func start() async throws {
        guard !isRunning else { return }
        isRunning = true
        do {
            try await AudioSession.shared.activate()
        } catch {
            isRunning = false
            throw error
        }
        // You may have left the lesson while we were waiting.
        guard isRunning else { return }

        // By default, AVPlayer pauses video when the app leaves the screen.
        engine.player.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible

        let center = MPRemoteCommandCenter.shared()
        center.skipForwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.preferredIntervals = [10]
        add(center.playCommand) { engine, _ in engine.play() }
        add(center.pauseCommand) { engine, _ in engine.pause() }
        add(center.togglePlayPauseCommand) { engine, _ in engine.togglePlay() }
        add(center.skipForwardCommand) { engine, _ in engine.skip(by: 10) }
        add(center.skipBackwardCommand) { engine, _ in engine.skip(by: -10) }
        add(center.changePlaybackPositionCommand) { engine, position in
            if let position { engine.seek(to: position, precise: true) }
        }
        observeInterruptions()
        update()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        for (command, target) in commandTargets { command.removeTarget(target) }
        commandTargets = []
        if let interruptionToken { NotificationCenter.default.removeObserver(interruptionToken) }
        interruptionToken = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        AudioSession.shared.deactivate()
    }

    /// Call when playback starts, stops or jumps. Not on every tick: the system
    /// moves the clock by itself from the position and the rate.
    func update() {
        guard isRunning else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: engine.currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: engine.phase == .playing ? Double(engine.player.rate) : 0,
        ]
        if engine.duration.isFinite { info[MPMediaItemPropertyPlaybackDuration] = engine.duration }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func add(
        _ command: MPRemoteCommand,
        action: @escaping @MainActor @Sendable (PlayerEngine, TimeInterval?) -> Void
    ) {
        // The system doesn't promise which thread this runs on, so copy what we
        // need from the event and move to the main actor.
        let target = command.addTarget { @Sendable [weak self] event in
            let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime
            Task { @MainActor [weak self] in
                guard let self else { return }
                action(engine, position)
                update()
            }
            return .success
        }
        commandTargets.append((command, target))
    }

    /// A phone call pauses AVPlayer by itself. Afterwards, iOS says whether it's
    /// polite to continue.
    private func observeInterruptions() {
        interruptionToken = NotificationCenter.default.addObserver(
            forName: AVAudioSession.resumptionRecommendationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let context = note.userInfo?[AVAudioSession.resumptionContextKey] as? AVAudioSession.ResumptionContext
            guard context?.recommendation == .shouldResume else { return }
            MainActor.assumeIsolated { self?.engine.play() }
        }
    }
}
