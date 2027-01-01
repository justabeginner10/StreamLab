import MediaPlayer
import Testing
@testable import StreamLab

/// One at a time, because the lock screen information is shared by the whole app.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct NowPlayingTests {
    private var shownTitle: String? {
        MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyTitle] as? String
    }

    @Test func showsTheTitleUntilStopped() async throws {
        let nowPlaying = NowPlaying(engine: PlayerEngine(), title: "Film")
        try await nowPlaying.start()
        #expect(shownTitle == "Film")
        nowPlaying.stop()
        #expect(shownTitle == nil)
        nowPlaying.update()
        #expect(shownTitle == nil)
    }

    @Test func leavingWhileStartingShowsNothing() async throws {
        let nowPlaying = NowPlaying(engine: PlayerEngine(), title: "Film")
        let starting = Task { try await nowPlaying.start() }
        await Task.yield()
        nowPlaying.stop()
        try await starting.value
        #expect(shownTitle == nil)
    }

    @Test func reopeningQuicklyStillWorks() async throws {
        for title in ["First", "Second", "Third"] {
            let nowPlaying = NowPlaying(engine: PlayerEngine(), title: title)
            try await nowPlaying.start()
            #expect(shownTitle == title)
            nowPlaying.stop()
        }
    }
}
