import Foundation
import Testing
@testable import CleanerCore

/// Records calls instead of touching the real Trash.
final class FakeTrasher: Trasher, @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []

    var trashed: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return urls
    }

    func trash(_ url: URL) throws -> URL? {
        lock.lock()
        defer { lock.unlock() }
        urls.append(url)
        return nil
    }
}

@Suite struct CleanerTests {
    private func item(_ url: URL, _ category: ScanCategory = .systemJunk) -> CleanableItem {
        CleanableItem(url: url, category: category, size: 1_000, lastUsed: nil, isDirectory: false, label: "test", isSelected: true)
    }

    @Test func dryRunValidatesButTrashesNothing() throws {
        let fixture = try Fixture()
        let valid = try fixture.file("root/a.bin", bytes: 10)
        let outside = try fixture.file("other/b.bin", bytes: 10)
        let trasher = FakeTrasher()
        let cleaner = Cleaner(guards: [.systemJunk: PathGuard(allowedRoots: [fixture.url("root")])], trasher: trasher)

        let report = cleaner.clean([item(valid), item(outside), item(URL(fileURLWithPath: "/usr/bin/true"))], dryRun: true)

        #expect(trasher.trashed.isEmpty)
        #expect(report.trashed.map(\.url) == [valid])
        #expect(report.failures.count == 2)
        #expect(FileManager.default.fileExists(atPath: valid.path))
    }

    @Test func realRunTrashesOnlyItemsThatPassTheGuard() throws {
        let fixture = try Fixture()
        let valid = try fixture.file("root/a.bin", bytes: 10)
        let outside = try fixture.file("other/b.bin", bytes: 10)
        let trasher = FakeTrasher()
        let cleaner = Cleaner(guards: [.systemJunk: PathGuard(allowedRoots: [fixture.url("root")])], trasher: trasher)

        let report = cleaner.clean([item(valid), item(outside)])

        #expect(trasher.trashed == [valid])
        #expect(report.freedBytes == 1_000)
        #expect(report.failures.map(\.item.url) == [outside])
    }

    @Test func itemWithoutGuardIsRefused() throws {
        let fixture = try Fixture()
        let file = try fixture.file("root/a.bin", bytes: 10)
        let trasher = FakeTrasher()
        let cleaner = Cleaner(guards: [:], trasher: trasher)

        let report = cleaner.clean([item(file, .duplicates)])

        #expect(trasher.trashed.isEmpty)
        #expect(report.failures.count == 1)
    }

    @Test func writesLogOfTrashedAndRefusedItems() throws {
        let fixture = try Fixture()
        let valid = try fixture.file("root/a.bin", bytes: 10)
        let outside = try fixture.file("other/b.bin", bytes: 10)
        let logURL = fixture.url("logs/cleaner.log")
        let cleaner = Cleaner(
            guards: [.systemJunk: PathGuard(allowedRoots: [fixture.url("root")])],
            trasher: FakeTrasher(),
            logURL: logURL
        )

        _ = cleaner.clean([item(valid), item(outside)])

        let log = try String(contentsOf: logURL, encoding: .utf8)
        #expect(log.contains("TRASHED"))
        #expect(log.contains("REFUSED"))
    }
}
