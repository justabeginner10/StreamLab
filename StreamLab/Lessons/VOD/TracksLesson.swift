import SwiftUI

/// Lesson 4: choose a soundtrack and subtitles.
struct TracksLesson: View {
    @State private var engine = PlayerEngine()
    @State private var tracks = TrackSelector()

    var body: some View {
        LessonScreen(lesson: .tracks, inspecting: engine.player) {
            EnginePlayer(engine: engine)
        } controls: {
            TransportControls(engine: engine)
            VStack(spacing: 10) {
                TrackPicker(title: "Audio", choices: tracks.audio, offTitle: nil,
                            selected: tracks.selectedAudio, select: tracks.selectAudio)
                TrackPicker(title: "Subtitles", choices: tracks.subtitles, offTitle: "Off",
                            selected: tracks.selectedSubtitles, select: tracks.selectSubtitles)
            }
        }
        .task {
            engine.load(VideoStream.appleTracks.url)
            engine.play()
            if let item = engine.item { await tracks.load(from: item) }
        }
        .onChange(of: engine.phase) { tracks.refreshSelection() }
        .onDisappear { engine.pause() }
    }
}

private struct TrackPicker: View {
    let title: String
    let choices: [TrackChoice]
    let offTitle: String?
    let selected: Int?
    let select: (Int?) -> Void

    var body: some View {
        MenuRow(title: title) {
            Picker(title, selection: Binding(get: { selected }, set: { select($0) })) {
                if let offTitle { Text(offTitle).tag(Int?.none) }
                ForEach(choices) { Text($0.name).tag(Int?.some($0.id)) }
            }
            .disabled(choices.isEmpty)
        }
    }
}
