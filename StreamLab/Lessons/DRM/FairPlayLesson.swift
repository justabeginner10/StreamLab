import SwiftUI

/// Lesson 8: play one FairPlay stream and watch the key exchange.
struct FairPlayLesson: View {
    @State private var player = ProtectedPlayer()

    var body: some View {
        LessonScreen(lesson: .fairPlay, inspecting: player.engine.player, extraLog: player.keys?.steps.map(\.logEntry) ?? []) {
            ProtectedPlayerView(player: player)
        } controls: {
            SimulatorNotice()
            TransportControls(engine: player.engine)
            KeyLogView(steps: player.keys?.steps ?? [])
        }
        .onAppear { player.play(.fairPlayOneKey) }
        .onDisappear { player.engine.pause() }
    }
}
