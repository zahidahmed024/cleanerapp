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

    @Test func findsProjectBuildFoldersOnlyNextToTheirProjectFile() async throws {
        let fixture = try Fixture()
        // Real projects: the marker file sits next to the build folder.
        try fixture.file("home/code/shop/package.json", bytes: 100)
        try fixture.file("home/code/shop/.next/cache/webpack.pack", bytes: 5_000)
        try fixture.file("home/code/cli/Cargo.toml", bytes: 100)
        try fixture.file("home/code/cli/target/debug/cli", bytes: 5_000)
        try fixture.file("home/code/kit/Package.swift", bytes: 100)
        try fixture.file("home/code/kit/.build/debug/kit", bytes: 5_000)
        try fixture.file("home/code/mobile/pubspec.yaml", bytes: 100)
        try fixture.file("home/code/mobile/build/app.apk", bytes: 5_000)
        // Same names without a project file: your own folders, never listed.
        try fixture.file("home/code/notes/.next/idea.txt", bytes: 5_000)
        try fixture.file("home/code/archery/target/score.txt", bytes: 5_000)
        try fixture.file("home/code/house/build/plan.pdf", bytes: 5_000)
        // Hidden folders other than build folders are not searched.
        try fixture.file("home/code/shop/.git/sub/package.json", bytes: 100)
        try fixture.file("home/code/shop/.git/sub/.next/x", bytes: 5_000)
        let home = fixture.url("home")
        let scanner = DeveloperJunkScanner(home: home, projectRoots: [home.appendingPathComponent("code")])

        let result = try await scanner.scan { _ in }

        let found = Set(result.items.map { "\($0.url.deletingLastPathComponent().lastPathComponent)/\($0.name)" })
        #expect(found == ["shop/.next", "cli/target", "kit/.build", "mobile/build"])
        #expect(result.items.allSatisfy { !$0.isSelected })
        #expect(result.items.first { $0.name == ".next" }?.label == "Next.js build · shop")
        expectAllPassGuard(scanner, result)
    }
}

@Suite struct AppLeftoversScannerTests {
    @Test func listsDataOfDeletedAppsGroupedByVendor() async throws {
        let fixture = try Fixture()
        let library = "home/Library"
        // Deleted app "com.gone.player": its data in several places.
        try fixture.file("\(library)/Application Support/com.gone.player/db.sqlite", bytes: 6_000)
        try fixture.file("\(library)/Containers/com.gone.player/Data/state", bytes: 4_000)
        try fixture.file("\(library)/Group Containers/ABCDE12345.com.gone.shared/x", bytes: 2_000)
        try fixture.file("\(library)/Preferences/com.gone.player.plist", bytes: 300)
        try fixture.file("\(library)/Saved Application State/com.gone.player.savedState/w", bytes: 300)
        // Installed app and its helper (same vendor): kept.
        try fixture.file("\(library)/Application Support/com.here.editor/x", bytes: 1_000)
        try fixture.file("\(library)/Caches/com.here.editor.helper/x", bytes: 1_000)
        // Not a bundle ID, and Apple's own: never listed.
        try fixture.file("\(library)/Application Support/MobileSync/Backup/x", bytes: 1_000)
        try fixture.file("\(library)/Application Support/com.apple.sharedfilelist/x", bytes: 1_000)
        try fixture.file("\(library)/Group Containers/243LU875E5.groups.com.apple.podcasts/x", bytes: 1_000)
        try fixture.file("\(library)/Group Containers/group.is.workflow.shortcuts/x", bytes: 1_000) // Apple Shortcuts
        // A tool cache that Developer Junk owns: not an app leftover.
        try fixture.file("\(library)/Caches/org.swift.swiftpm/x", bytes: 1_000)
        // Launch agents: one whose program is gone, one that still works.
        try writeAgent(fixture, "\(library)/LaunchAgents/com.dead.updater.plist", label: "com.dead.updater", program: "/nonexistent/updater")
        try writeAgent(fixture, "\(library)/LaunchAgents/com.alive.agent.plist", label: "com.alive.agent", program: "/bin/ls")

        let scanner = AppLeftoversScanner(
            home: fixture.url("home"),
            installedApps: InstalledApps(bundleIDs: ["com.here.editor"])
        )
        let result = try await scanner.scan { _ in }

        let groups = ItemGroup.groups(from: result.items)
        #expect(groups.map(\.id) == ["com.gone", "com.dead"]) // biggest group first
        #expect(Set(groups[0].items.map(\.name)) == [
            "com.gone.player", "ABCDE12345.com.gone.shared", "com.gone.player.plist", "com.gone.player.savedState",
        ])
        #expect(groups[0].items.count == 5) // Application Support and Containers both hold "com.gone.player"
        #expect(groups[1].items.map(\.label) == ["Launch Agent"])
        #expect(result.items.allSatisfy { !$0.isSelected })
        expectAllPassGuard(scanner, result)
    }

    @Test func recognizesBundleIDsInEntryNames() {
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "com.spotify.client") == "com.spotify.client")
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "com.spotify.client.plist") == "com.spotify.client")
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "group.com.docker.app") == "com.docker.app")
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "UBF8T346G9.com.microsoft.teams") == "com.microsoft.teams")
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "L82V4Y2P3C.group.com.wireguard.macos") == "com.wireguard.macos")
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "243LU875E5.groups.com.apple.podcasts") == "com.apple.podcasts")
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "UBF8T346G9.Office") == nil)
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "MobileSync") == nil)
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "Google") == nil)
        #expect(AppLeftoversScanner.bundleID(fromEntryName: "com.vendor") == nil)
    }

    @Test func installedVendorOwnsItsHelpers() {
        let installed = InstalledApps(bundleIDs: ["com.docker.docker", "org.mozilla.firefox"])
        #expect(installed.owns("com.docker.docker"))
        #expect(installed.owns("com.docker.helper"))
        #expect(installed.owns("ORG.MOZILLA.FIREFOX"))
        #expect(!installed.owns("com.spotify.client"))
    }

    private func writeAgent(_ fixture: Fixture, _ path: String, label: String, program: String) throws {
        let plist: [String: Any] = ["Label": label, "ProgramArguments": [program, "--run"]]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try FileManager.default.createDirectory(at: fixture.url(path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fixture.url(path))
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

        let groups = ItemGroup.groups(from: result.items)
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
