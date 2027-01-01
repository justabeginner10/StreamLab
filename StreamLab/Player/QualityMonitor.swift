import AVFoundation
import Observation

/// One quality level offered by the stream.
struct QualityLevel: Identifiable, Hashable, Sendable {
    let width: Int
    let height: Int
    let peakBitRate: Double
    var id: Int { height }
}

/// The numbers we need from one access log entry. AVPlayer's own entry type
/// can't be created in a test, so we copy the values out.
struct AccessLogSample: Equatable, Sendable {
    var levelBitRate: Double
    var measuredBitRate: Double
    var stalls: Int
    var droppedFrames: Int
    var bytes: Int64
}

struct QualitySnapshot: Equatable, Sendable {
    var levelBitRate: Double?
    var measuredBitRate: Double?
    var stalls = 0
    var droppedFrames = 0
    var bytes: Int64 = 0
    /// Level bitrates in the order they were used, without repeats in a row.
    var levelHistory: [Double] = []

    init() {}

    /// Each entry counts only its own stretch of playback, so totals need every
    /// entry. AVPlayer uses negative numbers for "not known yet".
    init(samples: [AccessLogSample]) {
        levelBitRate = samples.last.flatMap { $0.levelBitRate > 0 ? $0.levelBitRate : nil }
        measuredBitRate = samples.last.flatMap { $0.measuredBitRate > 0 ? $0.measuredBitRate : nil }
        for sample in samples {
            stalls += max(0, sample.stalls)
            droppedFrames += max(0, sample.droppedFrames)
            bytes += max(0, sample.bytes)
            if sample.levelBitRate > 0, levelHistory.last != sample.levelBitRate {
                levelHistory.append(sample.levelBitRate)
            }
        }
    }
}

@MainActor
@Observable
final class QualityMonitor {
    private(set) var levels: [QualityLevel] = []
    private(set) var snapshot = QualitySnapshot()
    private(set) var pictureSize = "–"

    func loadLevels(of asset: AVURLAsset) async {
        guard let variants = try? await asset.load(.variants) else { return }
        // Streams often offer one size at several bitrates. Keep the highest.
        var best: [Int: QualityLevel] = [:]
        for variant in variants {
            guard let size = variant.videoAttributes?.presentationSize, size.height > 0 else { continue }
            let level = QualityLevel(
                width: Int(size.width),
                height: Int(size.height),
                peakBitRate: variant.peakBitRate ?? 0
            )
            if level.peakBitRate >= best[level.height]?.peakBitRate ?? 0 { best[level.height] = level }
        }
        levels = best.values.sorted { $0.height < $1.height }
    }

    /// Reads the log once a second until the surrounding task is cancelled.
    func watch(_ engine: PlayerEngine) async {
        while !Task.isCancelled {
            if let item = engine.item { await read(item) }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// `nil` removes the cap and lets AVPlayer choose freely again.
    func cap(_ item: AVPlayerItem, at level: QualityLevel?) {
        item.preferredMaximumResolution = level.map { CGSize(width: $0.width, height: $0.height) } ?? .zero
    }

    /// Building the log can take a while, so we wait for it off the main thread.
    private func read(_ item: AVPlayerItem) async {
        let size = item.presentationSize
        pictureSize = size == .zero ? "–" : "\(Int(size.width)) × \(Int(size.height))"
        let events = await item.accessLog?.events ?? []
        snapshot = QualitySnapshot(samples: events.map {
            AccessLogSample(
                levelBitRate: $0.indicatedBitrate,
                measuredBitRate: $0.observedBitrate,
                stalls: $0.numberOfStalls,
                droppedFrames: $0.numberOfDroppedVideoFrames,
                bytes: $0.numberOfBytesTransferred
            )
        })
    }
}
