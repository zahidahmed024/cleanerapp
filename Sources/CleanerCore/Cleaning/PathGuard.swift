import Foundation

/// Last line of defence before anything is moved to the Trash.
///
/// A path passes only if it exists, sits strictly inside one of the allowed roots
/// after symlinks in its parent folders are resolved, and is not inside a protected
/// or excluded location. Comparisons ignore case, because APFS volumes are usually
/// case-insensitive.
public struct PathGuard: Sendable, Equatable {
    public enum Violation: Error, Equatable, Sendable, CustomStringConvertible {
        case notFound
        case rootItself
        case outsideAllowedRoots
        case protectedLocation(String)

        public var description: String {
            switch self {
            case .notFound: "The item no longer exists."
            case .rootItself: "A scan folder itself cannot be removed."
            case .outsideAllowedRoots: "The item is outside the folders this category may clean."
            case .protectedLocation(let path): "The item is inside a protected location (\(path))."
            }
        }
    }

    /// Canonical, lowercased paths.
    public let allowedRoots: [String]
    let excludedPaths: [String]
    let protectedPrefixes: [String]
    let protectedExact: Set<String>

    static let systemProtected = [
        "/System", "/usr", "/bin", "/sbin", "/Library", "/Applications",
        "/private/etc", "/private/var/db",
    ]

    static let homeProtected = [
        "Library/Keychains", "Library/Mobile Documents", "Library/Application Support",
        "Library/Containers", "Library/Group Containers", "Library/Preferences",
        "Library/Mail", "Library/Messages", "Library/CloudStorage",
        ".ssh", ".gnupg",
    ]

    /// Top-level folders that must never be trashed as a whole.
    static let homeExact = [
        "", "Library", "Desktop", "Documents", "Downloads", "Pictures",
        "Movies", "Music", "Applications", "Developer", "Public",
    ]

    /// - Parameter unlocking: entries of the protected home list (for example "Library/Containers")
    ///   that this guard may clean inside. Only for categories that must reach them, such as App Leftovers.
    public init(
        allowedRoots: [URL],
        excluding excluded: [URL] = [],
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        unlocking: [String] = []
    ) {
        self.allowedRoots = allowedRoots.map { Self.canonicalPath($0).lowercased() }
        self.excludedPaths = excluded.map { Self.canonicalPath($0).lowercased() }
        let homePrefixes = Self.homeProtected
            .filter { !unlocking.contains($0) }
            .map { home.appendingPathComponent($0) }
        self.protectedPrefixes = (Self.systemProtected.map { URL(fileURLWithPath: $0) } + homePrefixes)
            .map { Self.canonicalPath($0).lowercased() }
        let exact = Self.homeExact.map { $0.isEmpty ? home : home.appendingPathComponent($0) }
        self.protectedExact = Set(exact.map { Self.canonicalPath($0).lowercased() } + ["/"])
    }

    /// Throws a `Violation` when the item must not be trashed. Returns the canonical path.
    @discardableResult
    public func validate(_ url: URL) throws -> String {
        let standardized = url.standardizedFileURL
        guard standardized.path != "/" else { throw Violation.protectedLocation("/") }

        // attributesOfItem does not follow a final symlink, so a dangling link still "exists".
        guard (try? FileManager.default.attributesOfItem(atPath: standardized.path)) != nil else {
            throw Violation.notFound
        }

        // Resolve symlinks in the parent folders only. Trashing a symlink removes the link, not its target.
        let parent = Self.canonicalPath(standardized.deletingLastPathComponent())
        let path = (parent == "/" ? "" : parent) + "/" + standardized.lastPathComponent
        let key = path.lowercased()

        if protectedExact.contains(key) { throw Violation.protectedLocation(path) }
        if let hit = protectedPrefixes.first(where: { Self.isPath(key, inside: $0) }) {
            throw Violation.protectedLocation(hit)
        }
        if key.split(separator: "/").contains(where: { $0.hasSuffix(".photoslibrary") }) {
            throw Violation.protectedLocation("Photos library")
        }
        if let hit = excludedPaths.first(where: { Self.isPath(key, inside: $0) }) {
            throw Violation.protectedLocation(hit)
        }
        if allowedRoots.contains(key) { throw Violation.rootItself }
        guard allowedRoots.contains(where: { Self.isPath(key, inside: $0) && key != $0 }) else {
            throw Violation.outsideAllowedRoots
        }
        return path
    }

    /// Absolute path with every symlink resolved. Falls back to the standardized path when the item does not exist.
    public static func canonicalPath(_ url: URL) -> String {
        let standardized = url.standardizedFileURL.path
        guard let resolved = realpath(standardized, nil) else { return standardized }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    static func isPath(_ path: String, inside parent: String) -> Bool {
        parent == "/" || path == parent || path.hasPrefix(parent + "/")
    }
}
