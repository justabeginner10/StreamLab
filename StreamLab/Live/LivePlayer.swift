import AVFoundation
import Network
import Observation

struct LiveEvent: Identifiable, Equatable, Sendable {
    let id: Int
    let time: Date
    let text: String
}

/// Adds what live needs on top of the player from Section 1: a moving window,
/// Go Live, and recovery.
@MainActor
@Observable
final class LivePlayer {
    enum Connection: Equatable {
        case fine
        case reconnecting(attempt: Int)
        case gaveUp
    }

    let engine = PlayerEngine()

    /// The part of the stream you can move around in. Both ends keep moving.
    private(set) var window: ClosedRange<Double>?
    private(set) var behind: Double = 0
    private(set) var isAtLive = false
    /// When the picture on screen was broadcast.
    private(set) var broadcastDate: Date?
    /// The phone's clock minus the broadcast time.
    private(set) var delay: Double?
    private(set) var recommendedDistance: Double?
    private(set) var connection = Connection.fine
    private(set) var events: [LiveEvent] = []

    /// Lesson 15: how far from live to stay. `nil` leaves it to AVPlayer.
    var distance: Double? {
        didSet { if distance != oldValue { needsDistanceUpdate = true } }
    }

    /// Lesson 14: pretends that the stream can't be reached.
    var isConnectionCut = false {
        didSet {
            guard isConnectionCut != oldValue else { return }
            if isConnectionCut { open() } else { shouldTryNow = true }
        }
    }

    @ObservationIgnored private var stream: VideoStream?
    /// What the viewer is trying to do. Recovery depends on it.
    @ObservationIgnored private var wantsLive = true
    @ObservationIgnored private var isPausedByViewer = false
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var bufferingSince: ContinuousClock.Instant?
    @ObservationIgnored private var shouldTryNow = false
    @ObservationIgnored private var needsDistanceUpdate = false
    /// How many more times to check that we reached the new distance.
    @ObservationIgnored private var settlingChecks = 0

    // MARK: Running

