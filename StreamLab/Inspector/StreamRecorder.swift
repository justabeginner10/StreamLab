import AVFoundation
import Observation

/// Listens to an AVPlayer and keeps what the inspector shows.
///
/// It uses three sources, because none of them has everything:
/// - AVFoundation's metrics: every download, quality switch and error.
/// - The access log: totals, speed and dropped frames.
/// - The playlist itself: which segment is on screen, and how the stream is built.
@MainActor
@Observable
final class StreamRecorder {
    private(set) var health = Health()
    private(set) var facts = StreamFacts()
    private(set) var position: SegmentPosition?
    private(set) var samples: [PlaybackSample] = []
    private(set) var downloads: [SegmentDownload] = []
    private(set) var log: [LogEntry] = []
    private(set) var isWaiting = false

    /// Ten minutes of samples, one per second.
    static let maximumSamples = 600
    static let maximumDownloads = 200
    static let maximumLogEntries = 2_000

    @ObservationIgnored private weak var player: AVPlayer?
    @ObservationIgnored private var item: AVPlayerItem?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var jumpToken: (any NSObjectProtocol)?
    /// Everything that belongs to the current video and must end with it.
    @ObservationIgnored private var itemTasks: [Task<Void, Never>] = []
    @ObservationIgnored private var timeline: [HLSPlaylist.Segment] = []

    @ObservationIgnored private var openedAt = ContinuousClock.now
    @ObservationIgnored private var lastTick = ContinuousClock.now
    @ObservationIgnored private var canMeasureStartup = false
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var lastStatus = AVPlayer.TimeControlStatus.paused
    @ObservationIgnored private var statusBeforeWait = AVPlayer.TimeControlStatus.paused
    @ObservationIgnored private var waitStart: ContinuousClock.Instant?
    @ObservationIgnored private var lastJump: ContinuousClock.Instant?
    @ObservationIgnored private var loggedErrors = 0
    @ObservationIgnored private var lastLoggedSegment: UInt64?
    @ObservationIgnored private var nextID = 0

    // MARK: Running

    /// Records until the surrounding task is cancelled.
    func run(_ player: AVPlayer) async {
        self.player = player
        observations = [
            player.observe(\.currentItem, options: [.initial, .new]) { [weak self] _, _ in
                // The first playlist is requested within milliseconds. When we're
                // already on the main thread, start listening without any detour.
                if Thread.isMainThread {
                    MainActor.assumeIsolated { self?.itemMayHaveChanged() }
                } else {
                    Task { @MainActor [weak self] in self?.itemMayHaveChanged() }
                }
            },
            player.observe(\.timeControlStatus) { [weak self] _, _ in
                Task { @MainActor [weak self] in self?.statusChanged() }
            },
        ]
        defer { stop() }
        while !Task.isCancelled {
            itemMayHaveChanged()
            await tick()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func stop() {
        observations = []
        endItem()
        player = nil
    }

    private func itemMayHaveChanged() {
        guard let player, player.currentItem !== item else { return }
        endItem()
        if let new = player.currentItem { begin(new, player: player) }
    }

    private func endItem() {
        itemTasks.forEach { $0.cancel() }
        itemTasks = []
        if let jumpToken { NotificationCenter.default.removeObserver(jumpToken) }
        jumpToken = nil
        item = nil
    }

    /// A new player item means a new video, a retry or a reconnect. The numbers
    /// start again, but the log goes on, so you can see what led up to it.
    private func begin(_ item: AVPlayerItem, player: AVPlayer) {
        self.item = item
        health = Health()
        facts = StreamFacts()
        position = nil
        samples = []
        downloads = []
        timeline = []
        isWaiting = false
        openedAt = .now
        lastTick = .now
        lastStatus = player.timeControlStatus
        // If it was already playing, we missed the start.
        canMeasureStartup = player.timeControlStatus != .playing
        hasStarted = !canMeasureStartup
        waitStart = nil
        lastJump = nil
        loggedErrors = 0
        lastLoggedSegment = nil

        let url = (item.asset as? AVURLAsset)?.url
        add(.playback, "Opened a stream", Self.safeText(url))
        jumpToken = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.timeJumpedNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.lastJump = .now }
        }
        listen(to: item)
        itemTasks.append(Task { await readAsset(item) })
        if let url { itemTasks.append(Task { await readPlaylists(url) }) }
    }

    // MARK: Every second

