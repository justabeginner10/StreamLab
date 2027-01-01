import AVFoundation
import Observation

/// One line in the on-screen log.
struct KeyStep: Identifiable, Equatable, Sendable {
    enum Kind: Sendable { case asked, working, done, failed }
    let id: Int
    let date: Date
    let kind: Kind
    let title: String
    let detail: String
}

/// Answers AVPlayer when it needs a FairPlay key, and writes down every step.
///
/// The exchange has four parts:
/// 1. AVPlayer finds a `skd://` address in the playlist and asks us for that key.
/// 2. iOS makes a locked request (the SPC) from the app certificate and the key's
///    name. Only the license server can open it.
/// 3. We send it with a token that proves the viewer may watch. The server
///    answers with a locked key (the CKC). Only this device can open that.
/// 4. We hand the answer to iOS. The app itself never sees the real key.
@MainActor
@Observable
final class FairPlayKeyLoader: NSObject {
    private(set) var steps: [KeyStep] = []
    /// Names of the keys AVPlayer has asked for and the ones it has accepted.
    private(set) var requestedKeys: Set<String> = []
    private(set) var acceptedKeys: Set<String> = []
    private(set) var savedKeys: Set<String> = []
    /// Why the last key failed, in words a person can use.
    private(set) var failure: String?

    @ObservationIgnored private let client: LicenseClient
    /// Lesson 11: with a store, keys are saved and used again offline.
    @ObservationIgnored private let store: KeyStore?
    @ObservationIgnored private let session = AVContentKeySession(keySystem: .fairPlayStreaming)
    @ObservationIgnored private var certificateDownload: Task<Data, any Error>?

    init(server: FairPlayServer, store: KeyStore? = nil) {
        client = LicenseClient(server: server)
        self.store = store
        super.init()
        session.setDelegate(self, queue: .main)
    }

    /// Call this before the asset is played, or AVPlayer has nobody to ask.
    func attach(to asset: AVURLAsset) {
        session.addContentKeyRecipient(asset)
    }

    /// Lesson 11: gets a key before anything is played.
    func requestKey(named name: String) {
        session.processContentKeyRequest(withIdentifier: "skd://\(name)", initializationData: nil, options: nil)
    }

    /// `skd://abc:123` becomes `abc:123`. What the server expects here differs
    /// between DRM vendors; Axinom wants everything after the slashes.
    nonisolated static func keyName(from identifier: Any?) -> String {
        let text = identifier as? String ?? ""
        return text.hasPrefix("skd://") ? String(text.dropFirst("skd://".count)) : text
    }

    // MARK: Answering

    private func answer(_ request: AVContentKeyRequest) async {
        let name = Self.keyName(from: request.identifier)
        do {
            let key = try await fetchKey(for: request, name: name)
            request.processContentKeyResponse(AVContentKeyResponse(fairPlayStreamingKeyResponseData: key))
        } catch {
            fail(request, with: error)
        }
    }

    private func answerForSaving(_ request: AVPersistableContentKeyRequest, store: KeyStore) async {
        let name = Self.keyName(from: request.identifier)
        do {
            if let saved = store.key(for: name) {
                log(.done, "Used the saved key", "The license server wasn't contacted.")
                request.processContentKeyResponse(AVContentKeyResponse(fairPlayStreamingKeyResponseData: saved))
                return
            }
            let answer = try await fetchKey(for: request, name: name)
            // The server's answer works once. iOS turns it into a key we can keep.
            let key = try request.persistableContentKey(fromKeyVendorResponse: answer)
            try store.save(key, for: name)
            savedKeys.insert(name)
            log(.done, "Saved the key on this device", size(key))
            request.processContentKeyResponse(AVContentKeyResponse(fairPlayStreamingKeyResponseData: key))
        } catch {
            fail(request, with: error)
        }
    }

    private func fetchKey(for request: AVContentKeyRequest, name: String) async throws -> Data {
        let certificate = try await certificate()
        let lockedRequest = try await request.makeStreamingContentKeyRequestData(
            forApp: certificate,
            contentIdentifier: Data(name.utf8)
        )
        log(.working, "Made a locked request (SPC)", "\(short(name)), \(size(lockedRequest)). Only the license server can open it.")
        let answer = try await client.key(for: lockedRequest, onRetry: logRetry)
        log(.working, "Got a locked key (CKC)", "\(short(name)), \(size(answer)). Only this device can open it.")
        return answer
    }

