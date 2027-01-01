import SwiftUI

/// Lesson 9: streams that use more than one key, and HEVC.
struct SeveralKeysLesson: View {
    @State private var player = ProtectedPlayer()
    @State private var stream = ProtectedStream.fairPlayThreeKeys
    @State private var isLimited = false
    private let streams: [ProtectedStream] = [.fairPlayThreeKeys, .hevcOneKey, .hevcThreeKeys]

    var body: some View {
        LessonScreen(lesson: .severalKeys, inspecting: player.engine.player, extraLog: player.keys?.steps.map(\.logEntry) ?? []) {
            ProtectedPlayerView(player: player)
        } controls: {
            SimulatorNotice()
            TransportControls(engine: player.engine)
            VStack(spacing: 12) {
                MenuRow(title: "Stream") {
                    Picker("Stream", selection: $stream) {
                        ForEach(streams) { Text($0.video.title).tag($0) }
                    }
                }
                Toggle("Limit to 480p", isOn: $isLimited)
                ValueRow(title: "Keys requested", value: (player.keys?.requestedKeys.count ?? 0).formatted())
            }
            KeyLogView(steps: player.keys?.steps ?? [])
        }
        .onChange(of: stream, initial: true) { restart() }
        .onChange(of: isLimited) { restart() }
        .onDisappear { player.engine.pause() }
    }

    /// Starts from the beginning, so that the log shows every key this setup needs.
    private func restart() {
        player.play(stream, maximumHeight: isLimited ? 480 : nil)
    }
}
