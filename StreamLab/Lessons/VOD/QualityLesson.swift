import AVFoundation
import SwiftUI

/// Lesson 3: see which quality level is playing, and limit it.
struct QualityLesson: View {
    @State private var engine = PlayerEngine()
    @State private var monitor = QualityMonitor()
    @State private var cap: QualityLevel?

    var body: some View {
        LessonScreen(lesson: .quality, inspecting: engine.player) {
            EnginePlayer(engine: engine)
        } controls: {
            TransportControls(engine: engine)
            MenuRow(title: "Highest quality") {
                Picker("Highest quality", selection: $cap) {
                    Text("Automatic").tag(QualityLevel?.none)
                    ForEach(monitor.levels) { level in
                        Text("\(level.height)p").tag(QualityLevel?.some(level))
                    }
                }
            }
            QualityPanel(monitor: monitor)
        }
        .task {
            let asset = AVURLAsset(url: VideoStream.appleAdvanced.url)
            engine.load(asset)
            engine.play()
            await monitor.loadLevels(of: asset)
            await monitor.watch(engine)
        }
        .onChange(of: cap) {
            if let item = engine.item { monitor.cap(item, at: cap) }
        }
        .onDisappear { engine.pause() }
    }
}

private struct QualityPanel: View {
    let monitor: QualityMonitor

    var body: some View {
        let now = monitor.snapshot
        VStack(spacing: 10) {
            ValueRow(title: "Picture size", value: monitor.pictureSize)
            ValueRow(title: "Level bitrate", value: megabits(now.levelBitRate))
            ValueRow(title: "Measured speed", value: megabits(now.measuredBitRate))
            ValueRow(title: "Downloaded", value: now.bytes.formatted(.byteCount(style: .file)))
            ValueRow(title: "Stalls", value: now.stalls.formatted())
            ValueRow(title: "Dropped frames", value: now.droppedFrames.formatted())
            ValueRow(title: "Levels used", value: now.levelHistory.map { megabits($0) }.joined(separator: " → "))
        }
    }

    private func megabits(_ bitsPerSecond: Double?) -> String {
        guard let bitsPerSecond else { return "–" }
        return "\((bitsPerSecond / 1_000_000).formatted(.number.precision(.fractionLength(1)))) Mbps"
    }
}