    /// Plays a stream and looks after it until the surrounding task is cancelled.
    /// Everything happens in this one loop, so leaving the screen ends it all.
    func run(_ stream: VideoStream) async {
        self.stream = stream
        wantsLive = true
        isPausedByViewer = false
        connection = .fine
        events = []
        broadcastDate = nil
        open()

        let networkWatch = Task { await watchNetwork() }
        defer {
            networkWatch.cancel()
            engine.pause()
        }
        while !Task.isCancelled {
            refresh()
            if isConnectionLost { await reconnect() }
            catchUpIfNeeded()
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private func open() {
        guard let stream else { return }
        window = nil
        hasStarted = false
        bufferingSince = nil
        needsDistanceUpdate = distance != nil
        settlingChecks = 0
        engine.load(isConnectionCut ? VideoStream.missing.url : stream.url)
        if !isPausedByViewer { engine.play() }
    }

    private func refresh() {
        guard let item = engine.item else { return }
        trackBuffering()

        // Until playback starts, AVPlayer reports position 0. In a live window
        // that looks like being as far behind as possible, so wait.
        if engine.phase == .playing || engine.phase == .paused { hasStarted = true }
        guard hasStarted else { return }

        if let range = item.seekableTimeRanges.last?.timeRangeValue,
           range.start.isNumeric, range.end.isNumeric, range.duration.seconds > 0 {
            window = range.start.seconds...range.end.seconds
        }
        let recommended = item.recommendedTimeOffsetFromLive
        recommendedDistance = recommended.isNumeric ? recommended.seconds : nil
        if let date = item.currentDate() {
            broadcastDate = date
            delay = Date.now.timeIntervalSince(date)
        }
        applyDistanceIfNeeded(to: item)
        refreshPosition()
        if settlingChecks > 0 {
            settlingChecks -= 1
            if !isAtLive { goLive() }
        }
    }

    private func refreshPosition() {
        guard let window else { return }
        behind = LiveMath.behind(position: engine.currentTime, window: window)
        isAtLive = behind <= tolerance
        // Reaching the live end by any route means the viewer wants live again.
        if isAtLive, engine.phase == .playing { wantsLive = true }
    }

    // MARK: Viewer actions

    func togglePlay() {
        if engine.player.timeControlStatus == .paused {
            isPausedByViewer = false
            engine.play()
        } else {
            isPausedByViewer = true
            wantsLive = false
            settlingChecks = 0
            engine.pause()
        }
    }

    func seek(to time: Double, precise: Bool) {
        guard let window else { return }
        wantsLive = false
        settlingChecks = 0
        engine.seek(to: min(max(time, window.lowerBound), window.upperBound), precise: precise)
        refreshPosition()
    }

    func skip(by seconds: Double) {
        seek(to: engine.currentTime + seconds, precise: true)
    }

    func goLive() {
        guard let window else { return }
        wantsLive = true
        isPausedByViewer = false
        engine.seek(to: window.upperBound, precise: false)
        engine.play()
        refreshPosition()
    }

    /// Try Again, after we stopped trying.
    func retry() {
        connection = .fine
        open()
    }

    /// Lesson 14: what a long stall does to someone who is watching live.
    func pretendToFallBehind() {
        guard let window else { return }
        log("Fell 60 seconds behind")
        engine.seek(to: window.upperBound - 60, precise: false)
    }

    // MARK: Staying live

    private var tolerance: Double {
        LiveMath.liveTolerance(recommended: recommendedDistance ?? 0)
    }

    private func catchUpIfNeeded() {
        guard engine.phase == .playing,
              LiveMath.shouldCatchUp(wantsLive: wantsLive, behind: behind, tolerance: tolerance) else { return }
        log("\(Int(behind)) seconds behind, so jumping to live")
        goLive()
    }

    private func applyDistanceIfNeeded(to item: AVPlayerItem) {
        // The recommended distance is known only after the playlist has loaded.
        guard needsDistanceUpdate, let recommendedDistance, window != nil else { return }
        needsDistanceUpdate = false
        item.configuredTimeOffsetFromLive = CMTime(seconds: distance ?? recommendedDistance, preferredTimescale: 600)
        // With this on, AVPlayer keeps the distance by itself after a stall.
        item.automaticallyPreservesTimeOffsetFromLive = distance != nil
        // AVPlayer now moves the end of the window to match. On a busy phone that
        // can take a few seconds, so look several times.
        settlingChecks = 8
    }

    // MARK: Reconnecting

    private func trackBuffering() {
        switch engine.phase {
        case .loading, .buffering: bufferingSince = bufferingSince ?? .now
        default: bufferingSince = nil
        }
    }

    private var isConnectionLost: Bool {
        guard connection == .fine else { return false }
        if case .failed = engine.phase { return true }
        guard let bufferingSince else { return false }
        return ContinuousClock.now - bufferingSince > .seconds(LiveMath.stallLimit)
    }

    private func reconnect() async {
        // Seconds start again in a new player item, so remember a date.
        let returnDate = wantsLive ? nil : broadcastDate
        log("Lost the connection")

        for (index, wait) in LiveMath.reconnectWaits.enumerated() {
            connection = .reconnecting(attempt: index + 1)
            await waitForRetry(seconds: wait)
            if Task.isCancelled { return }
            log("Try \(index + 1)")
            open()
            guard await becomesPlayable() else { continue }

            if let returnDate { await goBack(to: returnDate) }
            connection = .fine
            log(returnDate == nil ? "Back, and live" : "Back where you were")
            return
        }
        guard !Task.isCancelled else { return }
        connection = .gaveUp
        log("Gave up. Try Again starts over.")
    }

    /// Ends early if iOS says the network is back.
    private func waitForRetry(seconds: Double) async {
        shouldTryNow = false
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end, !shouldTryNow, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func becomesPlayable() async -> Bool {
        let end = ContinuousClock.now + .seconds(8)
        while ContinuousClock.now < end, !Task.isCancelled {
            switch engine.phase {
            case .playing, .paused: return true
            case .failed: return false
            default: try? await Task.sleep(for: .milliseconds(100))
            }
        }
        return false
    }

    private func goBack(to date: Date) async {
        // If that moment has left the window, AVPlayer goes to the nearest one.
        _ = await engine.item?.seek(to: date)
        refresh()
    }

    private func watchNetwork() async {
        var wasOnline = true
        for await path in NWPathMonitor() {
            let isOnline = path.status == .satisfied
            if isOnline, !wasOnline {
                log("The network is back")
                shouldTryNow = true
            } else if !isOnline, wasOnline {
                log("The network is gone")
            }
            wasOnline = isOnline
        }
    }

    private func log(_ text: String) {
        events.append(LiveEvent(id: events.count, time: .now, text: text))
    }
}
