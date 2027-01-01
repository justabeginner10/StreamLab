import Charts
import SwiftUI

struct ChartsTab: View {
    let recorder: StreamRecorder

    var body: some View {
        let samples = recorder.samples
        VStack(alignment: .leading, spacing: 32) {
            SpeedChart(samples: samples)
            BufferChart(samples: samples)
            QualityChart(samples: samples, levels: Set(recorder.facts.levels.map(\.height)).sorted())
            DownloadChart(downloads: recorder.downloads, isLowLatency: recorder.facts.kind == .lowLatency)
            if samples.contains(where: { $0.delay != nil }) { DelayChart(samples: samples) }
            Text("Touch a line chart to read its value at that moment. Charts keep the last 10 minutes.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

/// Title, current or touched value, the chart, and what it means.
private struct ChartCard<Content: View>: View {
    let title: String
    let value: String
    let explanation: String
    let isEmpty: Bool
    @ViewBuilder let chart: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Text(value).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            if isEmpty {
                Text("No data yet.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 150)
            } else {
                chart.frame(height: 170)
            }
            Text(explanation).font(.footnote).foregroundStyle(.secondary)
        }
    }
}

private extension [PlaybackSample] {
    /// The sample under the finger, or the newest one.
    func at(_ time: Double?) -> PlaybackSample? {
        guard let time else { return last }
        return self.min { abs($0.time - time) < abs($1.time - time) }
    }
}

private extension View {
    /// Time along the bottom as minutes and seconds.
    func timeAxis() -> some View {
        chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { mark in
                AxisGridLine()
                AxisValueLabel { if let time = mark.as(Double.self) { Text(TimeText.format(time)) } }
            }
        }
    }
}

private func moment(_ selected: Double?, _ sample: PlaybackSample?) -> String {
    guard selected != nil, let sample else { return "Now" }
    return "At \(TimeText.format(sample.time))"
}

private struct SpeedChart: View {
    let samples: [PlaybackSample]
    @State private var selected: Double?

    var body: some View {
        let current = samples.at(selected)
        ChartCard(
            title: "Speed and need",
            value: "\(moment(selected, current)): \(InspectorFormat.megabits(current?.speed)) measured, \(InspectorFormat.megabits(current?.need)) needed",
            explanation: "Keep blue above orange. When they meet, the player lowers the quality or stalls. Each step up the scale is 10 times more.",
            isEmpty: !samples.contains { $0.speed != nil }
        ) {
            Chart {
                ForEach(samples) { sample in
                    if let speed = sample.speed {
                        LineMark(x: .value("Time", sample.time), y: .value("Mbps", speed / 1_000_000),
                                 series: .value("Line", "Measured speed"))
                            .foregroundStyle(by: .value("Line", "Measured speed"))
                    }
                    if let need = sample.need {
                        LineMark(x: .value("Time", sample.time), y: .value("Mbps", need / 1_000_000),
                                 series: .value("Line", "Needed"))
                            .foregroundStyle(by: .value("Line", "Needed"))
                            .interpolationMethod(.stepEnd)
                    }
                }
                if selected != nil, let current { RuleMark(x: .value("Time", current.time)).foregroundStyle(.secondary) }
            }
            .chartForegroundStyleScale(["Measured speed": Color.chartBlue, "Needed": Color.chartOrange])
            .chartLegend(position: .top, alignment: .leading)
            // Speed is often 30 times the need. On a plain scale, the need would be a flat line.
            .chartYScale(domain: 0.1...1_000, type: .log)
            .chartYAxis {
                AxisMarks(values: [0.1, 1, 10, 100, 1_000]) { mark in
                    AxisGridLine()
                    AxisValueLabel { if let value = mark.as(Double.self) { Text("\(value.formatted()) Mbps") } }
                }
            }
            .timeAxis()
            .chartXSelection(value: $selected)
        }
    }
}

private struct BufferChart: View {
    let samples: [PlaybackSample]
    @State private var selected: Double?

    var body: some View {
        let current = samples.at(selected)
        ChartCard(
            title: "Buffer",
            value: "\(moment(selected, current)): \(InspectorFormat.seconds(current?.buffer)) ready",
            explanation: "Video waiting to be played. Red lines mark moments when the player was waiting. Live streams can only hold a little.",
            isEmpty: !samples.contains { $0.buffer != nil }
        ) {
            Chart {
                ForEach(samples) { sample in
                    if let buffer = sample.buffer {
                        AreaMark(x: .value("Time", sample.time), y: .value("Seconds", buffer))
                            .foregroundStyle(Color.chartBlue.opacity(0.15))
                        LineMark(x: .value("Time", sample.time), y: .value("Seconds", buffer))
                            .foregroundStyle(Color.chartBlue)
                    }
                    if sample.isWaiting {
                        RuleMark(x: .value("Waiting", sample.time)).foregroundStyle(Color.chartProblem)
                    }
                }
                if selected != nil, let current { RuleMark(x: .value("Time", current.time)).foregroundStyle(.secondary) }
            }
            .chartYAxis { AxisMarks { mark in
                AxisGridLine()
                AxisValueLabel { if let value = mark.as(Double.self) { Text("\(value.formatted()) s") } }
            } }
            .timeAxis()
            .chartXSelection(value: $selected)
        }
    }
}

private struct QualityChart: View {
    let samples: [PlaybackSample]
    /// Heights the stream offers, for the scale.
    let levels: [Int]
    @State private var selected: Double?

    var body: some View {
        let current = samples.at(selected)
        ChartCard(
            title: "Picture height",
            value: "\(moment(selected, current)): \(current?.height.map { "\($0)p" } ?? InspectorFormat.missing)",
            explanation: "Each step is a quality switch. A good session climbs early and then stays level.",
            isEmpty: !samples.contains { $0.height != nil }
        ) {
            Chart {
                ForEach(samples) { sample in
                    if let height = sample.height {
                        LineMark(x: .value("Time", sample.time), y: .value("Height", height))
                            .interpolationMethod(.stepEnd)
                            .foregroundStyle(Color.chartBlue)
                    }
                }
                if selected != nil, let current { RuleMark(x: .value("Time", current.time)).foregroundStyle(.secondary) }
            }
            .chartYScale(domain: 0...Int(Double(max(levels.last ?? 0, samples.compactMap(\.height).max() ?? 0)) * 1.1))
            .chartYAxis { AxisMarks(values: levels.isEmpty ? [240, 480, 720, 1_080] : levels) { mark in
                AxisGridLine()
                AxisValueLabel(collisionResolution: .greedy) { if let value = mark.as(Int.self) { Text(verbatim: "\(value)p") } }
            } }
            .timeAxis()
            .chartXSelection(value: $selected)
        }
    }
}

private struct DownloadChart: View {
    let downloads: [SegmentDownload]
    let isLowLatency: Bool

    var body: some View {
        // More bars than this can't be told apart on a phone.
        let recent = Array(downloads.filter { $0.shareOfLength != nil }.suffix(40))
        let hasSound = recent.contains(where: \.isAudio)
        let average = recent.isEmpty ? nil : recent.compactMap(\.shareOfLength).reduce(0, +) / Double(recent.count)
        ChartCard(
            title: "Segment downloads",
            value: average.map { "Average: \($0.formatted(.percent.precision(.fractionLength(0)))) of playing time" } ?? InspectorFormat.missing,
            explanation: isLowLatency
                ? "How long each part took, compared with how long it plays. Low latency asks for parts before they exist, so about 100% is normal here. The last 40 are shown."
                : "How long each segment took, compared with how long it plays. At 100%, it arrives only just in time. The last 40 are shown.",
            isEmpty: recent.isEmpty
        ) {
            Chart(Array(recent.enumerated()), id: \.element.id) { index, download in
                BarMark(x: .value("Segment", index), y: .value("Share", download.shareOfLength ?? 0), width: .fixed(5))
                    .foregroundStyle(by: .value("Kind", download.isAudio ? "Sound" : "Video"))
                    .cornerRadius(2)
            }
            .chartForegroundStyleScale(domain: hasSound ? ["Video", "Sound"] : ["Video"],
                                       range: [Color.chartBlue, Color.chartOrange])
            .chartLegend(position: .top, alignment: .leading)
            .chartXAxis(.hidden)
            .chartXScale(domain: -1...40)
            .chartYAxis { AxisMarks { mark in
                AxisGridLine()
                AxisValueLabel { if let value = mark.as(Double.self) { Text(value, format: .percent) } }
            } }
        }
    }
}

private struct DelayChart: View {
    let samples: [PlaybackSample]
    @State private var selected: Double?

    var body: some View {
        let current = samples.at(selected)
        ChartCard(
            title: "Delay from real time",
            value: "\(moment(selected, current)): \(InspectorFormat.seconds(current?.delay)) behind",
            explanation: "A flat line means you keep pace with live. It jumps when you rewind, stall or go live.",
            isEmpty: false
        ) {
            Chart {
                ForEach(samples) { sample in
                    if let delay = sample.delay {
                        LineMark(x: .value("Time", sample.time), y: .value("Seconds", delay))
                            .foregroundStyle(Color.chartBlue)
                    }
                }
                if selected != nil, let current { RuleMark(x: .value("Time", current.time)).foregroundStyle(.secondary) }
            }
            .chartYScale(domain: .automatic(includesZero: true))
            .chartYAxis { AxisMarks { mark in
                AxisGridLine()
                AxisValueLabel { if let value = mark.as(Double.self) { Text("\(value.formatted()) s") } }
            } }
            .timeAxis()
            .chartXSelection(value: $selected)
        }
    }
}
