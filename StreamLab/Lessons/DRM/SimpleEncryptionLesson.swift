import SwiftUI

/// Lesson 7: play an AES-128 stream, then open a segment by hand.
struct SimpleEncryptionLesson: View {
    @State private var engine = PlayerEngine()
    @State private var inspector = EncryptionInspector()
    private let stream = VideoStream.oceansAES

    var body: some View {
        LessonScreen(lesson: .simpleEncryption, inspecting: engine.player) {
            EnginePlayer(engine: engine)
        } controls: {
            TransportControls(engine: engine)
            InspectorPanel(result: inspector.result, errorMessage: inspector.errorMessage)
        }
        .task {
            engine.load(stream.url)
            engine.play()
            await inspector.inspect(stream.url)
        }
        .onDisappear { engine.pause() }
    }
}

private struct InspectorPanel: View {
    let result: EncryptionInspector.Result?
    let errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Opening a segment by hand").font(.headline).accessibilityAddTraits(.isHeader)
            if let result {
                BytesRow(title: "1. The playlist says", value: result.keyLine)
                BytesRow(title: "2. The key, free to download", value: result.key)
                BytesRow(title: "3. First segment, locked", value: result.locked)
                BytesRow(title: "4. The same segment, opened", value: result.opened)
            } else if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            } else {
                ProgressView("Downloading the playlist, key and segment")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BytesRow: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(value).font(.footnote.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
        }
    }
}
