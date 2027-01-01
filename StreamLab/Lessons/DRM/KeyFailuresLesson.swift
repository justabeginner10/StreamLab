import SwiftUI

/// Lesson 10: break the key exchange in different ways.
struct KeyFailuresLesson: View {
    @State private var player = ProtectedPlayer()
    @State private var problem = KeyProblem.wrongToken

    var body: some View {
        LessonScreen(lesson: .keyFailures, inspecting: player.engine.player, extraLog: player.keys?.steps.map(\.logEntry) ?? []) {
            ProtectedPlayerView(player: player)
        } controls: {
            SimulatorNotice()
            TransportControls(engine: player.engine)
            MenuRow(title: "Problem") {
                Picker("Problem", selection: $problem) {
                    ForEach(KeyProblem.allCases) { Text($0.title).tag($0) }
                }
            }
            KeyLogView(steps: player.keys?.steps ?? [])
        }
        .onChange(of: problem, initial: true) { player.play(problem.stream) }
        .onDisappear { player.engine.pause() }
    }
}
