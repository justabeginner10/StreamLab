import Foundation

/// Every stream the app uses. These are public test streams owned by other
/// people, so if one stops working, this is the only file to change.
struct VideoStream: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let owner: String
    let url: URL
}

extension VideoStream {
    /// Real film content, 10 minutes, five quality levels.
    static let bigBuckBunny = VideoStream(
        id: "big-buck-bunny",
        title: "Big Buck Bunny",
        owner: "Mux test streams",
        url: URL(string: "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8")!
    )

    /// Two audio tracks and subtitles in four languages, some of them forced.
    static let appleTracks = VideoStream(
        id: "apple-tracks",
        title: "Apple basic example",
        owner: "Apple",
        url: URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_16x9/bipbop_16x9_variant.m3u8")!
    )

    /// Apple's test pattern, offered at many quality levels up to 1080p.
    static let appleAdvanced = VideoStream(
        id: "apple-advanced",
        title: "Apple advanced example",
        owner: "Apple",
        url: URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8")!
    )

    /// Encrypted with plain AES-128. The key is a public file next to the video.
    static let oceansAES = VideoStream(
        id: "oceans-aes",
        title: "Oceans (AES-128)",
        owner: "JW Player test streams",
        url: URL(string: "https://playertest.longtailvideo.com/adaptive/oceans_aes/oceans_aes.m3u8")!
    )

    /// A real news channel. You can rewind about 30 minutes.
    static let dwNews = VideoStream(
        id: "dw-news",
        title: "DW News",
        owner: "Deutsche Welle",
        url: URL(string: "https://dwamdstream102.akamaized.net/hls/live/2015525/dwstream102/index.m3u8")!
    )

    /// A test channel with short segments. You can rewind about 10 minutes.
    static let unifiedLive = VideoStream(
        id: "unified-live",
        title: "Unified test channel",
        owner: "Unified Streaming",
        url: URL(string: "https://demo.unified-streaming.com/k8s/live/stable/live.isml/.m3u8")!
    )

    /// Low-Latency HLS. It keeps only about 20 seconds.
    static let lowLatency = VideoStream(
        id: "mux-low-latency",
        title: "Low latency",
        owner: "Mux test streams",
        url: URL(string: "https://stream.mux.com/v69RSHhFelSm4701snP22dYz2jICy4E4FUyk02rW4gxRM.m3u8")!
    )

    /// Deliberately broken, to see how the player reports errors.
    static let missing = VideoStream(
        id: "missing",
        title: "Broken link",
        owner: "Nobody",
        url: URL(string: "https://test-streams.mux.dev/does-not-exist.m3u8")!
    )
}
