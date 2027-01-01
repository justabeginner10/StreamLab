import Foundation

/// Which part of the stream is on screen. AVPlayer doesn't say, so we look it up
/// in the playlist.
struct SegmentPosition: Equatable, Sendable {
    let number: UInt64
    /// Place in the playlist, counted from 1.
    let index: Int
    let count: Int
    let elapsed: Double
    let length: Double

    /// A live playlist keeps moving, so only the segment's own number identifies it.
    func name(isLive: Bool) -> String {
        isLive ? "Segment \(number.formatted())" : "Segment \(index.formatted()) of \(count.formatted())"
    }

    /// VOD: the playlist starts at zero, so the player's position is enough.
    static func find(at time: Double, in timeline: [HLSPlaylist.Segment]) -> SegmentPosition? {
        position(in: timeline) { time - $0.start }
    }

    /// Live: the player's seconds don't match the playlist's, but dates do.
    static func find(at date: Date, in timeline: [HLSPlaylist.Segment]) -> SegmentPosition? {
        position(in: timeline) { segment in segment.date.map { date.timeIntervalSince($0) } }
            ?? continuing(timeline, at: date)
    }

    /// Close to live, the current segment may be newer than our copy of the
    /// playlist. Live segments have a steady length, so count on from the last one.
    /// Further than a few segments ahead would be guessing.
    private static func continuing(_ timeline: [HLSPlaylist.Segment], at date: Date) -> SegmentPosition? {
        guard let last = timeline.last, let lastDate = last.date, last.duration > 0 else { return nil }
        let beyond = date.timeIntervalSince(lastDate)
        let steps = Int(beyond / last.duration)
        guard (1...6).contains(steps) else { return nil }
        return SegmentPosition(
            number: last.number + UInt64(steps), index: timeline.count + steps, count: timeline.count + steps,
            elapsed: beyond - Double(steps) * last.duration, length: last.duration
        )
    }

    private static func position(
        in timeline: [HLSPlaylist.Segment],
        elapsed: (HLSPlaylist.Segment) -> Double?
    ) -> SegmentPosition? {
        for (index, segment) in timeline.enumerated() {
            guard let seconds = elapsed(segment), seconds >= 0, seconds < segment.duration else { continue }
            return SegmentPosition(
                number: segment.number, index: index + 1, count: timeline.count,
                elapsed: seconds, length: segment.duration
            )
        }
        return nil
    }
}
