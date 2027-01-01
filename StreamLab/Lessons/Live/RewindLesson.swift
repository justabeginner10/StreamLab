import SwiftUI

/// Lesson 13: move around in the live window, and come back.
struct RewindLesson: View {
    @State private var live = LivePlayer()
    @State private var stream = VideoStream.dwNews

    var body: some View {
        LessonScreen(lesson: .rewind, inspecting: live.engine.player, extraLog: live.events.map(\.logEntry)) {
            LivePlayerView(live: live)
        } controls: {
            LiveControls(live: live)
            Picker("Stream", selection: $stream) {
                Text("DW News").tag(VideoStream.dwNews)
                Text("Test channel").tag(VideoStream.unifiedLive)
            }
            .pickerStyle(.segmented)
            WindowPanel(live: live)
        }
        .task(id: stream) { await live.run(stream) }
    }
}

private struct WindowPanel: View {
    let live: LivePlayer

    var body: some View {
        VStack(spacing: 10) {
            ValueRow(title: "You can rewind", value: live.window.map { TimeText.format($0.upperBound - $0.lowerBound) } ?? "–")
            ValueRow(title: "Behind live", value: live.window == nil ? "–" : TimeText.format(live.behind))
            ValueRow(title: "Broadcast at", value: live.broadcastDate?.formatted(date: .omitted, time: .standard) ?? "–")
        }
    }
}
