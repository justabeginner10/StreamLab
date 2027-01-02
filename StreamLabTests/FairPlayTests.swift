import AVFoundation
import Testing
@testable import StreamLab

/// The real key exchange with Axinom's public server. FairPlay needs a real
/// device or a Mac, so the Simulator skips these.
@MainActor
@Suite(.enabled(if: FairPlaySupport.isAvailable), .timeLimit(.minutes(1)))
struct FairPlayTests {
    init() { keepScreenAwake() }

    private func wait(seconds: Double = 30, until condition: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    private func isPlaying(_ player: ProtectedPlayer, past time: Double = 2) -> Bool {
        player.engine.phase == .playing && player.engine.currentTime > time
    }

    private func makePlayer() -> ProtectedPlayer {
        let player = ProtectedPlayer()
        player.engine.player.isMuted = true
        return player
    }

    @Test func playsWithOneKey() async throws {
        let player = makePlayer()
        player.play(.fairPlayOneKey)
        #expect(try await wait { isPlaying(player) })
        #expect(player.keys?.requestedKeys.count == 1)
        #expect(player.keys?.acceptedKeys.count == 1)
        #expect(player.keys?.failure == nil)
    }

    /// The button for the manifest and playlist, while a protected stream plays.
    @Test(arguments: [ProtectedStream.fairPlayOneKey, .fairPlayThreeKeys, .hevcOneKey, .hevcThreeKeys])
    func showsThePlaylistThatIsPlaying(stream: ProtectedStream) async throws {
        let player = makePlayer()
        player.play(stream)
        #expect(try await wait { isPlaying(player) })
        let reader = PlaylistReader()
        var files: PlaylistReader.Files?
        // AVPlayer can take a moment longer to report which level it plays.
        for _ in 1...10 where files?.isPlayingLevel != true {
            await reader.load(from: player.engine.player)
            if case .loaded(let loaded) = reader.state { files = loaded }
            try await Task.sleep(for: .milliseconds(500))
        }
        let result = try #require(files)
        #expect(result.isPlayingLevel)
        #expect(result.playlist.lines.contains { $0.text.contains("skd://") })
    }

    @Test(arguments: [ProtectedStream.hevcOneKey, .hevcThreeKeys])
    func playsHEVC(stream: ProtectedStream) async throws {
        let player = makePlayer()
        player.play(stream)
        #expect(try await wait { isPlaying(player) })
    }

    @Test func neverAsksForTheHDKeyWhenLimited() async throws {
        let hd = "41baa599"
        let limited = makePlayer()
        limited.play(.fairPlayThreeKeys, maximumHeight: 480)
        #expect(try await wait { isPlaying(limited, past: 5) })
        #expect(limited.keys?.requestedKeys.contains { $0.hasPrefix(hd) } == false)

        // Normally AVPlayer picks the level, and it may stay low for a while even on
        // a fast network. The first level in this playlist is 1080p, so start there.
        limited.engine.pause()
        let free = makePlayer()
        free.play(.fairPlayThreeKeys)
        free.engine.item?.startsOnFirstEligibleVariant = true
        #expect(try await wait { free.keys?.acceptedKeys.contains { $0.hasPrefix(hd) } == true })
    }

    @Test func stopsAtOnceWhenTheTokenIsRefused() async throws {
        let player = makePlayer()
        player.play(KeyProblem.wrongToken.stream)
        #expect(try await wait { if case .failed = player.engine.phase { true } else { false } })
        let keys = try #require(player.keys)
        #expect(keys.failure?.contains("refused") == true)
        #expect(!keys.steps.contains { $0.title == "Trying again" })
    }

    @Test func triesAgainWhenTheServerIsUnreachable() async throws {
        let player = makePlayer()
        player.play(KeyProblem.serverUnreachable.stream)
        #expect(try await wait { if case .failed = player.engine.phase { true } else { false } })
        // Two extra tries each time AVPlayer asks, and it asks more than once.
        let tries = player.keys?.steps.count { $0.title == "Trying again" } ?? 0
        #expect(tries >= 2 && tries.isMultiple(of: 2))

        // Like Try Again after the problem is fixed.
        let failedKeys = player.keys
        player.retry()
        #expect(player.keys !== failedKeys)
        player.play(KeyProblem.none.stream)
        #expect(try await wait { isPlaying(player) })
    }

    @Test func explainsAMissingCertificate() async throws {
        let player = makePlayer()
        player.play(KeyProblem.missingCertificate.stream)
        #expect(try await wait { if case .failed = player.engine.phase { true } else { false } })
        #expect(player.keys?.failure == KeyError.notACertificate.errorDescription)
    }

    @Test func savedKeyReplacesTheServer() async throws {
        let store = KeyStore(folder: .temporaryDirectory.appending(path: UUID().uuidString))
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let key = OfflineKey(stream: .fairPlayOneKey, store: store, defaults: defaults)
        await key.save()
        #expect(try await wait { key.refresh(); return key.state == .saved })

        // With both servers unreachable, only the saved key can work.
        var offline = ProtectedStream.fairPlayOneKey
        offline.server.licenseURL = URL(string: "https://license.invalid/")!
        offline.server.certificateURL = URL(string: "https://certificate.invalid/")!
        let player = makePlayer()
        player.play(offline, store: store)
        #expect(try await wait { isPlaying(player) })
        #expect(player.keys?.steps.contains { $0.title == "Used the saved key" } == true)
        key.remove()
    }
}

/// Creating a FairPlay session in the Simulator crashes, so the lessons must not try.
@MainActor
@Suite(.enabled(if: !FairPlaySupport.isAvailable))
struct FairPlayInSimulatorTests {
    @Test func lessonsDoNothingInsteadOfCrashing() async {
        let player = ProtectedPlayer()
        player.play(.fairPlayOneKey)
        #expect(player.engine.phase == .idle)

        let key = OfflineKey(stream: .fairPlayOneKey)
        await key.save()
        #expect(key.state == .failed("FairPlay doesn't work in the Simulator."))
    }
}
