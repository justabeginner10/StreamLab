import AVFoundation
import SwiftUI

/// The stream's manifest and the playlist of the current quality level, as text.
struct PlaylistSheet: View {
    let player: AVPlayer
    @State private var reader = PlaylistReader()
    @State private var page = Page.manifest
    @State private var reloads = 0
    @Environment(\.dismiss) private var dismiss

    enum Page: String, CaseIterable, Identifiable {
        case manifest = "Manifest", playlist = "Playlist"
        var id: Self { self }
    }

    var body: some View {
        NavigationStack {
            PlaylistContent(state: reader.state, page: $page)
                .navigationTitle("Manifest and Playlist")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        // A live playlist changes every few seconds, and the quality level can too.
                        Button("Reload", systemImage: "arrow.clockwise") { reloads += 1 }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .task(id: reloads) { await reader.load(from: player) }
    }
}

private struct PlaylistContent: View {
    let state: PlaylistReader.State
    @Binding var page: PlaylistSheet.Page

    var body: some View {
        switch state {
        case .loading:
            ProgressView("Downloading the manifest and playlist")
        case .loaded(let files):
            VStack(spacing: 0) {
                Picker("File", selection: $page) {
                    ForEach(PlaylistSheet.Page.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding([.horizontal, .bottom])
                switch page {
                case .manifest:
                    PlaylistTextView(
                        explanation: "The file the app opens first. It lists every quality level and where to find its playlist.",
                        text: files.manifest
                    )
                case .playlist:
                    PlaylistTextView(explanation: explanation(files), text: files.playlist)
                }
            }
        case .nothingPlaying:
            ContentUnavailableView("No stream is open", systemImage: "play.slash",
                                   description: Text(FairPlaySupport.isAvailable
                                       ? "Start a video, then tap Reload."
                                       : "Start a video, then tap Reload. FairPlay streams only open on a real device."))
        case .savedOnDevice:
            ContentUnavailableView("Playing a saved video", systemImage: "arrow.down.circle",
                                   description: Text("It plays from this device, so no manifest is downloaded."))
        case .failed(let message):
            ContentUnavailableView("Can't show the manifest", systemImage: "exclamationmark.triangle",
                                   description: Text(message))
        }
    }

    private func explanation(_ files: PlaylistReader.Files) -> String {
        let level = files.levelName.map { " (\($0))" } ?? ""
        let which = files.isPlayingLevel ? "The quality level playing now\(level)." : "The first quality level\(level)."
        return "\(which) It lists the segments in the order they play."
    }
}

private struct PlaylistTextView: View {
    let explanation: String
    let text: PlaylistText

    var body: some View {
        ScrollView {
            // Long videos have thousands of lines, so only build the visible ones.
            LazyVStack(alignment: .leading, spacing: 6) {
                Text(explanation).font(.footnote).foregroundStyle(.secondary).padding(.bottom, 8)
                ForEach(text.lines) { LineRow(line: $0) }
            }
            .padding(.horizontal)
            .padding(.bottom, 32)
        }
    }
}

private struct LineRow: View {
    let line: PlaylistText.Line
    @ScaledMetric(relativeTo: .caption) private var numberWidth = 32

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(line.id, format: .number.grouping(.never))
                .foregroundStyle(.tertiary)
                .frame(minWidth: numberWidth, alignment: .trailing)
                .accessibilityHidden(true)
            // An empty text has no baseline, which would make a blank line too tall.
            Text(verbatim: line.text.isEmpty ? " " : line.text)
                .foregroundStyle(color)
                // "zxx" means it isn't in any language. Otherwise iOS adds hyphens where
                // it breaks long addresses, and they look like part of the address.
                .typesettingLanguage(Locale.Language(identifier: "zxx"))
                .textSelection(.enabled)
        }
        .font(.caption.monospaced())
    }

    private var color: AnyShapeStyle {
        switch line.kind {
        case .tag: AnyShapeStyle(.primary)
        case .address: AnyShapeStyle(.tint)
        case .comment: AnyShapeStyle(.secondary)
        }
    }
}
