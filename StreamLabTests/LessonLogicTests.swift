import Foundation
import Testing
@testable import StreamLab

struct QualitySnapshotTests {
    private func sample(_ level: Double, stalls: Int, dropped: Int, bytes: Int64) -> AccessLogSample {
        AccessLogSample(levelBitRate: level, measuredBitRate: 9_000_000, stalls: stalls, droppedFrames: dropped, bytes: bytes)
    }

    @Test func addsUpEveryLogEntry() {
        let snapshot = QualitySnapshot(samples: [
            sample(1_000_000, stalls: 1, dropped: 2, bytes: 100),
            sample(1_000_000, stalls: 0, dropped: 3, bytes: 50),
            sample(5_000_000, stalls: 1, dropped: 0, bytes: 200),
        ])
        #expect(snapshot.stalls == 2)
        #expect(snapshot.droppedFrames == 5)
        #expect(snapshot.bytes == 350)
        #expect(snapshot.levelBitRate == 5_000_000)
        #expect(snapshot.levelHistory == [1_000_000, 5_000_000])
    }

    @Test func treatsNegativeNumbersAsUnknown() {
        let snapshot = QualitySnapshot(samples: [sample(-1, stalls: -1, dropped: -1, bytes: -1)])
        #expect(snapshot == QualitySnapshot(samples: [sample(-1, stalls: 0, dropped: 0, bytes: 0)]))
        #expect(snapshot.levelBitRate == nil)
        #expect(snapshot.stalls == 0)
    }
}

struct DownloadStoreTests {
    /// Each test gets its own settings and folder. iOS clears the folder later.
    private func makeHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: home.appending(path: "Library"), withIntermediateDirectories: true)
        return home
    }

    @Test func findsTheVideoAfterTheAppFolderMoves() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let (oldHome, newHome) = (try makeHome(), try makeHome())
        for home in [oldHome, newHome] {
            try Data("video".utf8).write(to: home.appending(path: "Library/a b.movpkg"))
        }
        DownloadStore(defaults: defaults, home: oldHome).save(oldHome.appending(path: "Library/a b.movpkg"), for: "x", on: .finished)

        let found = DownloadStore(defaults: defaults, home: newHome).location(for: "x", on: .finished)
        #expect(found?.path(percentEncoded: false) == newHome.appending(path: "Library/a b.movpkg").path(percentEncoded: false))
    }

    @Test func reportsNothingWhenTheFileIsGone() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let home = try makeHome()
        let store = DownloadStore(defaults: defaults, home: home)
        store.save(home.appending(path: "Library/gone.movpkg"), for: "x", on: .finished)
        #expect(store.location(for: "x", on: .finished) == nil)
    }

    @Test(arguments: ["/var/app", "/private/var/app", "/.nofollow/var/app", "/.nofollow/private/var/app"])
    func recognisesEveryWayOfWritingTheHomeFolder(prefix: String) {
        let path = DownloadStore.relativePath(
            of: URL(filePath: "\(prefix)/Library/Big%20Buck.movpkg"),
            to: URL(filePath: "/var/app")
        )
        #expect(path == "Library/Big%20Buck.movpkg")
    }
}
