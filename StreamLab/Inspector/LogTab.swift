import CoreTransferable
import SwiftUI

struct LogTab: View {
    let recorder: StreamRecorder
    /// Steps recorded by the lesson itself, such as the DRM key exchange.
    let extraLog: [LogEntry]
    @State private var filter = LogFilter.main
    /// Drawing thousands of rows would slow the lesson down. Sharing has them all.
    private static let visibleRows = 150

    var body: some View {
        let all = LogReport.merged(recorder.log, extraLog)
        let matching = all.filter(filter.includes)
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Picker("Show", selection: $filter) {
                    Text("Main events").tag(LogFilter.main)
                    Text("Everything").tag(LogFilter.everything)
                    Divider()
                    ForEach(LogKind.allCases) { Text($0.title).tag(LogFilter.only($0)) }
                }
                Spacer()
                ShareLink(
                    item: LogReport(entries: all, health: recorder.health, facts: recorder.facts),
                    preview: SharePreview("StreamLab log")
                )
                .disabled(all.isEmpty)
            }
            if matching.isEmpty { Text("Nothing here yet.").foregroundStyle(.secondary) }
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(matching.suffix(Self.visibleRows).reversed()) { LogRow(entry: $0) }
            }
            if matching.count > Self.visibleRows {
                Text("Showing the newest \(Self.visibleRows) of \(matching.count). Share the log to see all of them.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

enum LogFilter: Hashable {
    case main, everything, only(LogKind)

    func includes(_ entry: LogEntry) -> Bool {
        switch self {
        case .main: entry.kind.isMainEvent
        case .everything: true
        case .only(let kind): entry.kind == kind
        }
    }
}

private struct LogRow: View {
    let entry: LogEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(entry.kind == .problem ? .red : .secondary)
                .frame(width: 22)
                .accessibilityLabel(entry.kind.title)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                if !entry.detail.isEmpty {
                    Text(entry.detail).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Text(entry.date, format: .dateTime.hour().minute().second())
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch entry.kind {
        case .onScreen: "play.rectangle"
        case .playback: "playpause"
        case .quality: "arrow.up.arrow.down"
        case .key: "key"
        case .problem: "exclamationmark.triangle.fill"
        case .warning: "info.circle"
        case .segment: "square.and.arrow.down"
        case .playlist: "list.bullet"
        }
    }
}

/// The log as a text file. It's written only when you share it.
struct LogReport: Transferable {
    let entries: [LogEntry]
    let health: Health
    let facts: StreamFacts

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { Data($0.text.utf8) }
            .suggestedFileName("StreamLab log.txt")
    }

    static func merged(_ first: [LogEntry], _ second: [LogEntry]) -> [LogEntry] {
        second.isEmpty ? first : (first + second).sorted { $0.date < $1.date }
    }

    var text: String {
        let rating = HealthRating(health)
        var lines = [
            "StreamLab log",
            "Stream: \(facts.kind?.rawValue ?? InspectorFormat.missing), \(facts.encryption ?? InspectorFormat.missing) encryption",
            "Rating: \(rating.level)",
        ]
        lines += rating.reasons.map { "  \($0)" }
        lines += [
            "First picture: \(InspectorFormat.seconds(health.startup))",
            "Watched: \(InspectorFormat.seconds(health.watched))",
            "Stalls: \(health.stalls), \(InspectorFormat.seconds(health.stallTime)) lost",
            "Dropped frames: \(health.droppedFrames)",
            "Average bitrate: \(InspectorFormat.megabits(health.averageBitRate))",
            "",
        ]
        lines += entries.map { entry in
            let time = entry.date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
            // Lesson entries come from elsewhere, so clean those here as well.
            return StreamRecorder.safeText("\(time)  [\(entry.kind.title)] \(entry.title)\(entry.detail.isEmpty ? "" : ": \(entry.detail)")")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
