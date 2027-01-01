import AVFoundation

/// Turns the app's audio session on and off without blocking the main thread.
///
/// The app has one audio session, so this is shared. Each request waits for the
/// one before it. Otherwise, leaving a lesson and quickly opening it again could
/// let a slow "off" arrive after the new "on", and silence the video.
@MainActor
final class AudioSession {
    static let shared = AudioSession()

    private var lastRequest: Task<Void, Never>?

    /// Returns when iOS is ready to play sound, or throws if it refuses.
    func activate() async throws {
        try await enqueue {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback)
            _ = try await session.activate(options: [])
        }.value
    }

    /// Lets music from another app start again. Nobody needs to wait for this.
    func deactivate() {
        _ = enqueue {
            _ = try await AVAudioSession.sharedInstance().deactivate(options: .notifyOthersOnDeactivation)
        }
    }

    private func enqueue(_ work: @escaping @MainActor () async throws -> Void) -> Task<Void, any Error> {
        let previous = lastRequest
        let task = Task {
            await previous?.value
            try await work()
        }
        lastRequest = Task { _ = await task.result }
        return task
    }
}
