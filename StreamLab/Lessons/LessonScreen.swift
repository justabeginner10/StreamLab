import AVFoundation
import SwiftUI

/// The shared layout: a player on top, the lesson's own controls, then notes.
struct LessonScreen<Player: View, Controls: View>: View {
    let lesson: Lesson
    /// The stream inspector listens to this player. Lesson 16 has its own.
    let inspecting: AVPlayer?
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
        .modifier(InspectorButton(player: inspecting, extraLog: extraLog))
    }
}

/// Records from the moment the lesson opens, so the numbers include the start.
private struct InspectorButton: ViewModifier {
    let player: AVPlayer?
    let extraLog: [LogEntry]
    @State private var recorder = StreamRecorder()
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .task { if let player { await recorder.run(player) } }
            .toolbar {
                if player != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Stream Inspector", systemImage: "chart.xyaxis.line") { isShown.toggle() }
                    }
                }
            }
            .sheet(isPresented: $isShown) { InspectorSheet(recorder: recorder, extraLog: extraLog) }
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
