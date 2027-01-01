import SwiftUI

struct HealthTab: View {
    let recorder: StreamRecorder

    var body: some View {
        let health = recorder.health
        VStack(alignment: .leading, spacing: 24) {
            RatingView(rating: HealthRating(health))
            NowPlayingView(position: recorder.position, buffer: health.buffer, isWaiting: recorder.isWaiting,
                           kind: recorder.facts.kind)
            InspectorSection(title: "The viewer's experience") {
                ExplainedValue(title: "Time to first picture", value: InspectorFormat.seconds(health.startup),
                               explanation: "From opening the stream until it moves. Under 2 seconds feels quick.")
                ExplainedValue(title: "Stalls", value: health.stalls.formatted(),
                               explanation: "Times the picture stopped because the buffer ran empty. Seeking and pausing don't count. Aim for 0.")
                ExplainedValue(title: "Time lost to stalls", value: InspectorFormat.seconds(health.stallTime),
                               explanation: "Many apps try to stay under 0.5% of viewing time.")
                ExplainedValue(title: "Dropped frames", value: health.droppedFrames.formatted(),
                               explanation: "Frames the device decoded too late to show. A few are normal, many look jerky.")
                ExplainedValue(title: "Errors", value: health.errors.formatted(),
                               explanation: "Problems AVPlayer logged, including ones it recovered from. The log has the details.")
            }
            InspectorSection(title: "The network") {
                ExplainedValue(title: "Measured speed", value: InspectorFormat.megabits(health.speed),
                               explanation: "How fast segments arrived.")
                ExplainedValue(title: "Needed now", value: InspectorFormat.megabits(health.need),
                               explanation: "What the current quality level needs at its busiest.")
                ExplainedValue(title: "Headroom", value: headroom(health.headroom),
                               explanation: "Speed divided by need. Under 1.2 times, the player is close to dropping quality.")
                ExplainedValue(title: "Downloaded", value: health.bytes > 0 ? health.bytes.formatted(.byteCount(style: .file)) : InspectorFormat.missing,
                               explanation: "All the data this stream has used so far.")
            }
            InspectorSection(title: "Quality watched") {
                ExplainedValue(title: "Average bitrate", value: InspectorFormat.megabits(health.averageBitRate),
                               explanation: "Counts each level by how long it was watched. Higher means a better picture.")
                QualityShares(timeAtHeight: health.timeAtHeight)
            }
        }
    }

    private func headroom(_ value: Double?) -> String {
        guard let value else { return InspectorFormat.missing }
        return "\(value.formatted(.number.precision(.fractionLength(1))))×"
    }
}

/// The overall verdict. It never relies on color alone.
struct RatingLabel: View {
    let level: HealthRating.Level

    var body: some View {
        Label {
            Text(name)
        } icon: {
            Image(systemName: symbol).foregroundStyle(color)
        }
    }

    private var name: String {
        switch level {
        case .measuring: "Measuring"
        case .good: "Good"
        case .fair: "Fair"
        case .poor: "Poor"
        }
    }

    private var symbol: String {
        switch level {
        case .measuring: "hourglass"
        case .good: "checkmark.circle.fill"
        case .fair: "exclamationmark.triangle.fill"
        case .poor: "xmark.octagon.fill"
        }
    }

    private var color: Color {
        switch level {
        case .measuring: .secondary
        case .good: .green
        case .fair: .orange
        case .poor: .red
        }
    }
}

private struct RatingView: View {
    let rating: HealthRating

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RatingLabel(level: rating.level).font(.title2.bold())
            if rating.reasons.isEmpty {
                Text(rating.level == .measuring ? "Waiting for the first picture." : "Nothing to complain about.")
                    .foregroundStyle(.secondary)
            }
            ForEach(rating.reasons, id: \.self) { Text($0) }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct NowPlayingView: View {
    let position: SegmentPosition?
    let buffer: Double?
    let isWaiting: Bool
    let kind: StreamFacts.Kind?

    var body: some View {
        InspectorSection(title: "On screen now") {
            if let position {
                Text(position.name(isLive: kind != .vod)).monospacedDigit()
                ProgressView(value: min(position.elapsed, position.length), total: position.length) {
                    Text("\(InspectorFormat.seconds(position.elapsed)) into \(InspectorFormat.seconds(position.length))")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(kind == .file ? "This is a saved file, so there are no segments to download." : "Finding the segment in the playlist.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ExplainedValue(title: isWaiting ? "Waiting for video" : "Ready to play", value: InspectorFormat.seconds(buffer),
                           explanation: "Video already downloaded ahead of this moment. At 0, playback stops.")
        }
    }
}

private struct QualityShares: View {
    let timeAtHeight: [Int: Double]

    var body: some View {
        let total = timeAtHeight.values.reduce(0, +)
        ForEach(timeAtHeight.keys.sorted(by: >), id: \.self) { height in
            let share = total > 0 ? (timeAtHeight[height] ?? 0) / total : 0
            ProgressView(value: share) {
                ValueRow(title: "\(height)p", value: share.formatted(.percent.precision(.fractionLength(0))))
            }
            .tint(.chartBlue)
        }
        if total == 0 { Text("Nothing watched yet.").font(.footnote).foregroundStyle(.secondary) }
    }
}
