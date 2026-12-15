import Foundation
import Testing
@testable import CleanerCore

private func names(_ result: ScanResult) -> Set<String> {
    Set(result.items.map(\.name))
}

/// Every item a scanner returns must pass that scanner's own safety rules.
private func expectAllPassGuard(_ scanner: some CleanupScanner, _ result: ScanResult) {
    for item in result.items {
        #expect(throws: Never.self, "\(item.url.path)") { try scanner.pathGuard.validate(item.url) }
    }
}

@Suite struct SystemJunkScannerTests {
    @Test func listsAppCacheAndLogFoldersButNotOwnedOnes() async throws {
        let fixture = try Fixture()
        try fixture.file("home/Library/Caches/com.example.app/data.bin", bytes: 4_000)
        try fixture.file("home/Library/Caches/Homebrew/bottle.tar", bytes: 4_000) // Developer Junk owns it
        try fixture.file("home/Library/Logs/ExampleApp/log.txt", bytes: 4_000)
        try fixture.file("home/Library/Logs/CleanerApp/cleaner.log", bytes: 4_000) // our own log
        try fixture.dir("home/Library/Caches/empty")
        let scanner = SystemJunkScanner(home: fixture.url("home"), minimumSize: 1)

        let result = try await scanner.scan { _ in }

        #expect(names(result) == ["com.example.app", "ExampleApp"])
        #expect(result.items.allSatisfy { $0.isSelected })
        expectAllPassGuard(scanner, result)
    }
}

@Suite struct DeveloperJunkScannerTests {
    @Test func findsBuildDataCachesAndTopLevelNodeModules() async throws {
        let fixture = try Fixture()
        try fixture.file("home/Library/Developer/Xcode/DerivedData/ProjA-abc/Build/x.o", bytes: 5_000)
        try fixture.file("home/.npm/_cacache/index", bytes: 5_000)
        try fixture.file("home/projects/web/node_modules/pkg/index.js", bytes: 5_000)
        try fixture.file("home/projects/web/node_modules/pkg/node_modules/dep/index.js", bytes: 5_000)
        try fixture.file("home/projects/web/src/app.js", bytes: 100)
        let home = fixture.url("home")
        let scanner = DeveloperJunkScanner(home: home, projectRoots: [home.appendingPathComponent("projects")])

        let result = try await scanner.scan { _ in }

        #expect(names(result) == ["ProjA-abc", "_cacache", "node_modules"])
        #expect(result.items.count == 3) // nested node_modules is not listed separately
        let nodeModules = try #require(result.items.first { $0.name == "node_modules" })
        #expect(!nodeModules.isSelected)
        #expect(nodeModules.size >= 10_000) // includes the nested package
        expectAllPassGuard(scanner, result)
    }
}

@Suite struct LargeOldFilesScannerTests {
    @Test func findsLargeFilesAndSkipsLibraryAndHiddenFolders() async throws {
        let fixture = try Fixture()
        try fixture.file("home/Downloads/big.iso", bytes: 300_000)
        try fixture.file("home/Downloads/small.txt", bytes: 10_000)
        try fixture.file("home/Library/huge.bin", bytes: 300_000)
        try fixture.file("home/.hidden/big.bin", bytes: 300_000)
        let scanner = LargeOldFilesScanner(home: fixture.url("home"), minimumSize: 200_000)

        let result = try await scanner.scan { _ in }

        #expect(names(result) == ["big.iso"])
        #expect(result.items.allSatisfy { !$0.isSelected })
        expectAllPassGuard(scanner, result)
    }

    @Test func ageFilterKeepsOnlyFilesNotUsedRecently() async throws {
        let fixture = try Fixture()
        let old = try fixture.file("home/old.bin", bytes: 300_000)
        try fixture.file("home/new.bin", bytes: 300_000)
        try fixture.setDates(old, modified: Date().addingTimeInterval(-2 * 365 * 86_400))
        let scanner = LargeOldFilesScanner(home: fixture.url("home"), minimumSize: 200_000, minimumAge: 180 * 86_400)

        let result = try await scanner.scan { _ in }

        #expect(names(result) == ["old.bin"])
    }
}

