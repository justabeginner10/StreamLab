import AVFoundation
import SwiftUI

/// Lesson 16: play any stream in the app, inspect it, and compare results.
struct StreamInspectorLesson: View {
    @State private var player = ProtectedPlayer()
    @State private var recorder = StreamRecorder()
    @State private var source = StreamSource.all[0]
    @State private var results: [StreamResult] = []

    var body: some View {
        LessonScreen(lesson: .inspector, inspecting: player.engine.player, hasOwnInspector: true) {
            ProtectedPlayerView(player: player)
        } controls: {
            TransportControls(engine: player.engine)
            MenuRow(title: "Stream") {
                Picker("Stream", selection: $source) {
                    ForEach(StreamSource.Group.allCases) { group in
                        Section(group.rawValue) {
                            ForEach(StreamSource.all.filter { $0.group == group }) { Text($0.video.title).tag($0) }
                        }
                    }
                }
            }
            if source.canPlayHere {
                InspectorTabs(recorder: recorder, extraLog: player.keys?.steps.map(\.logEntry) ?? [])
            } else {
                SimulatorNotice()
            }
            ComparisonView(results: results)
        }
        .task { await recorder.run(player.engine.player) }
        .onChange(of: source, initial: true) { old, new in
            if old != new { keepResult(of: old) }
            new.play(on: player)
        }
        .onDisappear { player.engine.pause() }
    }

    private func keepResult(of source: StreamSource) {
        // In the Simulator, a FairPlay stream never replaces the one before it.
        guard source.canPlayHere else { return }
        let result = StreamResult(title: source.video.title, health: recorder.health)
        guard result.health.watched > 0 || result.health.hasFailed else { return }
        results.removeAll { $0.id == result.id }
        results.append(result)
    }
}

/// A stream from any of the earlier sections.
struct StreamSource: Identifiable, Hashable {
    enum Group: String, CaseIterable, Identifiable {
        case vod = "VOD", live = "Live", drm = "Encrypted"
        var id: Self { self }
    }

    let group: Group
    let video: VideoStream
    var protected: ProtectedStream?
    var id: String { video.id }

    var canPlayHere: Bool { protected == nil || FairPlaySupport.isAvailable }

    static let all: [StreamSource] =
        [VideoStream.bigBuckBunny, .appleAdvanced, .appleTracks].map { StreamSource(group: .vod, video: $0) }
        + [VideoStream.dwNews, .unifiedLive, .lowLatency].map { StreamSource(group: .live, video: $0) }
        + [StreamSource(group: .drm, video: .oceansAES)]
        + [ProtectedStream.fairPlayOneKey, .fairPlayThreeKeys, .hevcOneKey, .hevcThreeKeys]
            .map { StreamSource(group: .drm, video: $0.video, protected: $0) }

    @MainActor
    func play(on player: ProtectedPlayer) {
        if let protected {
            player.engine.pause()
            player.play(protected)
        } else {
            player.playUnprotected(video.url)
        }
    }
}

struct StreamResult: Identifiable, Equatable {
    let title: String
    let health: Health
    var id: String { title }
}

private struct ComparisonView: View {
    let results: [StreamResult]

    var body: some View {
        InspectorSection(title: "Compare") {
            if results.isEmpty {
                Text("Choose another stream. The one you were watching is added here.").foregroundStyle(.secondary)
            }
            ForEach(results) { result in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(result.title).fontWeight(.semibold)
                        Spacer()
                        RatingLabel(level: HealthRating(result.health).level)
                    }
                    Text(summary(result.health)).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func summary(_ health: Health) -> String {
        [
            "Started in \(InspectorFormat.seconds(health.startup))",
            "\(health.stalls) stalls",
            "average \(InspectorFormat.megabits(health.averageBitRate))",
            "watched \(TimeText.format(health.watched))",
        ].joined(separator: ", ")
    }
}
