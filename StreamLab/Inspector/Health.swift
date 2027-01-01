import Foundation

/// Quality of service: how well playback has gone since this video was opened.
struct Health: Equatable, Sendable {
    /// From opening the stream to the first moving picture.
    var startup: Double?
    var watched: Double = 0
    var stalls = 0
    var stallTime: Double = 0
    var droppedFrames = 0
    var errors = 0
    var bytes: Int64 = 0
    var hasFailed = false

    var buffer: Double?
    var speed: Double?
    var need: Double?

    /// Seconds watched at each picture height.
    var timeAtHeight: [Int: Double] = [:]
    /// Bitrate multiplied by the time it was watched, for the average.
    var weightedBits: Double = 0
    var weightedTime: Double = 0

    var averageBitRate: Double? { weightedTime > 0 ? weightedBits / weightedTime : nil }

    /// The part of the viewing time spent looking at a spinner.
    var stallShare: Double? {
        let total = watched + stallTime
        return total > 0 ? stallTime / total : nil
    }

    /// How many times faster the network is than it needs to be.
    var headroom: Double? {
        guard let speed, let need, need > 0 else { return nil }
        return speed / need
    }
}

struct HealthRating: Equatable, Sendable {
    enum Level: Int, Comparable, Sendable {
        case measuring, good, fair, poor

        static func < (lhs: Level, rhs: Level) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    let level: Level
    /// Everything that isn't good, worst first.
    let reasons: [String]

    /// The limits are common targets in streaming, not official rules. Change them
    /// here if your app has its own.
    init(_ health: Health) {
        guard !health.hasFailed else {
            level = .poor
            reasons = ["The video can't play."]
            return
        }
        guard health.watched > 0 || health.startup != nil else {
            level = .measuring
            reasons = []
            return
        }

        var findings: [(Level, String)] = []
        if let startup = health.startup, startup > 2 {
            findings.append((startup > 5 ? .poor : .fair, "It took \(Self.number(startup)) s to start."))
        }
        if health.stalls > 0, let share = health.stallShare, share > 0.005 {
            let percent = share.formatted(.percent.precision(.fractionLength(1)))
            findings.append((share > 0.02 ? .poor : .fair, "\(percent) of the time was spent waiting."))
        }
        let droppedPerMinute = Double(health.droppedFrames) / max(health.watched / 60, 1)
        if droppedPerMinute > 10 {
            findings.append((droppedPerMinute > 60 ? .poor : .fair, "\(health.droppedFrames.formatted()) frames were dropped."))
        }
        if let headroom = health.headroom, headroom < 1.2 {
            findings.append((.fair, "The network is barely fast enough for this quality."))
        }
        if health.errors > 0 {
            findings.append((.fair, health.errors == 1 ? "1 error was logged, but playback continued." : "\(health.errors) errors were logged, but playback continued."))
        }
        findings.sort { $0.0 > $1.0 }
        level = findings.first?.0 ?? .good
        reasons = findings.map(\.1)
    }

    private static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }
}
