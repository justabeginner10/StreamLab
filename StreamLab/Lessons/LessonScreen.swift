import AVFoundation
import SwiftUI

/// The shared layout: a player on top, the lesson's own controls, then notes.
struct LessonScreen<Player: View, Controls: View>: View {
    let lesson: Lesson
    /// The stream inspector and the manifest button look at this player.
    let inspecting: AVPlayer
    /// Lesson 16 shows the inspector on the page, so it needs no button for it.
    var hasOwnInspector = false
    /// Steps that only the lesson knows, such as the DRM key exchange.
    var extraLog: [LogEntry] = []
    @ViewBuilder let player: Player
    @ViewBuilder let controls: Controls

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                player
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .background(.black)
                VStack(alignment: .leading, spacing: 24) {
                    controls
                    NotesView(notes: lesson.notes)
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle(lesson.title)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(StreamButtons(player: inspecting, hasOwnInspector: hasOwnInspector, extraLog: extraLog))
    }
}

/// Two ways to look inside the stream: its manifest and playlist, and the inspector.
private struct StreamButtons: ViewModifier {
    let player: AVPlayer
    let hasOwnInspector: Bool
    let extraLog: [LogEntry]
    @State private var recorder = StreamRecorder()
    @State private var tool = StreamTool.playlists
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            // Records from the moment the lesson opens, so the numbers include the start.
            .task { if !hasOwnInspector { await recorder.run(player) } }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Manifest and Playlist", systemImage: "doc.plaintext") { show(.playlists) }
                    if !hasOwnInspector {
                        Button("Stream Inspector", systemImage: "chart.xyaxis.line") { show(.inspector) }
                    }
                }
            }
            .sheet(isPresented: $isShown) {
                StreamToolSheet(tool: $tool, player: player, recorder: recorder, extraLog: extraLog)
                    .presentationDetents([.medium, .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
    }

    /// The buttons stay usable while the sheet is open, so a second tap closes it.
    private func show(_ new: StreamTool) {
        isShown = !(isShown && tool == new)
        tool = new
    }
}

private enum StreamTool { case playlists, inspector }

/// One sheet whose content changes. Replacing one sheet with another would open the
/// new one at full height, over the video.
private struct StreamToolSheet: View {
    @Binding var tool: StreamTool
    let player: AVPlayer
    let recorder: StreamRecorder
    let extraLog: [LogEntry]

    var body: some View {
        switch tool {
        case .playlists: PlaylistSheet(player: player)
        case .inspector: InspectorSheet(recorder: recorder, extraLog: extraLog)
        }
    }
}

private struct NotesView: View {
    let notes: LessonNotes

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            NoteSection(title: "What's happening") {
                ForEach(notes.ideas, id: \.self) { Text($0) }
            }
            NoteSection(title: "Read the code") {
                ForEach(notes.files, id: \.self) { Text($0).font(.footnote.monospaced()).foregroundStyle(.secondary) }
            }
            NoteSection(title: "Your turn") { Text(notes.exercise) }
        }
        .textSelection(.enabled)
    }
}

private struct NoteSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// A label on the left and a menu on the right.
struct MenuRow<Menu: View>: View {
    let title: String
    @ViewBuilder let menu: Menu

    var body: some View {
        HStack {
            // The picker already has this name, so VoiceOver would say it twice.
            Text(title).accessibilityHidden(true)
            Spacer()
            menu
        }
    }
}

/// A label on the left and a changing value on the right.
struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        LabeledContent(title) { Text(value).monospacedDigit() }
            .accessibilityElement(children: .combine)
    }
}
