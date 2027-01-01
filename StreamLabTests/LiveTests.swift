import Foundation
import Testing
@testable import StreamLab

struct LiveMathTests {
    @Test func neverReportsANegativeDistance() {
        #expect(LiveMath.behind(position: 1_784.1, window: 0...1_782) == 0)
        #expect(LiveMath.behind(position: 1_700, window: 0...1_782) == 82)
    }

    @Test func allowsMoreForLongerSegments() {
        #expect(LiveMath.liveTolerance(recommended: 2.2) == 4)
        #expect(LiveMath.liveTolerance(recommended: 18) == 9)
    }

    @Test func leavesPeopleWhoRewoundAlone() {
        #expect(LiveMath.shouldCatchUp(wantsLive: true, behind: 60, tolerance: 4))
        #expect(!LiveMath.shouldCatchUp(wantsLive: false, behind: 60, tolerance: 4))
        #expect(!LiveMath.shouldCatchUp(wantsLive: true, behind: 10, tolerance: 4))
    }

    @Test func knowsWhenAPlaylistIsFinished() {
        let url = URL(string: "https://example.com/a.m3u8")!
        #expect(HLSPlaylist(text: "#EXTM3U\na.ts\n#EXT-X-ENDLIST\n", url: url).hasEnd)
        #expect(!HLSPlaylist(text: "#EXTM3U\na.ts\n", url: url).hasEnd)
    }
}

/// These play real live streams, so they need internet.
@MainActor
@Suite(.timeLimit(.minutes(2)))
struct LivePlaybackTests {
    init() { keepScreenAwake() }

    private func wait(seconds: Double = 30, until condition: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    /// Runs a live player for the length of a test, like a screen would.
    private func withLive(_ stream: VideoStream, _ body: (LivePlayer) async throws -> Void) async throws {
        let live = LivePlayer()
        live.engine.player.isMuted = true
        let screen = Task { await live.run(stream) }
        defer { screen.cancel() }
        try #require(try await wait { live.engine.phase == .playing && live.isAtLive })
        try await body(live)
    }

    @Test func neverLooksBehindWhileLoading() async throws {
        let live = LivePlayer()
        live.engine.player.isMuted = true
        let screen = Task { await live.run(.dwNews) }
        defer { screen.cancel() }
        var farthest = 0.0
        let started = try await wait {
            farthest = max(farthest, live.behind)
            return live.engine.phase == .playing && live.window != nil
        }
        #expect(started)
        #expect(farthest < 30)
    }

    @Test func rewindsAndReturnsToLive() async throws {
        try await withLive(.dwNews) { live in
            let window = try #require(live.window)
            #expect(window.upperBound - window.lowerBound > 600)

            live.skip(by: -120)
            #expect(!live.isAtLive)
            // Long enough for a wrong catch-up to happen.
            try await Task.sleep(for: .seconds(3))
            #expect(live.behind > 100)

            live.goLive()
            #expect(try await wait { live.isAtLive && live.engine.phase == .playing })
        }
    }

    @Test func catchesUpAfterFallingBehind() async throws {
        try await withLive(.unifiedLive) { live in
            live.pretendToFallBehind()
            let caughtUp = try await wait { live.events.contains { $0.text.contains("jumping to live") } }
            #expect(caughtUp)
            #expect(try await wait { live.isAtLive && live.engine.phase == .playing })
        }
    }

    @Test func reconnectsToLive() async throws {
        try await withLive(.unifiedLive) { live in
            live.isConnectionCut = true
            let isReconnecting = try await wait { if case .reconnecting = live.connection { true } else { false } }
            #expect(isReconnecting)
            live.isConnectionCut = false
            #expect(try await wait { live.connection == .fine && live.engine.phase == .playing && live.isAtLive })
            #expect(live.events.last?.text == "Back, and live")
        }
    }

    @Test func reconnectsToTheSameMomentAfterRewinding() async throws {
        try await withLive(.unifiedLive) { live in
            live.skip(by: -120)
            try await Task.sleep(for: .seconds(2))
            let before = try #require(live.broadcastDate)
            live.isConnectionCut = true
            #expect(try await wait { if case .reconnecting = live.connection { true } else { false } })
            live.isConnectionCut = false
            #expect(try await wait { live.connection == .fine && live.engine.phase == .playing })
            try await Task.sleep(for: .seconds(1))
            let after = try #require(live.broadcastDate)
            #expect(abs(after.timeIntervalSince(before)) < 15)
            #expect(!live.isAtLive)
        }
    }

    @Test func aLongerDistanceMeansALongerDelay() async throws {
        try await withLive(.lowLatency) { live in
            try await Task.sleep(for: .seconds(2))
            let automatic = try #require(live.delay)
            #expect(automatic < 10)
            live.distance = 12
            #expect(try await wait { (live.delay ?? 0) > automatic + 5 && live.engine.phase == .playing })
            #expect(live.isAtLive)
            // The stream itself adds a few seconds, but not more than that.
            #expect((live.delay ?? 0) < 20)

            live.distance = nil
            #expect(try await wait { (live.delay ?? 99) < automatic + 3 && live.engine.phase == .playing })
        }
    }

    @Test func leavingTheScreenStopsEverything() async throws {
        let live = LivePlayer()
        live.engine.player.isMuted = true
        let screen = Task { await live.run(.unifiedLive) }
        #expect(try await wait { live.engine.phase == .playing })
        screen.cancel()
        await screen.value
        #expect(live.engine.player.timeControlStatus == .paused)
    }
}
