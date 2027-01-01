import Foundation

/// Remembers where downloaded videos are, across launches.
struct DownloadStore {
    /// iOS reports the file's location when a download starts, but the app may be
    /// closed before it finishes. So both kinds are saved.
    enum Shelf: String {
        case unfinished = "unfinishedVideos"
        case finished = "downloadedVideos"
    }

    private let defaults: UserDefaults
    private let home: URL

    init(defaults: UserDefaults = .standard, home: URL = URL(filePath: NSHomeDirectory())) {
        self.defaults = defaults
        self.home = home
    }

    /// Stores the path relative to the home folder, because iOS can move the
    /// app's folder when the app is updated.
    func save(_ location: URL, for id: String, on shelf: Shelf) {
        var paths = paths(on: shelf)
        paths[id] = Self.relativePath(of: location, to: home)
        defaults.set(paths, forKey: shelf.rawValue)
    }

    /// The saved video, or `nil` if it was never saved or iOS has removed it.
    func location(for id: String, on shelf: Shelf) -> URL? {
        guard let path = paths(on: shelf)[id] else { return nil }
        let url = home.appending(path: path)
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) ? url : nil
    }

    func remove(_ id: String, from shelf: Shelf) {
        var paths = paths(on: shelf)
        paths[id] = nil
        defaults.set(paths, forKey: shelf.rawValue)
    }

    private func paths(on shelf: Shelf) -> [String: String] {
        defaults.dictionary(forKey: shelf.rawValue) as? [String: String] ?? [:]
    }

    static func relativePath(of location: URL, to home: URL) -> String {
        var homePath = plainPath(home)
        if !homePath.hasSuffix("/") { homePath += "/" }
        let path = plainPath(location)
        return path.hasPrefix(homePath) ? String(path.dropFirst(homePath.count)) : path
    }

    /// iOS can write one folder in several ways. Downloads arrive with
    /// "/.nofollow" in front, and /var is also /private/var.
    private static func plainPath(_ url: URL) -> String {
        var path = url.path(percentEncoded: false)
        for prefix in ["/.nofollow", "/private"] where path.hasPrefix(prefix + "/") {
            path.removeFirst(prefix.count)
        }
        return path
    }
}
