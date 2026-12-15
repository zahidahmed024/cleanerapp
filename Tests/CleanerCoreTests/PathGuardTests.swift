import Foundation
import Testing
@testable import CleanerCore

@Suite struct PathGuardTests {
    @Test func allowsItemInsideRoot() throws {
        let fixture = try Fixture()
        let item = try fixture.file("root/cache/a.bin", bytes: 10)
        let pathGuard = PathGuard(allowedRoots: [fixture.url("root")])

        #expect(throws: Never.self) { try pathGuard.validate(item) }
        #expect(throws: Never.self) { try pathGuard.validate(fixture.url("root/cache")) }
    }

    @Test func rejectsRootItself() throws {
        let fixture = try Fixture()
        let root = try fixture.dir("root")
        let pathGuard = PathGuard(allowedRoots: [root])

        #expect(throws: PathGuard.Violation.rootItself) { try pathGuard.validate(root) }
    }

    @Test func rejectsPathOutsideRoots() throws {
        let fixture = try Fixture()
        try fixture.dir("root")
        let outside = try fixture.file("other/a.bin", bytes: 10)
        let pathGuard = PathGuard(allowedRoots: [fixture.url("root")])

        #expect(throws: PathGuard.Violation.outsideAllowedRoots) { try pathGuard.validate(outside) }
    }

    @Test func rejectsSymlinkEscape() throws {
        let fixture = try Fixture()
        try fixture.dir("root")
        try fixture.file("outside/secret.txt", bytes: 10)
        try fixture.symlink("root/escape", to: fixture.url("outside"))
        let pathGuard = PathGuard(allowedRoots: [fixture.url("root")])

        // The file is reached through a link inside the root, but really lives outside it.
        #expect(throws: PathGuard.Violation.outsideAllowedRoots) {
            try pathGuard.validate(fixture.url("root/escape/secret.txt"))
        }
    }

    @Test func allowsTheSymlinkItself() throws {
        let fixture = try Fixture()
        try fixture.dir("root")
        try fixture.dir("outside")
        let link = try fixture.symlink("root/escape", to: fixture.url("outside"))
        let pathGuard = PathGuard(allowedRoots: [fixture.url("root")])

        // Trashing a link removes only the link, never its target.
        #expect(throws: Never.self) { try pathGuard.validate(link) }
    }

    @Test func rejectsDotDotTraversal() throws {
        let fixture = try Fixture()
        try fixture.dir("root/sub")
        try fixture.file("outside/a.bin", bytes: 10)
        let pathGuard = PathGuard(allowedRoots: [fixture.url("root")])
        let sneaky = URL(fileURLWithPath: fixture.url("root").path + "/sub/../../outside/a.bin")

        #expect(throws: PathGuard.Violation.outsideAllowedRoots) { try pathGuard.validate(sneaky) }
    }

    @Test func rejectsSystemLocationsEvenWhenRootAllowsThem() {
        let pathGuard = PathGuard(allowedRoots: [URL(fileURLWithPath: "/")])

        #expect(throws: PathGuard.Violation.self) { try pathGuard.validate(URL(fileURLWithPath: "/System/Library")) }
        #expect(throws: PathGuard.Violation.self) { try pathGuard.validate(URL(fileURLWithPath: "/usr/bin/true")) }
        #expect(throws: PathGuard.Violation.self) { try pathGuard.validate(URL(fileURLWithPath: "/")) }
    }

    @Test func rejectsHomeAndItsTopLevelFolders() throws {
        let fixture = try Fixture()
        let home = try fixture.dir("home")
        try fixture.dir("home/Documents")
        let pathGuard = PathGuard(allowedRoots: [fixture.root], home: home)

        #expect(throws: PathGuard.Violation.self) { try pathGuard.validate(home) }
        #expect(throws: PathGuard.Violation.self) { try pathGuard.validate(home.appendingPathComponent("Documents")) }
    }

    @Test func rejectsExcludedPaths() throws {
        let fixture = try Fixture()
        let kept = try fixture.file("root/keep/a.bin", bytes: 10)
        let pathGuard = PathGuard(allowedRoots: [fixture.url("root")], excluding: [fixture.url("root/keep")])

        #expect(throws: PathGuard.Violation.self) { try pathGuard.validate(kept) }
    }

    @Test func rejectsPhotosLibrary() throws {
        let fixture = try Fixture()
        let inside = try fixture.file("root/My.photoslibrary/database/a.db", bytes: 10)
        let pathGuard = PathGuard(allowedRoots: [fixture.url("root")])

        #expect(throws: PathGuard.Violation.self) { try pathGuard.validate(inside) }
        #expect(throws: PathGuard.Violation.self) { try pathGuard.validate(fixture.url("root/My.photoslibrary")) }
    }

    @Test func unlockingOpensOnlyTheNamedProtectedLocation() throws {
        let fixture = try Fixture()
        let home = try fixture.dir("home")
        let support = try fixture.file("home/Library/Application Support/com.gone.app/db", bytes: 10)
        let keychain = try fixture.file("home/Library/Keychains/login.keychain-db", bytes: 10)
        let locked = PathGuard(allowedRoots: [home], home: home)
        let unlocked = PathGuard(allowedRoots: [home], home: home, unlocking: ["Library/Application Support"])

        #expect(throws: PathGuard.Violation.self) { try locked.validate(support) }
        #expect(throws: Never.self) { try unlocked.validate(support) }
        #expect(throws: PathGuard.Violation.self) { try unlocked.validate(keychain) }
    }

    @Test func rejectsMissingItem() throws {
        let fixture = try Fixture()
        try fixture.dir("root")
        let pathGuard = PathGuard(allowedRoots: [fixture.url("root")])

        #expect(throws: PathGuard.Violation.notFound) { try pathGuard.validate(fixture.url("root/missing")) }
    }
}
