import AVFoundation
import Foundation
import Testing
@testable import StreamLab

struct InspectorMathTests {
    private let url = URL(string: "https://example.com/a.m3u8")!

    @Test func placesSegmentsInTime() throws {
        let playlist = HLSPlaylist(text: """
        #EXTM3U
        #EXT-X-TARGETDURATION:6
        #EXT-X-MEDIA-SEQUENCE:10
        #EXT-X-PROGRAM-DATE-TIME:2027-01-01T10:00:00.500Z
        #EXTINF:6.0,
        a.ts
        #EXTINF:4.5,
        b.ts
        """, url: url)
        #expect(playlist.timeline.map(\.number) == [10, 11])
        #expect(playlist.timeline.map(\.start) == [0, 6])
        // Only the first has a date, so the second follows from it.
        let dates = playlist.timeline.compactMap(\.date)
        #expect(dates.count == 2)
        #expect(dates[1].timeIntervalSince(dates[0]) == 6)

        // VOD by position, live by date.
        let byTime = try #require(SegmentPosition.find(at: 7, in: playlist.timeline))
        #expect(byTime.number == 11 && byTime.index == 2 && byTime.elapsed == 1)
        let byDate = try #require(SegmentPosition.find(at: dates[0].addingTimeInterval(2), in: playlist.timeline))
        #expect(byDate.number == 10 && abs(byDate.elapsed - 2) < 0.001)
        #expect(SegmentPosition.find(at: 11, in: playlist.timeline) == nil)
        // Just past a live playlist, count on. Far past it, don't guess.
        let next = try #require(SegmentPosition.find(at: dates[1].addingTimeInterval(5), in: playlist.timeline))
        #expect(next.number == 12 && abs(next.elapsed - 0.5) < 0.001)
        #expect(SegmentPosition.find(at: dates[1].addingTimeInterval(60), in: playlist.timeline) == nil)
    }

    @Test func onlyAnEmptyBufferCountsAsAStall() {
        #expect(StreamRecorder.waitReason(hasStarted: false, cameFrom: .playing, hasJumped: false) == .starting)
        #expect(StreamRecorder.waitReason(hasStarted: true, cameFrom: .playing, hasJumped: true) == .seeking)
        #expect(StreamRecorder.waitReason(hasStarted: true, cameFrom: .paused, hasJumped: false) == .resuming)
        #expect(StreamRecorder.waitReason(hasStarted: true, cameFrom: .playing, hasJumped: false) == .stall)
    }

    @Test func ratesPlayback() {
        #expect(HealthRating(Health()).level == .measuring)

        var health = Health()
        health.startup = 1
        health.watched = 60
        health.speed = 20_000_000
        health.need = 2_000_000
        #expect(HealthRating(health).level == .good)

        health.startup = 3
        #expect(HealthRating(health).level == .fair)

        health.stalls = 1
        health.stallTime = 5
        let rating = HealthRating(health)
        #expect(rating.level == .poor)
        // The worst problem comes first.
        #expect(rating.reasons.first?.contains("waiting") == true)
        #expect(rating.reasons.count == 2)

        var failed = Health()
        failed.hasFailed = true
        #expect(HealthRating(failed).level == .poor)
    }

    @Test func namesSegmentsForPeople() {
        let position = SegmentPosition(number: 0, index: 1, count: 64, elapsed: 0, length: 10)
        #expect(position.name(isLive: false) == "Segment 1 of 64")
        #expect(StreamRecorder.isOnlyAWarning(-12318))
        #expect(!StreamRecorder.isOnlyAWarning(-12938))
    }

    @Test func rejectsImpossibleValues() {
        #expect(SegmentDownload.plausible(-820_507_127.0) == nil)
        #expect(SegmentDownload.plausible(0.25) == 0.25)
        #expect(SegmentDownload.plausible(Int64(-1)) == nil)
        #expect(SegmentDownload.plausible(Int64(500)) == 500)
    }

    @Test func sharedLogsLeaveOutSecretsInAddresses() {
        let entry = LogEntry(id: "1", date: .now, kind: .problem, title: "Failed",
                             detail: "https://example.com/a.m3u8?token=SECRET&user=me (404)")
        let text = LogReport(entries: [entry], health: Health(), facts: StreamFacts()).text
        #expect(text.contains("https://example.com/a.m3u8 (404)"))
        #expect(!text.contains("SECRET"))
        #expect(!text.contains("user=me"))
    }

    @Test func namesTheEncryption() {
        #expect(StreamFacts.encryptionName(nil) == "None")
        let aes = HLSPlaylist(text: "#EXT-X-KEY:METHOD=AES-128,URI=\"k\"", url: url).key
        #expect(StreamFacts.encryptionName(aes) == "AES-128, not DRM")
        let fairPlay = HLSPlaylist(text: "#EXT-X-KEY:METHOD=SAMPLE-AES,URI=\"skd://a\",KEYFORMAT=\"com.apple.streamingkeydelivery\"", url: url).key
        #expect(StreamFacts.encryptionName(fairPlay).hasPrefix("FairPlay"))
    }
}

