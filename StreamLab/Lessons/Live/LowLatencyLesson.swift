import SwiftUI

/// Lesson 15: measure the delay from real time, and choose it.
struct LowLatencyLesson: View {
    @State private var live = LivePlayer()
    @State private var stream = VideoStream.lowLatency
    private let streams: [VideoStream] = [.lowLatency, .unifiedLive, .dwNews]

    var body: some View {
        @Bindable var live = live
        LessonScreen(lesson: .lowLatency, inspecting: live.engine.player, extraLog: live.events.map(\.logEntry)) {
            LivePlayerView(live: live)
        } controls: {
            LiveControls(live: live)
            VStack(spacing: 12) {
                MenuRow(title: "Stream") {
                    Picker("Stream", selection: $stream) {
                        ForEach(streams) { Text($0.title).tag($0) }
                    }
                }
                MenuRow(title: "Stay behind live by") {
                    Picker("Stay behind live by", selection: $live.distance) {
                        Text("Automatic").tag(Double?.none)
                        Text("6 seconds").tag(Double?.some(6))
                        Text("12 seconds").tag(Double?.some(12))
                    }
                }
                ValueRow(title: "Delay from real time", value: seconds(live.delay))
                ValueRow(title: "AVPlayer recommends", value: seconds(live.recommendedDistance))
            }
        }
        .task(id: stream) { await live.run(stream) }
    }

    private func seconds(_ value: Double?) -> String {
        guard let value else { return "–" }
        return "\(value.formatted(.number.precision(.fractionLength(1)))) s"
    }
}