    private func tick() async {
        let now = ContinuousClock.now
        let elapsed = seconds(now - lastTick)
        lastTick = now
        guard let item, let player else { return }

        let events = await item.accessLog?.events ?? []
        let errors = await item.errorLog?.events ?? []
        // The video may have changed while we waited for the logs.
        guard item === self.item else { return }

        readAccessLog(events)
        readErrorLog(errors)
        health.hasFailed = item.status == .failed
        health.buffer = bufferAhead(of: item)

        let size = item.presentationSize
        let height = size.height > 0 ? Int(size.height) : nil
        if player.timeControlStatus == .playing {
            health.watched += elapsed
            if let height { health.timeAtHeight[height, default: 0] += elapsed }
            if let need = health.need {
                health.weightedBits += need * elapsed
                health.weightedTime += elapsed
            }
        }
        updatePosition(item)
        samples.append(PlaybackSample(
            id: takeID(),
            time: seconds(now - openedAt),
            buffer: health.buffer,
            speed: health.speed,
            need: health.need,
            height: height,
            // Before the first picture, the date points at the start of the window.
            delay: hasStarted && (facts.kind == .live || facts.kind == .lowLatency)
                ? item.currentDate().map { Date.now.timeIntervalSince($0) } : nil,
            isWaiting: isWaiting
        ))
        if samples.count > Self.maximumSamples { samples.removeFirst() }
        if facts.audioFormat == nil || facts.videoFormat == nil { await readTracks(item) }
    }

    private func readAccessLog(_ events: [AVPlayerItemAccessLogEvent]) {
        guard let last = events.last else { return }
        health.droppedFrames = events.reduce(0) { $0 + max(0, $1.numberOfDroppedVideoFrames) }
        health.bytes = events.reduce(0) { $0 + max(0, $1.numberOfBytesTransferred) }
        if last.observedBitrate > 0 { health.speed = last.observedBitrate }
        if last.indicatedBitrate > 0 { health.need = last.indicatedBitrate }
        if let server = last.serverAddress { facts.server = server }
    }

    private func readErrorLog(_ events: [AVPlayerItemErrorLogEvent]) {
        for event in events.dropFirst(loggedErrors) {
            let text = Self.safeText(event.errorComment ?? event.errorDomain)
            if Self.isOnlyAWarning(event.errorStatusCode) {
                add(.warning, "Mistake in the stream", "\(text). Viewers don't notice.")
            } else {
                health.errors += 1
                add(.problem, "Error \(event.errorStatusCode)", text)
            }
        }
        loggedErrors = events.count
    }

    /// AVPlayer also logs when a stream breaks its own promises. -12318 means that a
    /// segment is bigger than the playlist said. Playback isn't affected.
    nonisolated static func isOnlyAWarning(_ code: Int) -> Bool {
        code == -12318
    }

    private func bufferAhead(of item: AVPlayerItem) -> Double? {
        let now = item.currentTime().seconds
        guard now.isFinite else { return nil }
        let ranges = item.loadedTimeRanges.compactMap { value -> ClosedRange<Double>? in
            let (start, end) = (value.timeRangeValue.start.seconds, value.timeRangeValue.end.seconds)
            return start.isFinite && end.isFinite && start <= end ? start...end : nil
        }
        return max(0, TimeMath.bufferedEnd(ranges: ranges, at: now) - now)
    }

    private func updatePosition(_ item: AVPlayerItem) {
        let new: SegmentPosition? = if facts.kind == .vod {
            .find(at: item.currentTime().seconds, in: timeline)
        } else {
            item.currentDate().flatMap { .find(at: $0, in: timeline) }
        }
        // The position can be known before the first picture. It counts as shown,
        // and gets logged, only once playback has started.
        if let new, hasStarted, new.number != lastLoggedSegment {
            lastLoggedSegment = new.number
            let size = item.presentationSize
            let length = new.length.formatted(.number.precision(.fractionLength(1)))
            add(.onScreen, new.name(isLive: facts.kind != .vod), "\(length) s long, shown at \(Int(size.width)) × \(Int(size.height))")
        }
        position = new
    }

    // MARK: Play, wait, pause

    enum WaitReason { case starting, seeking, stall, resuming }

    /// Only a stall is the network's fault. Waiting is normal at the start, after
    /// a seek and after a pause.
    nonisolated static func waitReason(hasStarted: Bool, cameFrom: AVPlayer.TimeControlStatus, hasJumped: Bool) -> WaitReason {
        if !hasStarted { return .starting }
        if hasJumped { return .seeking }
        return cameFrom == .playing ? .stall : .resuming
    }

