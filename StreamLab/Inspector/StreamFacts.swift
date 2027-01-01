import AVFoundation

/// What the stream is made of. Filled in step by step as answers arrive.
struct StreamFacts: Equatable, Sendable {
    struct Level: Identifiable, Equatable, Sendable {
        let id: Int
        let width: Int
        let height: Int
        let codec: String
        let peak: Double
        let average: Double?
        let frameRate: Double?
        let range: String?
    }

    enum Kind: String, Sendable {
        case vod = "VOD"
        case live = "Live"
        case lowLatency = "Live, low latency"
        case file = "Saved on this device"
    }

    var kind: Kind?
    var levels: [Level] = []
    var audio: [String] = []
    var subtitles: [String] = []
    var encryption: String?
    var container: String?
    var segmentLength: Double?
    var partLength: Double?
    var segmentCount: Int?
    var server: String?
    var httpVersion: String?
    var tlsVersion: String?
    var audioFormat: String?
    var videoFormat: String?

    mutating func read(_ playlist: HLSPlaylist) {
        kind = playlist.hasEnd ? .vod : playlist.partDuration != nil ? .lowLatency : .live
        container = playlist.usesFragmentedMP4 ? "Fragmented MP4" : "MPEG-TS"
        encryption = Self.encryptionName(playlist.key)
        partLength = playlist.partDuration
        let timeline = playlist.timeline
        segmentCount = timeline.count
        // The last segment is often shorter, so take a typical one.
        segmentLength = timeline.isEmpty ? playlist.targetDuration : timeline.map(\.duration).sorted()[timeline.count / 2]
    }

    static func encryptionName(_ key: HLSPlaylist.Key?) -> String {
        guard let key else { return "None" }
        switch (key.method, key.format) {
        case (_, "com.apple.streamingkeydelivery"): return "FairPlay DRM (\(key.method))"
        case ("AES-128", _): return "AES-128, not DRM"
        default: return key.method
        }
    }

    static func codecName(_ code: FourCharCode) -> String {
        let text = String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, as: UTF8.self)
            .trimmingCharacters(in: .whitespaces)
        switch text {
        case "avc1", "avc3": return "H.264"
        case "hvc1", "hev1": return "HEVC"
        case "dvh1", "dvhe": return "Dolby Vision"
        case "av01": return "AV1"
        case "aac", "mp4a": return "AAC"
        case "ac-3": return "Dolby Digital"
        case "ec-3": return "Dolby Digital Plus"
        // Protected tracks hide the real codec behind these names.
        case "encv", "p264", "phvc", "drmi", "zavc", "qavc": return "Encrypted video"
        case "enca", "paac", "zaac", "qaac": return "Encrypted audio"
        default: return text
        }
    }

    static func levels(from variants: [AVAssetVariant]) -> [Level] {
        variants
            .compactMap { variant -> (AVAssetVariant, AVAssetVariant.VideoAttributes)? in
                variant.videoAttributes.map { (variant, $0) }
            }
            .sorted { ($0.0.peakBitRate ?? 0) < ($1.0.peakBitRate ?? 0) }
            .enumerated()
            .map { index, pair in
                let (variant, video) = pair
                let range: String? = switch video.videoRange {
                case .pq: "HDR (PQ)"
                case .hlg: "HDR (HLG)"
                default: nil
                }
                return Level(
                    id: index,
                    width: Int(video.presentationSize.width),
                    height: Int(video.presentationSize.height),
                    codec: video.codecTypes.first.map(codecName) ?? "Unknown",
                    peak: variant.peakBitRate ?? 0,
                    average: variant.averageBitRate.flatMap { $0 > 0 ? $0 : nil },
                    frameRate: video.nominalFrameRate.flatMap { $0 > 0 ? $0 : nil },
                    range: range
                )
            }
    }
}
