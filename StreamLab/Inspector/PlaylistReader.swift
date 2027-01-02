import AVFoundation
import Observation

/// Downloads the two text files behind a stream, so that you can read them.
///
/// - The manifest (also called the main or multivariant playlist) lists the quality
///   levels.
/// - Each level has a playlist of its own, which lists the segments.
@MainActor
@Observable
final class PlaylistReader {
    enum State: Equatable {
        case loading
        case loaded(Files)
        case nothingPlaying
        case savedOnDevice
        case failed(String)
    }

    struct Files: Equatable {
        let manifest: PlaylistText
        let playlist: PlaylistText
        /// For example "1280x720".
        let levelName: String?
        /// False until AVPlayer has chosen a level. Then we show the first one.
        let isPlayingLevel: Bool
    }

    private(set) var state = State.loading

    func load(from player: AVPlayer) async {
        guard let item = player.currentItem, let url = (item.asset as? AVURLAsset)?.url else {
            state = .nothingPlaying
            return
        }
        guard !url.isFileURL else {
            state = .savedOnDevice
            return
        }
        do {
            let bitRate = await item.accessLog?.events.last?.indicatedBitrate
            let files = try await Self.files(at: url, playing: bitRate)
            if !Task.isCancelled { state = .loaded(files) }
        } catch {
            if !Task.isCancelled { state = .failed(error.localizedDescription) }
        }
    }

    static func files(at url: URL, playing bitRate: Double?) async throws -> Files {
        let manifest = try await playlist(at: url)
        // AVPlayer reports the bandwidth of the level it plays, copied from the manifest.
        let current = manifest.levels.first { $0.bandwidth != nil && $0.bandwidth == bitRate }
        let level = current ?? manifest.levels.first
        // A stream with one quality level can do without a manifest.
        let playlist = if let level { try await playlist(at: level.url) } else { manifest }
        return Files(
            manifest: PlaylistText(manifest), playlist: PlaylistText(playlist),
            levelName: level?.resolution, isPlayingLevel: current != nil
        )
    }

    private static func playlist(at url: URL) async throws -> HLSPlaylist {
        // The probe skips the cache. An old copy of a live playlist would be wrong.
        let playlist = try await PlaylistProbe.load(url).0
        guard playlist.isPlaylist else { throw NotAPlaylist() }
        return playlist
    }

    struct NotAPlaylist: LocalizedError {
        var errorDescription: String? { "The server answered, but not with a playlist. The link may be broken." }
    }
}

/// A playlist split into numbered lines, exactly as the server sent it.
struct PlaylistText: Equatable, Sendable {
    struct Line: Identifiable, Equatable, Sendable {
        enum Kind: Sendable { case tag, address, comment }
        /// Counted from 1, as in a text editor.
        let id: Int
        let text: String
        let kind: Kind
    }

    let lines: [Line]

    init(_ playlist: HLSPlaylist) {
        var texts = playlist.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        // The last line ends with a line break too, but nothing comes after it.
        if texts.last?.isEmpty == true { texts.removeLast() }
        lines = texts.enumerated().map { index, text in
            Line(id: index + 1, text: text, kind: text.hasPrefix("#EXT") ? .tag : text.hasPrefix("#") || text.isEmpty ? .comment : .address)
        }
    }
}