@Suite struct DuplicateScannerTests {
    @Test func findsIdenticalFilesAndKeepsTheOldestCopy() async throws {
        let fixture = try Fixture()
        let original = try fixture.file("dups/a.bin", bytes: 100_000)
        let copy = try fixture.file("dups/b.bin", bytes: 100_000)
        // Same size and same first 64 KB, different last byte: only the full hash tells them apart.
        try fixture.file("dups/c.bin", bytes: 100_000, lastByte: 0x42)
        try fixture.file("dups/d.bin", bytes: 50_000)
        // A hard link shares the original's inode: not a real copy.
        try FileManager.default.linkItem(at: original, to: fixture.url("dups/sub/e.bin").creatingParent())
        try fixture.setDates(original, created: Date(timeIntervalSince1970: 1_600_000_000))
        try fixture.setDates(copy, created: Date())

        let scanner = DuplicateScanner(home: fixture.url("home"), roots: [fixture.url("dups")], minimumSize: 1_000)
        let result = try await scanner.scan { _ in }

        let groups = DuplicateGroup.groups(from: result.items)
        #expect(groups.count == 1)
        let group = try #require(groups.first)
        #expect(group.items.count == 2)
        #expect(!group.items.contains { $0.name == "c.bin" })
        // Oldest copy first and kept; the newer copy is selected.
        #expect(group.items[0].isSelected == false)
        #expect(group.items[1].name == "b.bin")
        #expect(group.items[1].isSelected)
        expectAllPassGuard(scanner, result)
    }

    @Test func ignoresCopiesInsideBuildOutputAndBundles() async throws {
        let fixture = try Fixture()
        try fixture.file("dups/project/build/out/blob.bin", bytes: 5_000)
        try fixture.file("dups/project/build/other/blob.bin", bytes: 5_000)
        try fixture.file("dups/project/node_modules/a/x.js", bytes: 5_000)
        try fixture.file("dups/App.framework/Resources/blob.bin", bytes: 5_000)

        let scanner = DuplicateScanner(home: fixture.url("home"), roots: [fixture.url("dups")], minimumSize: 1_000)
        let result = try await scanner.scan { _ in }

        #expect(result.items.isEmpty)
    }

    @Test func smallFilesAreComparedByTheirFullContent() async throws {
        let fixture = try Fixture()
        try fixture.file("dups/a.txt", bytes: 2_000)
        try fixture.file("dups/b.txt", bytes: 2_000)
        try fixture.file("dups/c.txt", bytes: 2_000, lastByte: 0x42)

        let scanner = DuplicateScanner(home: fixture.url("home"), roots: [fixture.url("dups")], minimumSize: 1_000)
        let result = try await scanner.scan { _ in }

        #expect(names(result) == ["a.txt", "b.txt"])
    }
}

@Suite struct ScanSettingsTests {
    @Test func defaultsUseOnlyFoldersThatExist() throws {
        let fixture = try Fixture()
        let home = try fixture.dir("home")
        try fixture.dir("home/Downloads")
        try fixture.dir("home/Desktop")

        let settings = ScanSettings.defaults(home: home)

        #expect(settings.duplicateFolders.map { URL(fileURLWithPath: $0).lastPathComponent } == ["Downloads", "Desktop"])
        #expect(settings.projectFolders.map { URL(fileURLWithPath: $0).lastPathComponent } == ["Desktop"])
    }

    @Test func buildsOneScannerPerCategory() {
        let settings = ScanSettings()
        for category in ScanCategory.allCases {
            #expect(settings.scanner(for: category).category == category)
        }
    }
}

private extension URL {
    /// Creates the parent folder and returns self, for one-line fixture setup.
    func creatingParent() throws -> URL {
        try FileManager.default.createDirectory(at: deletingLastPathComponent(), withIntermediateDirectories: true)
        return self
    }
}
