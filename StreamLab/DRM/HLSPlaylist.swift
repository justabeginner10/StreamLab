import Foundation

/// Reads the few parts of an HLS playlist that the DRM lessons need.
/// AVPlayer does all of this by itself; we do it to see what's inside.
struct HLSPlaylist {
    /// The `#EXT-X-KEY` line: how the segments are locked and where the key is.
    struct Key: Equatable {
        let method: String
        let uri: String?
        let initializationVector: String?
        let format: String?
    }

    let text: String
    let url: URL

    static func load(_ url: URL) async throws -> HLSPlaylist {
        let (data, _) = try await URLSession.shared.data(from: url)
        return HLSPlaylist(text: String(decoding: data, as: UTF8.self), url: url)
    }

    private var lines: [String] {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Playlists for the quality levels. Empty if this is already one of them.
    var variants: [URL] { levels.map(\.url) }

    /// A quality level as the manifest describes it.
    struct Level: Equatable, Sendable {
        let url: URL
        /// Bits per second at its busiest.
        let bandwidth: Double?
        /// For example "1280x720". Levels with only sound have none.
        let resolution: String?
    }

    var levels: [Level] {
        let tag = "#EXT-X-STREAM-INF:"
        return zip(lines, lines.dropFirst()).compactMap { line, address in
            guard line.hasPrefix(tag), let url = URL(string: address, relativeTo: url)?.absoluteURL else { return nil }
            let values = Self.attributes(in: String(line.dropFirst(tag.count)))
            return Level(url: url, bandwidth: values["BANDWIDTH"].flatMap { Double($0) }, resolution: values["RESOLUTION"])
        }
    }

    /// Every playlist starts with this line. An error page doesn't.
    var isPlaylist: Bool { lines.first == "#EXTM3U" }

    var segments: [URL] {
        guard variants.isEmpty else { return [] }
        return lines.filter { !$0.hasPrefix("#") }.compactMap { URL(string: $0, relativeTo: url)?.absoluteURL }
    }

    struct Segment: Equatable, Sendable {
        let number: UInt64
        /// Seconds from the start of the first segment in the playlist.
        let start: Double
        let duration: Double
        /// When it was broadcast, if the playlist says so.
        let date: Date?
    }

    /// Every segment with its place in time.
    var timeline: [Segment] {
        var result: [Segment] = []
        var number = firstSequenceNumber
        var start = 0.0
        var duration: Double?
        var date: Date?
        for line in lines {
            if line.hasPrefix("#EXTINF:") {
                duration = Double(line.dropFirst("#EXTINF:".count).prefix { $0 != "," })
            } else if line.hasPrefix("#EXT-X-PROGRAM-DATE-TIME:") {
                date = Self.date(from: String(line.dropFirst("#EXT-X-PROGRAM-DATE-TIME:".count)))
            } else if !line.hasPrefix("#"), let length = duration {
                result.append(Segment(number: number, start: start, duration: length, date: date))
                number += 1
                start += length
                // Only some segments carry a date. The rest follow on from it.
                date = date?.addingTimeInterval(length)
                duration = nil
            }
        }
        return result
    }

    /// The longest a segment may be.
    var targetDuration: Double? { value(of: "#EXT-X-TARGETDURATION:").flatMap { Double($0) } }

    /// The length of a part, in Low-Latency HLS only.
    var partDuration: Double? {
        value(of: "#EXT-X-PART-INF:").flatMap { Self.attributes(in: $0)["PART-TARGET"] }.flatMap { Double($0) }
    }

    /// Fragmented MP4 segments need a separate header. MPEG-TS ones don't.
    var usesFragmentedMP4: Bool { lines.contains { $0.hasPrefix("#EXT-X-MAP:") } }

    private func value(of tag: String) -> String? {
        lines.first { $0.hasPrefix(tag) }.map { String($0.dropFirst(tag.count)) }
    }

    private static func date(from text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }

    /// The number of the first segment.
    var firstSequenceNumber: UInt64 {
        lines.first { $0.hasPrefix("#EXT-X-MEDIA-SEQUENCE:") }
            .flatMap { UInt64($0.split(separator: ":")[1]) } ?? 0
    }

    /// A finished video says so. Without this line, AVPlayer treats the stream
    /// as live and loads the playlist again every few seconds.
    var hasEnd: Bool { lines.contains("#EXT-X-ENDLIST") }

    var keyLine: String? { lines.first { $0.hasPrefix("#EXT-X-KEY:") } }

    var key: Key? {
        guard let keyLine else { return nil }
        let values = Self.attributes(in: String(keyLine.dropFirst("#EXT-X-KEY:".count)))
        guard let method = values["METHOD"], method != "NONE" else { return nil }
        return Key(method: method, uri: values["URI"], initializationVector: values["IV"], format: values["KEYFORMAT"])
    }

    /// Splits `A=1,B="x,y"`. Commas inside quotes don't separate anything.
    static func attributes(in text: String) -> [String: String] {
        var result: [String: String] = [:]
        for match in text.matches(of: /([A-Z0-9-]+)=(?:"([^"]*)"|([^,]*))/) {
            result[String(match.1)] = String(match.2 ?? match.3 ?? "")
        }
        return result
    }
}
