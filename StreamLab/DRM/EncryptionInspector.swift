import Foundation
import Observation

/// Does by hand what AVPlayer does for an AES-128 stream.
@MainActor
@Observable
final class EncryptionInspector {
    struct Result: Equatable {
        let keyLine: String
        let key: String
        let locked: String
        let opened: String
    }

    private(set) var result: Result?
    private(set) var errorMessage: String?

    func inspect(_ url: URL) async {
        do {
            result = try await Self.openFirstSegment(of: url)
        } catch is CancellationError {
            // You left the lesson.
        } catch {
            errorMessage = "Couldn't open the segment: \(error.localizedDescription)"
        }
    }

    private static func openFirstSegment(of url: URL) async throws -> Result {
        let main = try await HLSPlaylist.load(url)
        let playlist = if let level = main.variants.first { try await HLSPlaylist.load(level) } else { main }
        guard let keyLine = playlist.keyLine, let keyAddress = playlist.key?.uri,
              let keyURL = URL(string: keyAddress, relativeTo: playlist.url),
              let segmentURL = playlist.segments.first else { throw URLError(.cannotParseResponse) }

        let (key, _) = try await URLSession.shared.data(from: keyURL)
        let (segment, _) = try await URLSession.shared.data(from: segmentURL)
        let opened = try SimpleEncryption.decrypt(
            segment,
            key: key,
            initializationVector: SimpleEncryption.initializationVector(forSegment: playlist.firstSequenceNumber)
        )
        return Result(keyLine: keyLine, key: key.hex(), locked: segment.hex(), opened: opened.hex())
    }
}
