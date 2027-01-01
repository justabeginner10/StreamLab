import SwiftUI

/// Lesson 2: our own controls, and every state a player can be in.
struct OwnPlayerLesson: View {
    @State private var engine = PlayerEngine()
    @State private var stream = VideoStream.bigBuckBunny

    var body: some View {
        LessonScreen(lesson: .ownPlayer, inspecting: engine.player) {
            EnginePlayer(engine: engine)
        } controls: {
            TransportControls(engine: engine)
            PhaseRow(phase: engine.phase)
            Picker("Stream", selection: $stream) {
                Text("Working").tag(VideoStream.bigBuckBunny)
                Text("Broken link").tag(VideoStream.missing)
            }
            .pickerStyle(.segmented)
        }
        .onChange(of: stream, initial: true) {
            engine.load(stream.url)
            engine.play()
        }
        .onDisappear { engine.pause() }
    }
}

private struct PhaseRow: View {
    let phase: PlaybackPhase

    private var name: String {
        switch phase {
        case .idle: "Idle"
        case .loading: "Loading"
        case .playing: "Playing"
        case .paused: "Paused"
        case .buffering: "Buffering"
        case .ended: "Ended"
        case .failed: "Failed"
        }
    }

    var body: some View { ValueRow(title: "Player state", value: name) }
}