    private func statusChanged() {
        guard let player, item != nil, player.currentItem === item else { return }
        let status = player.timeControlStatus
        guard status != lastStatus else { return }
        let now = ContinuousClock.now

        if status == .waitingToPlayAtSpecifiedRate {
            waitStart = now
            statusBeforeWait = lastStatus
            isWaiting = true
        } else if let start = waitStart {
            finishWait(from: start, to: now, nowPlaying: status == .playing)
        }
        if status == .playing, !hasStarted { start(at: now) }
        else if status == .playing, lastStatus == .paused { add(.playback, "Playing") }
        if status == .paused { add(.playback, "Paused") }
        lastStatus = status
    }

    private func start(at now: ContinuousClock.Instant) {
        hasStarted = true
        guard canMeasureStartup else { return }
        let time = seconds(now - openedAt)
        health.startup = time
        add(.playback, "First picture", "After \(time.formatted(.number.precision(.fractionLength(2)))) s")
    }

    private func finishWait(from start: ContinuousClock.Instant, to end: ContinuousClock.Instant, nowPlaying: Bool) {
        waitStart = nil
        isWaiting = false
        let length = seconds(end - start)
        // The jump is often reported a moment before or after the wait begins.
        let hasJumped = lastJump.map { $0 > start - .seconds(1) } ?? false
        let text = "\(length.formatted(.number.precision(.fractionLength(2)))) s"
        switch Self.waitReason(hasStarted: hasStarted, cameFrom: statusBeforeWait, hasJumped: hasJumped) {
        case .starting: break
        case .seeking: add(.playback, "Ready after a seek", text)
        case .resuming: if nowPlaying { add(.playback, "Playing", "Ready after \(text)") }
        case .stall:
            health.stalls += 1
            health.stallTime += length
            add(.problem, "Stalled", "The buffer ran empty for \(text)")
        }
    }

    // MARK: AVFoundation's metrics

    /// One subscription per type. `allMetrics()` looks simpler, but in our tests
    /// it lost most of the events.
    private func listen(to item: AVPlayerItem) {
        follow(item.metrics(forType: AVMetricHLSMediaSegmentRequestEvent.self)) { $0.record($1) }
        follow(item.metrics(forType: AVMetricHLSPlaylistRequestEvent.self)) { $0.record($1) }
        follow(item.metrics(forType: AVMetricPlayerItemVariantSwitchEvent.self)) { $0.record($1) }
        follow(item.metrics(forType: AVMetricPlayerItemSeekDidCompleteEvent.self)) { recorder, event in
            recorder.add(.playback, "Seek finished", event.didSeekInBuffer ? "Already buffered, so no download" : "Needed new segments")
        }
    }

    private func follow<Event: AVMetricEvent>(
        _ events: AVMetrics<Event>,
        handle: @escaping @MainActor (StreamRecorder, Event) -> Void
    ) {
        // `immediate` subscribes now instead of at the next free moment.
        itemTasks.append(Task.immediate { [weak self] in
            do {
                for try await event in events {
                    guard let self, !Task.isCancelled else { return }
                    handle(self, event)
                }
            } catch {
                self?.add(.problem, "A metrics source stopped", Self.safeText(error.localizedDescription))
            }
        })
    }

    private func record(_ event: AVMetricHLSMediaSegmentRequestEvent) {
        let request = event.mediaResourceRequestEvent
        let transfer = request?.networkTransactionMetrics?.transactionMetrics.last
        let isAudio = event.mediaType == .audio
        let bytes = SegmentDownload.plausible(transfer?.countOfResponseBodyBytesReceived)
        let time = SegmentDownload.plausible(request.map { $0.responseEndTime.timeIntervalSince($0.requestStartTime) })
        let firstByte = SegmentDownload.plausible(request.map { $0.responseStartTime.timeIntervalSince($0.requestStartTime) })

        var details: [String] = []
        if let bytes { details.append(bytes.formatted(.byteCount(style: .file))) }
        if let time { details.append("\(Int(time * 1000)) ms") }
        if let firstByte { details.append("first byte after \(Int(firstByte * 1000)) ms") }
        if request?.wasReadFromCache == true { details.append("from cache") }
        let kind = isAudio ? "audio" : event.mediaType == .subtitle ? "subtitle" : "video"
        // A header has no picture or sound in it, so it doesn't belong in the chart.
        add(.segment, event.isMapSegment ? "Got a \(kind) header" : "Got a \(kind) segment",
            details.isEmpty ? "No details reported" : details.joined(separator: ", "))
        guard !event.isMapSegment, event.mediaType != .subtitle else { return }
        downloads.append(SegmentDownload(
            id: takeID(), isAudio: isAudio, length: event.segmentDuration,
            downloadTime: time, waitForFirstByte: firstByte, bytes: bytes
        ))
        if downloads.count > Self.maximumDownloads { downloads.removeFirst() }
    }

