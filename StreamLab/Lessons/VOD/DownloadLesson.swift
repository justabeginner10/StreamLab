import AVFoundation
import SwiftUI

/// Lesson 6: save a stream, then play it with no internet.
struct DownloadLesson: View {
    @State private var engine = PlayerEngine()
    private let downloads = DownloadManager.shared
    private let stream = VideoStream.bigBuckBunny

    var body: some View {
        LessonScreen(lesson: .download, inspecting: engine.player) {
            EnginePlayer(engine: engine)
        } controls: {
            TransportControls(engine: engine)
            DownloadControls(
                title: stream.title,
                state: downloads.state(of: stream),
                start: { downloads.start(stream) },
                cancel: { downloads.cancel(stream) },
                play: play,
                delete: {
                    engine.pause()
                    downloads.delete(stream)
                }
            )
        }
        .task { await downloads.reconnect() }
        .onDisappear { engine.pause() }
    }

    private func play(_ location: URL) {
        engine.load(AVURLAsset(url: location))
        engine.play()
    }
}

/// Also used by lesson 11.
struct DownloadControls: View {
    let title: String
    let state: DownloadState
    let start: () -> Void
    let cancel: () -> Void
    let play: (URL) -> Void
    let delete: () -> Void

    var body: some View {
        switch state {
        case .notDownloaded:
            Button("Download \(title)", systemImage: "arrow.down.circle", action: start)
                .buttonStyle(.borderedProminent)
        case .downloading(let fraction):
            ProgressView(value: fraction) {
                Text("Downloading \(fraction.formatted(.percent.precision(.fractionLength(0))))")
            }
            Button("Cancel", role: .cancel, action: cancel).buttonStyle(.bordered)
        case .downloaded(let location):
            Text("Saved on this device. Turn on Airplane Mode, then play it.").font(.subheadline)
            HStack {
                Button("Play Saved Video", systemImage: "play.fill") { play(location) }
                    .buttonStyle(.borderedProminent)
                Button("Delete", systemImage: "trash", role: .destructive, action: delete)
                    .buttonStyle(.bordered)
            }
        case .failed(let message):
            Text("Download failed: \(message)").foregroundStyle(.red)
            Button("Try Again", action: start).buttonStyle(.borderedProminent)
        }
    }
}
