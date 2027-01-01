import Foundation

enum TimeMath {
    /// Keeps a seek target inside the video. Before the video has loaded the
    /// duration is zero or not a number, so only the lower limit applies.
    static func clamp(_ target: Double, duration: Double) -> Double {
        guard target.isFinite else { return 0 }
        guard duration.isFinite, duration > 0 else { return max(0, target) }
        return min(max(0, target), duration)
    }

    /// The end of the buffered stretch that contains the current time.
    /// After seeking around there can be several separate stretches.
    static func bufferedEnd(ranges: [ClosedRange<Double>], at time: Double) -> Double {
        // Ranges can start a few milliseconds after the time we asked for.
        ranges.first { $0.lowerBound - 0.5 <= time && time <= $0.upperBound }?.upperBound ?? time
    }
}

enum TimeText {
    static func format(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "--:--" }
        let total = Int(seconds)
        let (hours, minutes, secs) = (total / 3600, total / 60 % 60, total % 60)
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }
}
