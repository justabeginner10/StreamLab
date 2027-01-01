import SwiftUI

struct HomeView: View {
    @State private var path: [Lesson] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                LessonSection(title: "1. VOD", lessons: Lesson.vod)
                LessonSection(title: "2. DRM", lessons: Lesson.drm)
                LessonSection(title: "3. Live", lessons: Lesson.live)
                LessonSection(title: "4. Inspect", lessons: Lesson.inspect)
            }
            .navigationTitle("StreamLab")
            .navigationDestination(for: Lesson.self) { LessonDestination(lesson: $0) }
        }
    }
}

private struct LessonSection: View {
    let title: String
    let lessons: [Lesson]

    var body: some View {
        Section(title) {
            ForEach(lessons) { lesson in
                NavigationLink(value: lesson) {
                    LessonRow(number: lesson.rawValue, title: lesson.title, summary: lesson.summary)
                }
            }
        }
    }
}

private struct LessonRow: View {
    let number: Int
    let title: String
    let summary: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(number, format: .number)
                .font(.title3.monospacedDigit().weight(.semibold))
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(summary).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct LessonDestination: View {
    let lesson: Lesson

    var body: some View {
        switch lesson {
        case .builtInPlayer: BuiltInPlayerLesson()
        case .ownPlayer: OwnPlayerLesson()
        case .quality: QualityLesson()
        case .tracks: TracksLesson()
        case .background: BackgroundLesson()
        case .download: DownloadLesson()
        case .simpleEncryption: SimpleEncryptionLesson()
        case .fairPlay: FairPlayLesson()
        case .severalKeys: SeveralKeysLesson()
        case .keyFailures: KeyFailuresLesson()
        case .offlineKeys: OfflineKeysLesson()
        case .liveBasics: LiveBasicsLesson()
        case .rewind: RewindLesson()
        case .recovery: RecoveryLesson()
        case .lowLatency: LowLatencyLesson()
        case .inspector: StreamInspectorLesson()
        }
    }
}
