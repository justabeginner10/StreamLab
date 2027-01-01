import AVFoundation
import Observation

struct TrackChoice: Identifiable, Hashable, Sendable {
    /// Position in the stream's own list. Only valid while this item is loaded.
    let id: Int
    let name: String
    let language: String?
}

/// Lists the audio and subtitle tracks of an item and switches between them.
@MainActor
@Observable
final class TrackSelector {
    private(set) var audio: [TrackChoice] = []
    private(set) var subtitles: [TrackChoice] = []
    private(set) var selectedAudio: Int?
    /// `nil` means subtitles are off.
    private(set) var selectedSubtitles: Int?

    @ObservationIgnored private var item: AVPlayerItem?
    @ObservationIgnored private var audioGroup: AVMediaSelectionGroup?
    @ObservationIgnored private var subtitleGroup: AVMediaSelectionGroup?

    func load(from item: AVPlayerItem) async {
        self.item = item
        audioGroup = try? await item.asset.loadMediaSelectionGroup(for: .audible)
        subtitleGroup = try? await item.asset.loadMediaSelectionGroup(for: .legible)
        audio = choices(in: audioGroup)
        subtitles = choices(in: subtitleGroup)
        refreshSelection()
    }

    func selectAudio(_ id: Int?) {
        select(id, in: audioGroup)
    }

    func selectSubtitles(_ id: Int?) {
        select(id, in: subtitleGroup)
    }

    private func select(_ id: Int?, in group: AVMediaSelectionGroup?) {
        guard let item, let group else { return }
        item.select(id.map { group.options[$0] }, in: group)
        refreshSelection()
    }

    private func choices(in group: AVMediaSelectionGroup?) -> [TrackChoice] {
        (group?.options ?? []).enumerated().compactMap { index, option in
            guard !option.hasMediaCharacteristic(.containsOnlyForcedSubtitles) else { return nil }
            return TrackChoice(id: index, name: option.displayName, language: option.extendedLanguageTag)
        }
    }

    /// AVPlayer makes its own first choice while it gets ready, and its choice
    /// isn't final until playback starts. Call this again at that point.
    func refreshSelection() {
        selectedAudio = selectedIndex(in: audioGroup)
        selectedSubtitles = selectedIndex(in: subtitleGroup)
    }

    private func selectedIndex(in group: AVMediaSelectionGroup?) -> Int? {
        guard let item, let group,
              let option = item.currentMediaSelection.selectedMediaOption(in: group) else { return nil }
        return group.options.firstIndex(of: option)
    }
}
