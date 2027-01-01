import Foundation
import Testing
@testable import StreamLab

struct HLSPlaylistTests {
    private let base = URL(string: "https://example.com/video/main.m3u8")!

    @Test func findsQualityLevels() {
        let playlist = HLSPlaylist(text: """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=1,CODECS="avc1,mp4a"
        low/index.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=2
        https://other.example/high.m3u8
        """, url: base)
        #expect(playlist.variants.map(\.absoluteString) == [
            "https://example.com/video/low/index.m3u8", "https://other.example/high.m3u8",
        ])
        #expect(playlist.segments.isEmpty)
    }

    @Test func readsSegmentsAndKey() {
        let playlist = HLSPlaylist(text: "#EXTM3U\r\n#EXT-X-MEDIA-SEQUENCE:7\r\n#EXT-X-KEY:METHOD=SAMPLE-AES,URI=\"skd://a,b:c\",KEYFORMAT=\"com.apple.streamingkeydelivery\"\r\n#EXTINF:4,\r\none.ts\r\n", url: base)
        #expect(playlist.firstSequenceNumber == 7)
        #expect(playlist.segments.map(\.lastPathComponent) == ["one.ts"])
        #expect(playlist.key?.method == "SAMPLE-AES")
        #expect(playlist.key?.uri == "skd://a,b:c")
        #expect(playlist.key?.format == "com.apple.streamingkeydelivery")
    }

    @Test func treatsMethodNoneAsUnlocked() {
        #expect(HLSPlaylist(text: "#EXTM3U\n#EXT-X-KEY:METHOD=NONE\na.ts", url: base).key == nil)
    }
}

struct SimpleEncryptionTests {
    @Test func buildsTheVectorFromTheSegmentNumber() {
        let vector = SimpleEncryption.initializationVector(forSegment: 258)
        #expect([UInt8](vector) == [UInt8](repeating: 0, count: 14) + [1, 2])
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func opensARealSegment() async throws {
        let inspector = EncryptionInspector()
        await inspector.inspect(VideoStream.oceansAES.url)
        let result = try #require(inspector.result)
        // 0x47 starts every packet of an MPEG transport stream.
        #expect(result.opened.hasPrefix("47"))
        #expect(result.locked != result.opened)
    }
}

struct RetryPolicyTests {
    @Test func retriesOnlyWhatCanRecover() {
        #expect(RetryPolicy.mayRecover(URLError(.timedOut)))
        #expect(RetryPolicy.mayRecover(KeyError.serverProblem(status: 503)))
        #expect(!RetryPolicy.mayRecover(KeyError.licenseRefused(status: 403)))
        #expect(!RetryPolicy.mayRecover(URLError(.cancelled)))
    }

    @Test func givesUpAfterTwoMoreTries() {
        let policy = RetryPolicy()
        #expect(policy.wait(afterFailure: 1, error: URLError(.timedOut)) == .milliseconds(500))
        #expect(policy.wait(afterFailure: 2, error: URLError(.timedOut)) == .seconds(1))
        #expect(policy.wait(afterFailure: 3, error: URLError(.timedOut)) == nil)
    }
}

struct KeyStoreTests {
    @Test func savesAndRemovesKeys() throws {
        let store = KeyStore(folder: .temporaryDirectory.appending(path: UUID().uuidString))
        #expect(store.key(for: "a:b") == nil)
        try store.save(Data([1, 2]), for: "a:b")
        #expect(store.key(for: "a:b") == Data([1, 2]))
        store.remove("a:b")
        #expect(store.key(for: "a:b") == nil)
    }

    @Test func readsTheKeyName() {
        #expect(FairPlayKeyLoader.keyName(from: "skd://abc:123") == "abc:123")
        #expect(FairPlayKeyLoader.keyName(from: nil) == "")
    }
}
