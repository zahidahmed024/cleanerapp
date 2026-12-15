import Foundation
import Testing
@testable import CleanerCore

@Suite struct DirectorySizerTests {
    @Test func sumsAllocatedBytesOfAllFiles() throws {
        let fixture = try Fixture()
        try fixture.file("tree/a.bin", bytes: 10_000)
        try fixture.file("tree/sub/b.bin", bytes: 20_000)

        let size = try DirectorySizer.size(of: fixture.url("tree"))

        #expect(size >= 30_000)
        #expect(size <= 40_960) // block rounding only
    }

    @Test func ignoresSymlinksAndSymlinkLoops() throws {
        let fixture = try Fixture()
        try fixture.file("tree/a.bin", bytes: 10_000)
        try fixture.file("outside/big.bin", bytes: 100_000)
        let before = try DirectorySizer.size(of: fixture.url("tree"))

        try fixture.symlink("tree/loop", to: fixture.url("tree"))
        try fixture.symlink("tree/out", to: fixture.url("outside"))
        let after = try DirectorySizer.size(of: fixture.url("tree"))

        #expect(after == before)
    }

    @Test func symlinkRootMeasuresAsZero() throws {
        let fixture = try Fixture()
        try fixture.file("target/a.bin", bytes: 10_000)
        let link = try fixture.symlink("link", to: fixture.url("target"))

        #expect(try DirectorySizer.size(of: link) == 0)
    }

    @Test func singleFileReturnsItsOwnSize() throws {
        let fixture = try Fixture()
        let file = try fixture.file("a.bin", bytes: 5_000)

        #expect(try DirectorySizer.size(of: file) >= 5_000)
    }
}
