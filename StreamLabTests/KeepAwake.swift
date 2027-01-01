import UIKit

/// An iPhone that locks itself during a test run stops all video, and every
/// playback test fails. Suites that play something call this first.
@MainActor
func keepScreenAwake() {
    UIApplication.shared.isIdleTimerDisabled = true
}
