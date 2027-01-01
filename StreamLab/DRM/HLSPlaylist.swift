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
    var variants: [URL] {
        zip(lines, lines.dropFirst())
            .filter { $0.0.hasPrefix("#EXT-X-STREAM-INF") }
            .compactMap { URL(string: $0.1, relativeTo: url)?.absoluteURL }
    }

    var segments: [URL] {
        guard variants.isEmpty else { return [] }
        return lines.filter { !$0.hasPrefix("#") }.compactMap { URL(string: $0, relativeTo: url)?.absoluteURL }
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
