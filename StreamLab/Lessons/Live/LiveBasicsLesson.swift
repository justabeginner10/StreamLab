import SwiftUI

/// Lesson 12: what makes a stream live.
struct LiveBasicsLesson: View {
    @State private var engine = PlayerEngine()
    @State private var watcher = PlaylistWatcher()
    @State private var stream = VideoStream.unifiedLive

    var body: some View {
        LessonScreen(lesson: .liveBasics, inspecting: engine.player) {
            EnginePlayer(engine: engine)
        } controls: {
            TransportControls(engine: engine)
            Picker("Stream", selection: $stream) {
                Text("Live").tag(VideoStream.unifiedLive)
                Text("VOD").tag(VideoStream.bigBuckBunny)
            }
            .pickerStyle(.segmented)
            PlaylistPanel(snapshot: watcher.snapshot, errorMessage: watcher.errorMessage)
        }
        .task(id: stream) {
            engine.load(stream.url)
            engine.play()
            await watcher.watch(stream.url)
        }
        .onDisappear { engine.pause() }
    }
}

private struct PlaylistPanel: View {
    let snapshot: PlaylistWatcher.Snapshot?
    let errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("The playlist right now").font(.headline).accessibilityAddTraits(.isHeader)
            if let snapshot {
                ValueRow(title: "Has an end", value: snapshot.hasEnd ? "Yes" : "No")
                ValueRow(title: "First segment's number", value: snapshot.firstSegment.formatted())
                ValueRow(title: "Segments listed", value: snapshot.segmentCount.formatted())
                ValueRow(title: "Times reloaded", value: snapshot.reloads.formatted())
            }
            if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
        }
    }
}
