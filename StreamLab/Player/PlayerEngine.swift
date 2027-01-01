import AVFoundation
import Observation

/// Owns one AVPlayer and turns its many signals into simple values for SwiftUI.
///
/// The pieces to know:
/// - `AVURLAsset` is the video at a URL: its tracks, duration and quality levels.
/// - `AVPlayerItem` is one playback of that asset: buffer, position, errors.
/// - `AVPlayer` is the machine that plays an item: play, pause, rate, volume.
@MainActor
@Observable
final class PlayerEngine {
    @ObservationIgnored let player = AVPlayer()

    private(set) var phase: PlaybackPhase = .idle
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = .nan
    private(set) var bufferedUntil: Double = 0
    private(set) var item: AVPlayerItem?

    @ObservationIgnored private var asset: AVURLAsset?
    @ObservationIgnored private var itemObservations: [NSKeyValueObservation] = []
    @ObservationIgnored private var playerObservation: NSKeyValueObservation?
    @ObservationIgnored private var notificationTokens: [any NSObjectProtocol] = []
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var didReachEnd = false
    @ObservationIgnored private var playbackError: String?
    @ObservationIgnored private var pendingSeek: (time: Double, precise: Bool)?
    @ObservationIgnored private var isSeeking = false

    init() {
        observePlayer()
    }

    isolated deinit {
        // AVPlayer requires every periodic time observer to be removed.
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        removeItemObservers()
    }

    // MARK: Loading

    func load(_ url: URL, startAt time: Double = 0) {
        load(AVURLAsset(url: url), startAt: time)
    }

    func load(_ asset: AVURLAsset, startAt time: Double = 0) {
        removeItemObservers()
        self.asset = asset
        didReachEnd = false
        playbackError = nil
        pendingSeek = nil
        currentTime = time
        duration = .nan
        bufferedUntil = time

        let item = AVPlayerItem(asset: asset)
        self.item = item
        observe(item)
        player.replaceCurrentItem(with: item)
        if time > 0 { seek(to: time, precise: true) }
        refreshPhase()
    }

    /// A failed AVPlayerItem can never recover, so retrying means a new item.
    func retry() {
        guard let asset else { return }
        load(AVURLAsset(url: asset.url), startAt: currentTime)
        play()
    }

    // MARK: Controls

    func play() {
        if didReachEnd { seek(to: 0, precise: true) }
        player.play()
    }

    func pause() {
        player.pause()
    }

    func togglePlay() {
        // `.waiting` means play was already requested, so the button pauses.
        player.timeControlStatus == .paused ? play() : pause()
    }

    func skip(by seconds: Double) {
        seek(to: currentTime + seconds, precise: true)
    }

    /// Moves to a new position.
    ///
    /// Dragging the seek bar can ask for dozens of seeks a second. Starting each
    /// one cancels the last, and the picture freezes. Instead we run one seek at
    /// a time and remember only the newest target.
    ///
    /// `precise: false` lets the player stop at a nearby keyframe, which is much
    /// faster because a keyframe can be drawn without decoding its neighbours.
    func seek(to seconds: Double, precise: Bool) {
        let target = TimeMath.clamp(seconds, duration: duration)
        currentTime = target
        didReachEnd = false
        pendingSeek = (target, precise)
        refreshPhase()

        guard !isSeeking else { return }
        isSeeking = true
        Task { await runPendingSeeks() }
    }

    private func runPendingSeeks() async {
        while let next = pendingSeek {
            pendingSeek = nil
            let tolerance = next.precise ? CMTime.zero : CMTime(seconds: 2, preferredTimescale: 600)
            await player.seek(
                to: CMTime(seconds: next.time, preferredTimescale: 600),
                toleranceBefore: tolerance,
                toleranceAfter: tolerance
            )
        }
        isSeeking = false
    }

    // MARK: Observing

    private func observePlayer() {
        playerObservation = player.observe(\.timeControlStatus) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.refreshPhase() }
        }
        // Four updates a second is smooth enough for a seek bar.
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.timeDidChange(time.seconds) }
        }
    }

    private func observe(_ item: AVPlayerItem) {
        itemObservations = [
            item.observe(\.status) { [weak self] _, _ in
                Task { @MainActor [weak self] in self?.refreshPhase() }
            },
            item.observe(\.duration) { [weak self] _, _ in
                Task { @MainActor [weak self] in self?.refreshDuration() }
            },
            item.observe(\.loadedTimeRanges) { [weak self] _, _ in
                Task { @MainActor [weak self] in self?.refreshBuffer() }
            },
        ]

        let center = NotificationCenter.default
        notificationTokens = [
            center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.didReachEnd = true
                    self?.refreshPhase()
                }
            },
            center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main) { [weak self] note in
                let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? any Error
                let message = error?.localizedDescription ?? "Playback stopped early."
                MainActor.assumeIsolated {
                    self?.playbackError = message
                    self?.refreshPhase()
                }
            },
        ]
    }

    private func removeItemObservers() {
        itemObservations = []
        notificationTokens.forEach(NotificationCenter.default.removeObserver)
        notificationTokens = []
    }

    private func timeDidChange(_ seconds: Double) {
        // During a seek the player still reports the old position. Ignoring it
        // stops the seek bar from jumping backwards.
        guard !isSeeking, seconds.isFinite else { return }
        currentTime = seconds
        refreshBuffer()
    }

    private func refreshPhase() {
        phase = .derive(
            itemStatus: item?.status,
            timeControl: player.timeControlStatus,
            didReachEnd: didReachEnd,
            errorMessage: playbackError ?? item?.error?.localizedDescription
        )
    }

    private func refreshDuration() {
        duration = item?.duration.seconds ?? .nan
    }

    private func refreshBuffer() {
        let ranges = (item?.loadedTimeRanges ?? []).compactMap { value -> ClosedRange<Double>? in
            let range = value.timeRangeValue
            let (start, end) = (range.start.seconds, range.end.seconds)
            return start.isFinite && end.isFinite && start <= end ? start...end : nil
        }
        bufferedUntil = TimeMath.bufferedEnd(ranges: ranges, at: currentTime)
    }
}