    private func record(_ event: AVMetricHLSPlaylistRequestEvent) {
        let kind = event.mediaType == .audio ? "audio" : event.mediaType == .subtitle ? "subtitle" : "video"
        add(.playlist, event.isMultivariantPlaylist ? "Got the main playlist" : "Got the \(kind) playlist")
    }

    private func record(_ event: AVMetricPlayerItemVariantSwitchEvent) {
        func name(_ variant: AVAssetVariant?) -> String? {
            guard let height = variant?.videoAttributes?.presentationSize.height, height > 0 else { return nil }
            let megabits = ((variant?.peakBitRate ?? 0) / 1_000_000).formatted(.number.precision(.fractionLength(1)))
            return "\(Int(height))p (\(megabits) Mbps)"
        }
        let to = name(event.toVariant) ?? "another level"
        if !event.didSucceed {
            add(.problem, "Couldn't switch to \(to)")
        } else if let from = name(event.fromVariant) {
            add(.quality, "Switched to \(to)", "From \(from)")
        } else {
            add(.quality, "Started at \(to)")
        }
    }

    // MARK: What the stream is made of

    private func readAsset(_ item: AVPlayerItem) async {
        let asset = item.asset
        if let asset = asset as? AVURLAsset, let variants = try? await asset.load(.variants) {
            guard item === self.item else { return }
            facts.levels = StreamFacts.levels(from: variants)
        }
        let audio = try? await asset.loadMediaSelectionGroup(for: .audible)
        let subtitles = try? await asset.loadMediaSelectionGroup(for: .legible)
        guard item === self.item else { return }
        // AVFoundation calls a track without a name "Unknown".
        facts.audio = audio?.options.map { $0.displayName == "Unknown" ? "Unnamed" : $0.displayName } ?? []
        facts.subtitles = subtitles?.options
            .filter { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }
            .map(\.displayName) ?? []
    }

    private func readTracks(_ item: AVPlayerItem) async {
        for track in item.tracks {
            guard let assetTrack = track.assetTrack,
                  let format = try? await assetTrack.load(.formatDescriptions).first,
                  item === self.item else { continue }
            let codec = StreamFacts.codecName(format.mediaSubType.rawValue)
            if assetTrack.mediaType == .video {
                facts.videoFormat = codec
            } else if assetTrack.mediaType == .audio, let sound = format.audioStreamBasicDescription {
                let rate = (sound.mSampleRate / 1000).formatted(.number.precision(.fractionLength(0...1)))
                let channels = switch sound.mChannelsPerFrame {
                case 1: "mono"
                case 2: "stereo"
                default: "\(sound.mChannelsPerFrame) channels"
                }
                facts.audioFormat = "\(codec), \(rate) kHz, \(channels)"
            }
        }
    }

    private func readPlaylists(_ url: URL) async {
        guard !url.isFileURL else {
            facts.kind = .file
            return
        }
        var level: URL?
        while !Task.isCancelled {
            var wait = 4.0
            do {
                if level == nil { level = try await HLSPlaylist.load(url).variants.first ?? url }
                let (playlist, connection) = try await PlaylistProbe.load(level ?? url)
                guard !Task.isCancelled else { return }
                timeline = playlist.timeline
                facts.read(playlist)
                facts.httpVersion = connection.httpVersion
                facts.tlsVersion = connection.tlsVersion
                // A finished playlist never changes. A live one needs reading again.
                if playlist.hasEnd { return }
                wait = max(4, playlist.targetDuration ?? 4)
            } catch {
                // AVPlayer reports real playback problems itself. This is only our
                // own copy of the playlist, so just try again.
            }
            try? await Task.sleep(for: .seconds(wait))
        }
    }

    // MARK: Log

    private func add(_ kind: LogKind, _ title: String, _ detail: String = "") {
        log.append(LogEntry(id: "\(takeID())", date: .now, kind: kind, title: title, detail: detail))
        if log.count > Self.maximumLogEntries { log.removeFirst(100) }
    }

    /// Web addresses can carry a login or token after the question mark, and logs
    /// get shared. So that part is always removed.
    nonisolated static func safeText(_ text: String) -> String {
        text.replacing(/\?[^\s"')]*/, with: "")
    }

    nonisolated static func safeText(_ url: URL?) -> String {
        guard let url else { return "" }
        return url.isFileURL ? url.lastPathComponent : safeText(url.absoluteString)
    }

    private func takeID() -> Int {
        nextID += 1
        return nextID
    }

    private func seconds(_ duration: Duration) -> Double {
        duration / .seconds(1)
    }
}
