import AVFoundation
import Observation

enum DownloadState: Equatable, Sendable {
    case notDownloaded
    case downloading(Double)
    case downloaded(URL)
    case failed(String)
}

/// Saves HLS streams for offline playback.
///
/// There must be only one background session per identifier, so this is shared.
@MainActor
@Observable
final class DownloadManager: NSObject {
    static let shared = DownloadManager()

    private var states: [String: DownloadState] = [:]

    @ObservationIgnored var backgroundEventsCompletion: (() -> Void)?
    @ObservationIgnored private let store = DownloadStore()
    @ObservationIgnored private var tasks: [String: AVAssetDownloadTask] = [:]
    @ObservationIgnored private var progressObservations: [String: NSKeyValueObservation] = [:]

    @ObservationIgnored private lazy var session = AVAssetDownloadURLSession(
        configuration: .background(withIdentifier: "coldcoder10.StreamLab.downloads"),
        assetDownloadDelegate: self,
        delegateQueue: .main
    )

    func state(of stream: VideoStream) -> DownloadState {
        states[stream.id] ?? store.location(for: stream.id, on: .finished).map(DownloadState.downloaded) ?? .notDownloaded
    }

    /// Finds downloads that kept running while the app was closed. Touching the
    /// session also makes iOS report the ones that finished in the meantime.
    func reconnect() async {
        for task in await session.allTasks {
            guard let task = task as? AVAssetDownloadTask, let id = task.taskDescription,
                  tasks[id] == nil, task.state == .running || task.state == .suspended else { continue }
            follow(task, id: id)
        }
    }

    func start(_ stream: VideoStream) {
        guard tasks[stream.id] == nil else { return }
        let configuration = AVAssetDownloadConfiguration(asset: AVURLAsset(url: stream.url), title: stream.title)
        // Save a level of at most 2 Mbps to keep the file small.
        configuration.primaryContentConfiguration.variantQualifiers = [
            AVAssetVariantQualifier(predicate: NSPredicate(format: "peakBitRate <= 2000000")),
        ]
        let task = session.makeAssetDownloadTask(downloadConfiguration: configuration)
        task.taskDescription = stream.id
        follow(task, id: stream.id)
        task.resume()
    }

    func cancel(_ stream: VideoStream) {
        tasks[stream.id]?.cancel()
    }

    func delete(_ stream: VideoStream) {
        if let location = store.location(for: stream.id, on: .finished) {
            do {
                try FileManager.default.removeItem(at: location)
            } catch {
                states[stream.id] = .failed(error.localizedDescription)
                return
            }
        }
        store.remove(stream.id, from: .finished)
        states[stream.id] = .notDownloaded
    }

    private func follow(_ task: AVAssetDownloadTask, id: String) {
        tasks[id] = task
        states[id] = .downloading(task.progress.fractionCompleted)
        progressObservations[id] = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            let fraction = progress.fractionCompleted
            Task { @MainActor [weak self] in
                // A late update must not overwrite a finished state.
                guard let self, tasks[id] != nil else { return }
                states[id] = .downloading(fraction)
            }
        }
    }

    private func finish(id: String, error: (any Error)?) {
        tasks[id] = nil
        progressObservations[id] = nil
        let location = store.location(for: id, on: .unfinished)
        store.remove(id, from: .unfinished)

        if let error {
            // An unfinished package stays on disk unless we remove it.
            if let location { try? FileManager.default.removeItem(at: location) }
            let wasCancelled = (error as? URLError)?.code == .cancelled
            states[id] = wasCancelled ? .notDownloaded : .failed(error.localizedDescription)
        } else if let location {
            store.save(location, for: id, on: .finished)
            states[id] = .downloaded(location)
        } else {
            states[id] = .failed("The download finished, but its file is missing.")
        }
    }
}

// URLSession may call its delegate from any thread, so Swift wants these methods
// outside the main actor. We asked for the main queue when creating the session,
// so `assumeIsolated` is safe, and it keeps the calls in order.
extension DownloadManager: AVAssetDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL) {
        guard let id = assetDownloadTask.taskDescription else { return }
        MainActor.assumeIsolated { store.save(location, for: id, on: .unfinished) }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let id = task.taskDescription else { return }
        MainActor.assumeIsolated { finish(id: id, error: error) }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        MainActor.assumeIsolated {
            backgroundEventsCompletion?()
            backgroundEventsCompletion = nil
        }
    }
}
