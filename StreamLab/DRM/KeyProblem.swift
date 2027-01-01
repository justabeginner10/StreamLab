import Foundation

/// Lesson 10: ways to break the key exchange on purpose.
enum KeyProblem: String, CaseIterable, Identifiable {
    case wrongToken, serverUnreachable, missingCertificate, none

    var id: Self { self }

    var title: String {
        switch self {
        case .wrongToken: "Wrong token"
        case .serverUnreachable: "Server unreachable"
        case .missingCertificate: "Certificate missing"
        case .none: "None, it works"
        }
    }

    /// The working stream with one thing broken.
    var stream: ProtectedStream {
        var stream = ProtectedStream.fairPlayOneKey
        switch self {
        case .wrongToken: stream.server.headers = ["X-AxDRM-Message": "not-a-real-token"]
        // Names ending in .invalid never exist, so this always fails to connect.
        case .serverUnreachable: stream.server.licenseURL = URL(string: "https://license.invalid/")!
        case .missingCertificate: stream.server.certificateURL = URL(string: "https://vtb.axinom.com/FPScert/missing.cer")!
        case .none: break
        }
        return stream
    }
}
