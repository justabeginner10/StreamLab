import Foundation

/// The decisions behind live playback, kept free of AVPlayer so they're easy to
/// read and test. All times are in seconds.
enum LiveMath {
    /// The position can be a moment past the window's end, because the window
    /// grows one segment at a time. That still means "not behind".
    static func behind(position: Double, window: ClosedRange<Double>) -> Double {
        max(0, window.upperBound - position)
    }

    /// How far behind still counts as live. `recommended` is about three
    /// segments, so this allows for the window growing in steps.
    static func liveTolerance(recommended: Double) -> Double {
        max(4, recommended * 0.5)
    }

    /// Someone who chose live but has fallen well behind should be moved forward.
    /// Someone who rewound on purpose must be left alone.
    static func shouldCatchUp(wantsLive: Bool, behind: Double, tolerance: Double) -> Bool {
        wantsLive && behind > tolerance + 10
    }

    /// Waits before each try to reconnect. The first one is almost immediate.
    static let reconnectWaits: [Double] = [0.5, 1, 2, 4, 8, 8]

    /// How long endless buffering may last before we call it a lost connection.
    static let stallLimit: Double = 12
}
