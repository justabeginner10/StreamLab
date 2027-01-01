import Foundation

/// Keeps keys for offline playback. iOS locks each key to this device, so a
/// copied file is useless on another one.
struct KeyStore: Sendable {
    var folder = URL.applicationSupportDirectory.appending(path: "FairPlayKeys")

    func save(_ key: Data, for id: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try key.write(to: file(for: id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        // A backup restored on another phone couldn't use the key anyway.
        var file = file(for: id)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try file.setResourceValues(values)
    }

    func key(for id: String) -> Data? {
        try? Data(contentsOf: file(for: id))
    }

    func remove(_ id: String) {
        try? FileManager.default.removeItem(at: file(for: id))
    }

    private func file(for id: String) -> URL {
        let name = id.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "_" }
        return folder.appending(path: String(name) + ".key")
    }
}
