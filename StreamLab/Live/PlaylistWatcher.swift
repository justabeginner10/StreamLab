import Foundation
import Observation

/// Loads a playlist again and again, like AVPlayer does for live streams, so
/// that you can watch it change.
@MainActor
@Observable
final class PlaylistWatcher {
    struct Snapshot: Equatable {
        let firstSegment: UInt64
        let segmentCount: Int
        let hasEnd: Bool
        let reloads: Int
    }

    private(set) var snapshot: Snapshot?
    private(set) var errorMessage: String?

    /// Runs until the surrounding task is cancelled.
    func watch(_ url: URL) async {
        snapshot = nil
        errorMessage = nil
        var level: URL?
        var reloads = 0
        while !Task.isCancelled {
            do {
                if level == nil { level = try await HLSPlaylist.load(url).variants.first ?? url }
                let playlist = try await HLSPlaylist.load(level ?? url)
                snapshot = Snapshot(
                    firstSegment: playlist.firstSequenceNumber,
                    segmentCount: playlist.segments.count,
                    hasEnd: playlist.hasEnd,
                    reloads: reloads
                )
                errorMessage = nil
                // A finished playlist never changes.
                if playlist.hasEnd { return }
                reloads += 1
            } catch {
                if Task.isCancelled { return }
                errorMessage = error.localizedDescription
            }
            try? await Task.sleep(for: .seconds(4))
        }
    }
}
