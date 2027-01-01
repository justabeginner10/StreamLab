import SwiftUI

/// Lesson 11: a protected video needs its file and its key to play offline.
struct OfflineKeysLesson: View {
    @State private var player = ProtectedPlayer()
    @State private var key = OfflineKey(stream: .fairPlayOneKey)
    private let downloads = DownloadManager.shared
    private let stream = ProtectedStream.fairPlayOneKey

    var body: some View {
        LessonScreen(lesson: .offlineKeys, inspecting: player.engine.player, extraLog: player.keys?.steps.map(\.logEntry) ?? []) {
            ProtectedPlayerView(player: player)
        } controls: {
            SimulatorNotice()
            TransportControls(engine: player.engine)
            VStack(alignment: .leading, spacing: 12) {
                Text("1. The video").font(.headline)
                DownloadControls(
                    title: "the protected video",
                    state: downloads.state(of: stream.video),
                    start: { downloads.start(stream.video) },
                    cancel: { downloads.cancel(stream.video) },
                    play: { player.play(stream, file: $0, store: key.store) },
                    delete: {
                        player.engine.pause()
                        downloads.delete(stream.video)
                    }
                )
            }
            OfflineKeyControls(state: key.state, save: { Task { await key.save() } }, delete: key.remove)
            KeyLogView(steps: player.keys?.steps ?? key.loader?.steps ?? [])
        }
        .task { await downloads.reconnect() }
        .onChange(of: key.loader?.steps) { key.refresh() }
        .onDisappear { player.engine.pause() }
    }
}

private struct OfflineKeyControls: View {
    let state: OfflineKey.State
    let save: () -> Void
    let delete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("2. Its key").font(.headline)
            switch state {
            case .missing:
                Button("Save the Key", systemImage: "key", action: save).buttonStyle(.borderedProminent)
            case .loading:
                ProgressView("Asking for a key that can be saved")
            case .saved:
                Text("Saved on this device. Playing won't contact the license server.").font(.subheadline)
                Button("Delete the Key", systemImage: "trash", role: .destructive, action: delete).buttonStyle(.bordered)
            case .failed(let message):
                Text(message).foregroundStyle(.red)
                Button("Try Again", action: save).buttonStyle(.borderedProminent)
            }
        }
    }
}
