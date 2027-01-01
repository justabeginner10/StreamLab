import Foundation

/// Downloads a playlist and notes how the connection was made.
///
/// The delegate's calls come in a fixed order: data, then connection details, then
/// completion. So we finish only on completion, when everything is there.
final class PlaylistProbe: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    struct Connection: Equatable, Sendable {
        var httpVersion: String?
        var tlsVersion: String?
    }

    // URLSession calls the delegate on one serial queue, so these never overlap.
    private var data = Data()
    private var connection = Connection()
    private let continuation: CheckedContinuation<(Data, Connection), any Error>

    private init(_ continuation: CheckedContinuation<(Data, Connection), any Error>) {
        self.continuation = continuation
    }

    static func load(_ url: URL) async throws -> (HLSPlaylist, Connection) {
        // An answer from the cache has no connection to describe, and for a live
        // stream it would be out of date as well.
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        let task = URLSession.shared.dataTask(with: request)
        let (data, connection) = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                task.delegate = PlaylistProbe(continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
        return (HLSPlaylist(text: String(decoding: data, as: UTF8.self), url: url), connection)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        self.data.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let last = metrics.transactionMetrics.last else { return }
        connection.httpVersion = switch last.networkProtocolName {
        case "h3": "HTTP/3"
        case "h2": "HTTP/2"
        case "http/1.1": "HTTP/1.1"
        default: last.networkProtocolName
        }
        connection.tlsVersion = switch last.negotiatedTLSProtocolVersion {
        case .TLSv13: "TLS 1.3"
        case .TLSv12: "TLS 1.2"
        default: nil
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        if let error {
            continuation.resume(throwing: error)
        } else {
            continuation.resume(returning: (data, connection))
        }
    }
}
