import SwiftUI

/// The shared layout: a player on top, the lesson's own controls, then notes.
struct LessonScreen<Player: View, Controls: View>: View {
    let lesson: Lesson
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
