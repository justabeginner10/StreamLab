import AVFoundation
import Testing
@testable import StreamLab

struct PlaylistTextTests {
    private let url = URL(string: "https://example.com/video/main.m3u8")!

    @Test func readsTheLevels() {
        let manifest = HLSPlaylist(text: """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=800000,CODECS="avc1.42000d,mp4a.40.2",RESOLUTION=640x360
        low/index.m3u8
        #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=50000,BANDWIDTH=64000,CODECS="mp4a.40.2"
        sound.m3u8
        """, url: url)
        #expect(manifest.levels == [
            .init(url: URL(string: "https://example.com/video/low/index.m3u8")!, bandwidth: 800_000, resolution: "640x360"),
            .init(url: URL(string: "https://example.com/video/sound.m3u8")!, bandwidth: 64000, resolution: nil),
        ])
    }

    @Test func keepsEveryLineAndNumbersIt() {
        let text = PlaylistText(HLSPlaylist(text: "#EXTM3U\r\n\r\n## made by hand\r\n#EXTINF:6,\r\none.ts\r\n", url: url))
        #expect(text.lines.map(\.id) == [1, 2, 3, 4, 5])
        #expect(text.lines.map(\.text) == ["#EXTM3U", "", "## made by hand", "#EXTINF:6,", "one.ts"])
        #expect(text.lines.map(\.kind) == [.tag, .comment, .comment, .tag, .address])
    }

    @Test func recognizesAnErrorPage() {
        #expect(HLSPlaylist(text: "#EXTM3U\na.ts", url: url).isPlaylist)
        #expect(!HLSPlaylist(text: "<html>Not found</html>", url: url).isPlaylist)
        #expect(!HLSPlaylist(text: "", url: url).isPlaylist)
    }
}

@MainActor
@Suite(.serialized, .timeLimit(.minutes(2)))
struct PlaylistReaderTests {
    @Test func opensTheLevelThatIsPlaying() async throws {
        let files = try await PlaylistReader.files(at: VideoStream.bigBuckBunny.url, playing: 460_560)
        #expect(files.levelName == "512x288")
        #expect(files.isPlayingLevel)
        #expect(files.manifest.lines.contains { $0.text.contains("#EXT-X-STREAM-INF") })
        #expect(files.playlist.lines.contains { $0.text.contains("#EXTINF") })
        #expect(files.playlist.lines.last?.text == "#EXT-X-ENDLIST")
    }

    @Test func startsWithTheFirstLevel() async throws {
        let files = try await PlaylistReader.files(at: VideoStream.bigBuckBunny.url, playing: nil)
        #expect(files.levelName == "1280x720")
        #expect(!files.isPlayingLevel)
    }

    /// Only the segments are encrypted. Anyone can read the text, which names the key
    /// but doesn't say where to download it.
    @Test(arguments: [ProtectedStream.fairPlayOneKey, .fairPlayThreeKeys, .hevcOneKey, .hevcThreeKeys])
    func showsTheKeyNameOfFairPlay(_ stream: ProtectedStream) async throws {
        let files = try await PlaylistReader.files(at: stream.video.url, playing: nil)
        #expect(files.levelName != nil)
        #expect(files.playlist.lines.contains { $0.text.hasPrefix("#EXT-X-KEY") && $0.text.contains("skd://") })
    }

    @Test func explainsABrokenLink() async {
        await #expect(throws: PlaylistReader.NotAPlaylist.self) {
            try await PlaylistReader.files(at: VideoStream.missing.url, playing: nil)
        }
    }

    @Test func saysWhenNothingCanBeShown() async {
        let reader = PlaylistReader()
        await reader.load(from: AVPlayer())
        #expect(reader.state == .nothingPlaying)
        await reader.load(from: AVPlayer(url: URL(filePath: "/tmp/saved.movpkg")))
        #expect(reader.state == .savedOnDevice)
    }

    @Test(arguments: [VideoStream.bigBuckBunny, .appleAdvanced, .appleTracks, .oceansAES, .dwNews, .unifiedLive, .lowLatency])
    func findsThePlayingLevel(of stream: VideoStream) async throws {
        keepScreenAwake()
        let player = AVPlayer(url: stream.url)
        player.isMuted = true
        player.play()
        defer { player.pause() }
        let reader = PlaylistReader()
        var files: PlaylistReader.Files?
        // AVPlayer needs a moment before it reports which level it plays.
        for _ in 1...20 {
            try await Task.sleep(for: .seconds(1))
            await reader.load(from: player)
            if case .loaded(let loaded) = reader.state { files = loaded }
            if files?.isPlayingLevel == true { break }
        }
        let result = try #require(files)
        #expect(result.isPlayingLevel)
        #expect(result.playlist.lines.contains { $0.text.hasPrefix("#EXTINF") })
    }
}
