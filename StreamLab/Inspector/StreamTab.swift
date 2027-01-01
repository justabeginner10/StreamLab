import SwiftUI

struct StreamTab: View {
    let facts: StreamFacts
    let currentNeed: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            InspectorSection(title: "How it's delivered") {
                ExplainedValue(title: "Type", value: facts.kind?.rawValue ?? InspectorFormat.missing,
                               explanation: "VOD has an end. A live playlist keeps growing.")
                if facts.kind != .file {
                    ExplainedValue(title: "Encryption", value: facts.encryption ?? InspectorFormat.missing,
                                   explanation: "Read from the playlist's key line.")
                    ExplainedValue(title: "Container", value: facts.container ?? InspectorFormat.missing,
                                   explanation: "How video and sound are packed. MPEG-TS is older. Fragmented MP4 also works with HEVC and low latency.")
                    ExplainedValue(title: "Segment length", value: InspectorFormat.seconds(facts.segmentLength),
                                   explanation: "Shorter segments start and switch faster, but need more requests.")
                    if let part = facts.partLength {
                        ExplainedValue(title: "Part length", value: "\(part.formatted(.number.precision(.fractionLength(0...2)))) s",
                                       explanation: "Low latency publishes segments in these small pieces.")
                    }
                    ExplainedValue(title: "Segments in the playlist", value: facts.segmentCount?.formatted() ?? InspectorFormat.missing,
                                   explanation: "For VOD, the whole video. For live, the part you can rewind to.")
                }
            }
            if facts.kind != .file {
                InspectorSection(title: "The connection") {
                    ExplainedValue(title: "Server address", value: facts.server ?? InspectorFormat.missing,
                                   explanation: "Usually a CDN, a copy of the stream kept near you.")
                    ExplainedValue(title: "HTTP version", value: facts.httpVersion ?? InspectorFormat.missing,
                                   explanation: "From our own request for the playlist. HTTP/2 and HTTP/3 load several things at once.")
                    ExplainedValue(title: "Security", value: facts.tlsVersion ?? InspectorFormat.missing,
                                   explanation: "Protects the connection. It isn't the same as encrypting the video.")
                }
            }
            InspectorSection(title: "Sound and subtitles") {
                ExplainedValue(title: "Playing now", value: [facts.videoFormat, facts.audioFormat].compactMap(\.self).joined(separator: "\n").nonEmpty ?? InspectorFormat.missing,
                               explanation: "The formats being decoded.")
                ExplainedValue(title: "Sound tracks", value: facts.audio.nonEmptyList ?? "One, inside the video",
                               explanation: "Separate tracks let you switch language without loading new video.")
                ExplainedValue(title: "Subtitles", value: facts.subtitles.nonEmptyList ?? "None",
                               explanation: "Forced subtitles aren't listed.")
            }
            InspectorSection(title: "Quality levels") {
                if facts.levels.isEmpty { Text(InspectorFormat.missing).foregroundStyle(.secondary) }
                ForEach(facts.levels) { LevelRow(level: $0, isCurrent: $0.peak == currentNeed) }
            }
        }
    }
}

private struct LevelRow: View {
    let level: StreamFacts.Level
    let isCurrent: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                // Verbatim, because "1,920" is wrong for a picture size.
                Text(verbatim: "\(level.width) × \(level.height)").fontWeight(isCurrent ? .semibold : .regular)
                Text(details).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            if isCurrent { Label("Playing", systemImage: "play.fill").font(.footnote).foregroundStyle(.tint) }
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    private var details: String {
        var parts = [level.codec, "peak \(InspectorFormat.megabits(level.peak))"]
        if let average = level.average { parts.append("average \(InspectorFormat.megabits(average))") }
        if let rate = level.frameRate { parts.append("\(rate.formatted(.number.precision(.fractionLength(0...2)))) fps") }
        if let range = level.range { parts.append(range) }
        return parts.joined(separator: ", ")
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

private extension [String] {
    var nonEmptyList: String? { isEmpty ? nil : joined(separator: "\n") }
}
