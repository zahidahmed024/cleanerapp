import Foundation
import Testing
@testable import CleanerCore

@Suite struct SpaceAnalyzerTests {
    @Test func measuresEveryFolderBiggestFirst() async throws {
        let fixture = try Fixture()
        try fixture.file("root/small/a.bin", bytes: 5_000)
        try fixture.file("root/big/b.bin", bytes: 40_000)
        try fixture.file("root/big/inner/c.bin", bytes: 20_000)
        try fixture.file("root/loose.bin", bytes: 8_000)
        try fixture.symlink("root/link", to: fixture.url("root/big")) // must not be counted twice

        let tree = try await SpaceAnalyzer.analyze(fixture.url("root"))

        #expect(tree.fileCount == 4)
        #expect(tree.size >= 73_000)
        #expect(tree.children.map(\.name) == ["big", "small"])
        let big = try #require(tree.descendant(at: real(fixture.url("root/big"))))
        #expect(big.fileCount == 2)
        #expect(big.size >= 60_000)
        #expect(tree.descendant(at: real(fixture.url("root/big/inner")))?.fileCount == 1)
    }

    @Test func listsFilesOfOneFolder() throws {
        let fixture = try Fixture()
        try fixture.file("root/a.bin", bytes: 1_000)
        try fixture.file("root/b.bin", bytes: 30_000)
        try fixture.file("root/sub/c.bin", bytes: 1_000)

        let files = SpaceAnalyzer.files(in: fixture.url("root"))

        #expect(files.map(\.name) == ["b.bin", "a.bin"])
        #expect(files.allSatisfy { !$0.isDirectory })
    }

    @Test func unreadableFolderIsMarked() async throws {
        let fixture = try Fixture()
        let locked = try fixture.dir("root/locked")
        try fixture.file("root/locked/secret.bin", bytes: 1_000)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }

        let tree = try await SpaceAnalyzer.analyze(fixture.url("root"))

        let node = try #require(tree.descendant(at: real(locked)))
        #expect(!node.isReadable)
        #expect(node.size == 0)
    }

    @Test func removingAnItemUpdatesEveryParent() async throws {
        let fixture = try Fixture()
        try fixture.file("root/a/b/big.bin", bytes: 50_000)
        try fixture.file("root/a/keep.bin", bytes: 5_000)
        let tree = try await SpaceAnalyzer.analyze(fixture.url("root"))
        let b = try #require(tree.descendant(at: real(fixture.url("root/a/b"))))

        let updated = tree.removing(b.url, size: b.size, fileCount: b.fileCount)

        #expect(updated.size == tree.size - b.size)
        #expect(updated.fileCount == 1)
        #expect(updated.descendant(at: real(fixture.url("root/a/b"))) == nil)
        #expect(updated.descendant(at: real(fixture.url("root/a")))?.size == tree.size - b.size)
    }

    @Test func manualTrashUsesTheGuard() throws {
        let fixture = try Fixture()
        let inside = try fixture.file("root/a.bin", bytes: 1_000)
        let outside = try fixture.file("elsewhere/b.bin", bytes: 1_000)
        let trasher = FakeTrasher()
        let cleaner = Cleaner(trasher: trasher)
        let entries = [inside, outside].map { SpaceEntry(url: $0, size: 1_000, isDirectory: false, fileCount: 1) }

        let report = cleaner.trash(entries, using: PathGuard(allowedRoots: [fixture.url("root")]))

        #expect(trasher.trashed == [inside])
        #expect(report.trashed.map(\.url) == [inside])
        #expect(report.failures.map(\.entry.url) == [outside])
    }
}

/// The resolved path, as the analyzer stores it (/var/... becomes /private/var/...).
private func real(_ url: URL) -> URL {
    URL(fileURLWithPath: PathGuard.canonicalPath(url))
}