/// These record real streams, so they need internet.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct StreamRecorderTests {
    init() { keepScreenAwake() }

    private func wait(seconds: Double = 30, until condition: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    private func withRecording(_ url: URL, _ body: (StreamRecorder, PlayerEngine) async throws -> Void) async throws {
        let engine = PlayerEngine()
        engine.player.isMuted = true
        let recorder = StreamRecorder()
        let recording = Task { await recorder.run(engine.player) }
        defer { recording.cancel() }
        engine.load(url)
        engine.play()
        let hasData = try await wait { recorder.health.watched > 3 && recorder.position != nil && !recorder.downloads.isEmpty }
        try #require(hasData)
        try await body(recorder, engine)
    }

    @Test func alwaysKnowsTheConnection() async throws {
        // Twice, because the second answer used to come from the cache, which
        // knows nothing about the connection.
        for _ in 1...2 {
            let connection = try await PlaylistProbe.load(VideoStream.bigBuckBunny.url).1
            #expect(connection.httpVersion != nil)
            #expect(connection.tlsVersion != nil)
        }
    }

    @Test func recordsAFilm() async throws {
        try await withRecording(VideoStream.bigBuckBunny.url) { recorder, engine in
            let startup = try #require(recorder.health.startup)
            #expect(startup > 0 && startup < 20)
            #expect(recorder.health.speed != nil && recorder.health.need != nil)
            #expect(recorder.health.stalls == 0)
            #expect(recorder.facts.kind == .vod)
            #expect(recorder.facts.levels.count == 5)
            #expect(recorder.facts.encryption == "None")
            #expect(recorder.facts.httpVersion != nil)
            #expect(recorder.samples.count >= 3)
            #expect(recorder.downloads.contains { $0.bytes != nil && $0.downloadTime != nil })
            for kind in [LogKind.onScreen, .playback, .segment, .playlist] {
                #expect(recorder.log.contains { $0.kind == kind }, "\(kind) is missing")
            }

            // Waiting after a seek must not look like a stall.
            engine.seek(to: 400, precise: true)
            let moved = try await wait { engine.phase == .playing && (recorder.position?.index ?? 0) > 30 }
            #expect(moved)
            #expect(recorder.health.stalls == 0)
        }
    }

    @Test func recordsLive() async throws {
        try await withRecording(VideoStream.unifiedLive.url) { recorder, _ in
            #expect(recorder.facts.kind == .live)
            let delay = try #require(recorder.samples.last?.delay)
            #expect(delay > 0 && delay < 60)
            // No false spike from before the first picture.
            #expect((recorder.samples.compactMap(\.delay).max() ?? 0) < 60)
            let first = try #require(recorder.position?.number)
            let advanced = try await wait { (recorder.position?.number ?? 0) > first }
            #expect(advanced)
        }
    }

    @Test func recognisesLowLatencyAndEncryption() async throws {
        try await withRecording(VideoStream.lowLatency.url) { recorder, _ in
            #expect(recorder.facts.kind == .lowLatency)
            #expect(recorder.facts.partLength != nil)
            try await Task.sleep(for: .milliseconds(10))
        }
        try await withRecording(VideoStream.oceansAES.url) { recorder, _ in
            #expect(recorder.facts.encryption == "AES-128, not DRM")
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func startsAgainForANewVideo() async throws {
        try await withRecording(VideoStream.bigBuckBunny.url) { recorder, engine in
            let logged = recorder.log.count
            engine.load(VideoStream.missing.url)
            engine.play()
            let failed = try await wait { recorder.health.hasFailed }
            #expect(failed)
            #expect(recorder.health.watched == 0)
            #expect(HealthRating(recorder.health).level == .poor)
            // The log goes on, so you can see what came before.
            #expect(recorder.log.count > logged)
        }
    }
}

/// The inspector with a protected stream. FairPlay needs a real device.
@MainActor
@Suite(.enabled(if: FairPlaySupport.isAvailable), .timeLimit(.minutes(1)))
struct ProtectedStreamRecorderTests {
    init() { keepScreenAwake() }

    @Test func recordsAProtectedStream() async throws {
        let player = ProtectedPlayer()
        player.engine.player.isMuted = true
        let recorder = StreamRecorder()
        let recording = Task { await recorder.run(player.engine.player) }
        defer { recording.cancel() }
        player.play(.fairPlayOneKey)

        let deadline = ContinuousClock.now + .seconds(30)
        while ContinuousClock.now < deadline, recorder.health.watched < 5 || recorder.position == nil {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(recorder.health.watched >= 5)
        #expect(recorder.health.startup != nil)
        #expect(recorder.position != nil)
        #expect(!recorder.downloads.isEmpty)
        #expect(recorder.facts.encryption?.hasPrefix("FairPlay") == true)
        #expect(recorder.facts.videoFormat != nil)

        // The lesson's own DRM steps end up in the same log, in order.
        let steps = try #require(player.keys?.steps.map(\.logEntry))
        let log = LogReport.merged(recorder.log, steps)
        #expect(log.contains { $0.kind == .key && $0.title == "Key accepted" })
        #expect(log.map(\.date) == log.map(\.date).sorted())
        let text = LogReport(entries: log, health: recorder.health, facts: recorder.facts).text
        #expect(!text.contains("eyJ"), "The shared log contains a token")
        print("PHONE", recorder.facts.videoFormat ?? "-", recorder.facts.audioFormat ?? "-", "dropped", recorder.health.droppedFrames,
              "startup", recorder.health.startup ?? -1, "errors", recorder.health.errors, HealthRating(recorder.health))
    }
}
