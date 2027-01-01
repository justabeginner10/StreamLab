import SwiftUI

/// Lesson 5: keep playing when the app isn't on screen.
struct BackgroundLesson: View {
    @State private var engine = PlayerEngine()
    @State private var pip = PictureInPicture()
    @State private var nowPlaying: NowPlaying?
    @State private var sessionError: String?

    var body: some View {
        LessonScreen(lesson: .background, inspecting: engine.player) {
            EnginePlayer(engine: engine, onLayerCreated: pip.attach)
        } controls: {
            TransportControls(engine: engine)
            PictureInPictureControl(pip: pip)
            Text("Lock the phone or go to the Home Screen. The sound should continue, with controls on the lock screen.")
                .font(.subheadline)
            if let sessionError { Text(sessionError).foregroundStyle(.red) }
        }
        .task { await start() }
        .onChange(of: engine.phase) { nowPlaying?.update() }
        .onChange(of: engine.duration) { nowPlaying?.update() }
        .onDisappear {
            engine.pause()
            nowPlaying?.stop()
        }
    }

    private func start() async {
        if engine.item == nil { engine.load(VideoStream.bigBuckBunny.url) }
        let controller = nowPlaying ?? NowPlaying(engine: engine, title: VideoStream.bigBuckBunny.title)
        nowPlaying = controller
        do {
            try await controller.start()
        } catch {
            sessionError = error.localizedDescription
        }
        // SwiftUI cancels this task if you leave while the sound is starting.
        if !Task.isCancelled { engine.play() }
    }
}

private struct PictureInPictureControl: View {
    let pip: PictureInPicture

    var body: some View {
        if pip.isSupported {
            Button(pip.isActive ? "Stop Picture in Picture" : "Start Picture in Picture",
                   systemImage: pip.isActive ? "pip.exit" : "pip.enter", action: pip.toggle)
                .buttonStyle(.bordered)
                .disabled(!pip.isPossible && !pip.isActive)
            if let message = pip.errorMessage { Text(message).foregroundStyle(.red) }
        } else {
            Label("Picture in Picture isn't available on this device. Try a real iPhone.", systemImage: "pip.remove")
                .foregroundStyle(.secondary)
        }
    }
}
