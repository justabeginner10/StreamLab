import Foundation
import Security

enum KeyError: LocalizedError, Equatable {
    case certificateUnavailable(status: Int)
    case notACertificate
    case licenseRefused(status: Int)
    case serverProblem(status: Int)
    case cannotSaveKeys
    case notSupportedHere

    var errorDescription: String? {
        switch self {
        case .certificateUnavailable(let status): "The app certificate couldn't be downloaded (HTTP \(status))."
        case .notACertificate: "The certificate address returned something that isn't a certificate."
        case .licenseRefused(let status): "The license server refused to give a key (HTTP \(status)). Check the token."
        case .serverProblem(let status): "The license server has a problem (HTTP \(status))."
        case .cannotSaveKeys: "This device can't save keys for offline use."
        case .notSupportedHere: "FairPlay doesn't work in the Simulator."
        }
    }
}

/// Decides whether asking again could help.
struct RetryPolicy: Sendable {
    var waits: [Duration] = [.milliseconds(500), .seconds(1)]

    /// How long to wait before another try, or `nil` to give up.
    func wait(afterFailure count: Int, error: any Error) -> Duration? {
        guard count <= waits.count, Self.mayRecover(error) else { return nil }
        return waits[count - 1]
    }

    /// A refused token will be refused again. A lost connection may come back.
    static func mayRecover(_ error: any Error) -> Bool {
        switch error {
        case KeyError.serverProblem: true
        case let error as URLError:
            [.timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost,
             .cannotFindHost, .dnsLookupFailed].contains(error.code)
        default: false
        }
    }
}

/// Talks to the two web addresses FairPlay needs. Nothing here is secret: the
/// request and the answer are both locked before they travel.
struct LicenseClient: Sendable {
    let server: FairPlayServer
    var policy = RetryPolicy()

    func certificate(onRetry: @MainActor (any Error) -> Void) async throws -> Data {
        let data = try await send(URLRequest(url: server.certificateURL), onRetry: onRetry) {
            .certificateUnavailable(status: $0)
        }
        // Some servers answer a wrong address with a web page and "200 OK". iOS
        // would only say "Cannot Open", so check here and give a clear reason.
        guard SecCertificateCreateWithData(nil, data as CFData) != nil else { throw KeyError.notACertificate }
        return data
    }

    /// Sends the locked request (SPC) and returns the locked key (CKC).
    func key(for request: Data, onRetry: @MainActor (any Error) -> Void) async throws -> Data {
        var post = URLRequest(url: server.licenseURL)
        post.httpMethod = "POST"
        post.httpBody = request
        post.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        for (name, value) in server.headers { post.setValue(value, forHTTPHeaderField: name) }
        return try await send(post, onRetry: onRetry) { .licenseRefused(status: $0) }
    }

    private func send(
        _ request: URLRequest,
        onRetry: @MainActor (any Error) -> Void,
        refusal: (Int) -> KeyError
    ) async throws -> Data {
        var request = request
        request.timeoutInterval = 10
        var failures = 0
        while true {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if status == 200 { return data }
                throw status >= 500 || status == 429 ? KeyError.serverProblem(status: status) : refusal(status)
            } catch {
                failures += 1
                guard let wait = policy.wait(afterFailure: failures, error: error) else { throw error }
                await onRetry(error)
                try await Task.sleep(for: wait)
            }
        }
    }
}
