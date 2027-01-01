import Foundation

/// What we measured at one moment. `nil` means AVPlayer didn't report it.
struct PlaybackSample: Identifiable, Equatable, Sendable {
    let id: Int
    /// Seconds since the recording began.
    let time: Double
    /// Seconds of video ready to play.
    var buffer: Double?
    /// How fast the network delivered, in bits per second.
    var speed: Double?
    /// What the current quality level needs, in bits per second.
    var need: Double?
    /// Height of the picture in pixels.
    var height: Int?
    /// Live only: seconds behind real time.
    var delay: Double?
    var isWaiting = false
}

/// One finished segment download.
struct SegmentDownload: Identifiable, Equatable, Sendable {
    let id: Int
    let isAudio: Bool
    /// How many seconds of video or sound it holds.
    let length: Double
    let downloadTime: Double?
    /// From sending the request to the first byte of the answer.
    let waitForFirstByte: Double?
    let bytes: Int?

    /// 0.1 means it took a tenth of its own length, so ten times faster than needed.
    var shareOfLength: Double? {
        guard let downloadTime, length > 0 else { return nil }
        return downloadTime / length
    }

    /// The system sometimes reports impossible values, such as -1 bytes or an end
    /// before the start. Those count as "not reported".
    static func plausible(_ seconds: Double?) -> Double? {
        guard let seconds, seconds.isFinite, seconds >= 0, seconds < 600 else { return nil }
        return seconds
    }

    static func plausible(_ bytes: Int64?) -> Int? {
        guard let bytes, bytes > 0 else { return nil }
        return Int(bytes)
    }
}

enum LogKind: String, CaseIterable, Identifiable, Sendable {
    case onScreen, playback, quality, key, problem, warning, segment, playlist

    var id: Self { self }

    var title: String {
        switch self {
        case .onScreen: "On screen"
        case .playback: "Playback"
        case .quality: "Quality"
        case .key: "DRM keys"
        case .problem: "Problems"
        case .warning: "Stream warnings"
        case .segment: "Segment downloads"
        case .playlist: "Playlist downloads"
        }
    }

    /// Downloads happen so often that they hide everything else.
    var isMainEvent: Bool { self != .segment && self != .playlist }
}

struct LogEntry: Identifiable, Equatable, Sendable {
    let id: String
    let date: Date
    let kind: LogKind
    let title: String
    var detail = ""
}

extension KeyStep {
    var logEntry: LogEntry {
        LogEntry(id: "key-\(id)", date: date, kind: kind == .failed ? .problem : .key, title: title, detail: detail)
    }
}

extension LiveEvent {
    var logEntry: LogEntry {
        LogEntry(id: "live-\(id)", date: time, kind: .playback, title: text)
    }
}
