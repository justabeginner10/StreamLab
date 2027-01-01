import AVFoundation
import Testing
@testable import StreamLab

/// These play the real public streams, so they need internet.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct StreamPlaybackTests {
    init() { keepScreenAwake() }

    /// Waits for something to become true, checking ten times a second.
    private func wait(seconds: Double = 30, until condition: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    private func playing(_ stream: VideoStream) async throws -> PlayerEngine {
        let engine = PlayerEngine()
        engine.player.isMuted = true
        engine.load(stream.url)
        engine.play()
        try #require(try await wait { engine.phase == .playing && engine.currentTime > 0.5 })
        return engine
    }

    @Test func playsPausesAndSeeks() async throws {
        let engine = try await playing(.bigBuckBunny)
        #expect(engine.duration > 600)
        #expect(engine.bufferedUntil > engine.currentTime)

        engine.pause()
        #expect(try await wait { engine.phase == .paused })

        // Like dragging: many seeks at once, and only the last one counts.
        for second in stride(from: 10.0, through: 200, by: 10) { engine.seek(to: second, precise: false) }
        engine.seek(to: 300, precise: true)
        #expect(try await wait { abs(engine.player.currentTime().seconds - 300) < 0.1 })
        #expect(engine.currentTime == 300)
    }

    @Test func playsAgainAfterTheEnd() async throws {
        let engine = try await playing(.bigBuckBunny)
        engine.seek(to: engine.duration - 1, precise: true)
        #expect(try await wait { engine.phase == .ended })
        engine.play()
        #expect(try await wait { engine.phase == .playing && engine.currentTime > 0.2 && engine.currentTime < 10 })
    }

    @Test func reportsABrokenLinkAndRecovers() async throws {
        let engine = PlayerEngine()
        engine.load(VideoStream.missing.url)
        engine.play()
        #expect(try await wait { if case .failed = engine.phase { true } else { false } })
        engine.player.isMuted = true
        engine.load(VideoStream.bigBuckBunny.url)
        engine.play()
        #expect(try await wait { engine.phase == .playing })
    }

    @Test func listsAndCapsQualityLevels() async throws {
        let engine = PlayerEngine()
        let monitor = QualityMonitor()
        let asset = AVURLAsset(url: VideoStream.appleAdvanced.url)
        await monitor.loadLevels(of: asset)
        #expect(monitor.levels.count >= 3)
        let lowest = try #require(monitor.levels.first)

        engine.player.isMuted = true
        engine.load(asset)
        monitor.cap(try #require(engine.item), at: lowest)
        engine.play()
        #expect(try await wait { engine.phase == .playing && engine.currentTime > 3 })
        #expect(engine.item?.presentationSize.height == CGFloat(lowest.height))
    }

    @Test func switchesAudioAndSubtitles() async throws {
        let engine = try await playing(.appleTracks)
        let tracks = TrackSelector()
        await tracks.load(from: try #require(engine.item))
        #expect(tracks.audio.count == 2)
        // The stream lists eight, but four are forced subtitles. A real iPhone can
        // add one more, translated into the phone's language.
        #expect(Set(["en", "fr", "es", "ja"]).isSubset(of: tracks.subtitles.compactMap(\.language)))
        #expect(!tracks.subtitles.contains { $0.name.contains("Forced") })

        let audio = try #require(tracks.audio.last?.id)
        tracks.selectAudio(audio)
        #expect(tracks.selectedAudio == audio)

        let subtitle = try #require(tracks.subtitles.first?.id)
        tracks.selectSubtitles(subtitle)
        #expect(tracks.selectedSubtitles == subtitle)
        tracks.selectSubtitles(nil)
        #expect(tracks.selectedSubtitles == nil)
    }
}
