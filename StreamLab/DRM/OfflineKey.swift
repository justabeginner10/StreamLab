import Foundation
import Observation

/// Lesson 11: gets and removes the saved key of one protected stream.
@MainActor
@Observable
final class OfflineKey {
    enum State: Equatable { case missing, loading, saved, failed(String) }

    private(set) var state: State = .missing
    private(set) var loader: FairPlayKeyLoader?

    @ObservationIgnored let store: KeyStore
    @ObservationIgnored private let stream: ProtectedStream
    /// The playlist is the only place that says which key the stream uses. We
    /// remember the name, because offline there's no playlist to read.
    @ObservationIgnored private let defaults: UserDefaults
    private var nameKey: String { "offlineKeyName.\(stream.id)" }

    init(stream: ProtectedStream, store: KeyStore = KeyStore(), defaults: UserDefaults = .standard) {
        self.stream = stream
        self.store = store
        self.defaults = defaults
        if let name = defaults.string(forKey: nameKey), store.key(for: name) != nil { state = .saved }
    }

    func save() async {
        state = .loading
        do {
            guard FairPlaySupport.isAvailable else { throw KeyError.notSupportedHere }
            let name = try await Self.keyName(of: stream.video.url)
            defaults.set(name, forKey: nameKey)
            let loader = FairPlayKeyLoader(server: stream.server, store: store)
            self.loader = loader
            loader.requestKey(named: name)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Call when the loader's log grows.
    func refresh() {
        guard state == .loading, let loader else { return }
        if let failure = loader.failure {
            state = .failed(failure)
        } else if let name = defaults.string(forKey: nameKey), store.key(for: name) != nil {
            state = .saved
        }
    }

    func remove() {
        if let name = defaults.string(forKey: nameKey) { store.remove(name) }
        defaults.removeObject(forKey: nameKey)
        loader = nil
        state = .missing
    }

    private static func keyName(of url: URL) async throws -> String {
        let main = try await HLSPlaylist.load(url)
        let playlist = if let level = main.variants.first { try await HLSPlaylist.load(level) } else { main }
        guard let uri = playlist.key?.uri else { throw URLError(.cannotParseResponse) }
        return FairPlayKeyLoader.keyName(from: uri)
    }
}