    /// Several keys can be requested at once, but one certificate serves them all.
    private func certificate() async throws -> Data {
        if let certificateDownload { return try await certificateDownload.value }
        let download = Task {
            let data = try await client.certificate(onRetry: logRetry)
            log(.working, "Got the app certificate", "\(size(data)). It says which company is asking.")
            return data
        }
        certificateDownload = download
        do {
            return try await download.value
        } catch {
            // AVPlayer asks once more after a failure. Let that try start fresh.
            certificateDownload = nil
            throw error
        }
    }

    private func fail(_ request: AVContentKeyRequest, with error: any Error) {
        failure = error.localizedDescription
        log(.failed, "No key", error.localizedDescription)
        // Always answer, even with an error. Otherwise AVPlayer waits forever.
        request.processContentKeyResponseError(error)
    }

    private func playerAsked(_ request: AVContentKeyRequest) {
        let name = Self.keyName(from: request.identifier)
        requestedKeys.insert(name)
        log(.asked, "AVPlayer asks for a key", short(name))

        guard store != nil else {
            Task { await answer(request) }
            return
        }
        do {
            // Keys that can be saved need a different kind of request. iOS makes
            // one and hands it to us in a second call.
            try request.respondByRequestingPersistableContentKeyRequestAndReturnError()
        } catch {
            fail(request, with: KeyError.cannotSaveKeys)
        }
    }

    private func playerAccepted(_ name: String) {
        acceptedKeys.insert(name)
        failure = nil
        log(.done, "Key accepted", "\(short(name)). iOS can decrypt with it now. The app never saw the real key.")
    }

    private func playerRejected(_ error: any Error) {
        // Our own errors were logged when they happened.
        guard failure == nil else { return }
        failure = error.localizedDescription
        log(.failed, "iOS rejected the key", error.localizedDescription)
    }

    // MARK: Log

    private func logRetry(_ error: any Error) {
        log(.failed, "Trying again", error.localizedDescription)
    }

    private func log(_ kind: KeyStep.Kind, _ title: String, _ detail: String) {
        steps.append(KeyStep(id: steps.count, date: .now, kind: kind, title: title, detail: detail))
    }

    /// Enough of the long key name to tell keys apart.
    private func short(_ name: String) -> String {
        "Key \(name.prefix(8))"
    }

    private func size(_ data: Data) -> String {
        "\(data.count.formatted()) bytes"
    }
}

// The session may call its delegate from any thread, so these methods are outside
// the main actor. We asked for the main queue, which makes `assumeIsolated` safe.
extension FairPlayKeyLoader: AVContentKeySessionDelegate {
    nonisolated func contentKeySession(_ session: AVContentKeySession, didProvide keyRequest: AVContentKeyRequest) {
        MainActor.assumeIsolated { playerAsked(keyRequest) }
    }

    nonisolated func contentKeySession(
        _ session: AVContentKeySession,
        didProvide keyRequest: AVPersistableContentKeyRequest
    ) {
        MainActor.assumeIsolated {
            guard let store else { return }
            Task { await answerForSaving(keyRequest, store: store) }
        }
    }

    /// iOS sometimes replaces a saved key, for example when its time limit starts
    /// with the first playback. The old one stops working, so save the new one.
    nonisolated func contentKeySession(
        _ session: AVContentKeySession,
        didUpdatePersistableContentKey persistableContentKey: Data,
        forContentKeyIdentifier keyIdentifier: Any
    ) {
        let name = Self.keyName(from: keyIdentifier)
        MainActor.assumeIsolated { try? store?.save(persistableContentKey, for: name) }
    }

    nonisolated func contentKeySession(
        _ session: AVContentKeySession,
        contentKeyRequestDidSucceed keyRequest: AVContentKeyRequest
    ) {
        let name = Self.keyName(from: keyRequest.identifier)
        MainActor.assumeIsolated { playerAccepted(name) }
    }

    nonisolated func contentKeySession(
        _ session: AVContentKeySession,
        contentKeyRequest keyRequest: AVContentKeyRequest,
        didFailWithError error: any Error
    ) {
        MainActor.assumeIsolated { playerRejected(error) }
    }
}
