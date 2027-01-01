import AVFoundation
import Testing
@testable import StreamLab

struct PlaybackPhaseTests {
    private func phase(
        _ status: AVPlayerItem.Status?,
        _ control: AVPlayer.TimeControlStatus = .paused,
        ended: Bool = false,
        error: String? = nil
    ) -> PlaybackPhase {
        .derive(itemStatus: status, timeControl: control, didReachEnd: ended, errorMessage: error)
    }

    @Test func followsTheVideoFromLoadingToEnd() {
        #expect(phase(nil) == .idle)
        #expect(phase(.unknown, .waitingToPlayAtSpecifiedRate) == .loading)
        #expect(phase(.readyToPlay, .playing) == .playing)
        #expect(phase(.readyToPlay, .waitingToPlayAtSpecifiedRate) == .buffering)
        #expect(phase(.readyToPlay, .paused) == .paused)
        #expect(phase(.readyToPlay, .paused, ended: true) == .ended)
    }

    @Test func anErrorWinsOverEverything() {
        #expect(phase(.failed) == .failed("This video can't be played."))
        #expect(phase(.readyToPlay, .playing, error: "Lost connection") == .failed("Lost connection"))
    }
}

struct TimeTests {
    @Test func clampsSeeksInsideTheVideo() {
        #expect(TimeMath.clamp(-5, duration: 100) == 0)
        #expect(TimeMath.clamp(120, duration: 100) == 100)
        #expect(TimeMath.clamp(30, duration: .nan) == 30)
        #expect(TimeMath.clamp(.nan, duration: 100) == 0)
    }

    @Test func findsTheBufferAroundTheCurrentTime() {
        let ranges = [0.0...20.0, 60.0...90.0]
        #expect(TimeMath.bufferedEnd(ranges: ranges, at: 65) == 90)
        #expect(TimeMath.bufferedEnd(ranges: ranges, at: 59.8) == 90)
        #expect(TimeMath.bufferedEnd(ranges: ranges, at: 40) == 40)
    }

    @Test func formatsTime() {
        #expect(TimeText.format(0) == "0:00")
        #expect(TimeText.format(75.9) == "1:15")
        #expect(TimeText.format(3_725) == "1:02:05")
        #expect(TimeText.format(.nan) == "--:--")
        #expect(TimeText.format(.infinity) == "--:--")
    }
}
