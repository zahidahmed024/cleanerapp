import Foundation

/// Finds build products and package-manager caches that tools recreate on demand.
public struct DeveloperJunkScanner: CleanupScanner {
    public struct Target: Sendable, Hashable {
        /// Path relative to the home folder.
        public let relativePath: String
        public let label: String
        /// True: list each child folder as its own item (one per project or OS version).
        /// False: the target folder is one item.
        public let listsChildren: Bool
    }

    public static let targets: [Target] = [
        Target(relativePath: "Library/Developer/Xcode/DerivedData", label: "Xcode DerivedData", listsChildren: true),
        Target(relativePath: "Library/Developer/Xcode/iOS DeviceSupport", label: "iOS Device Support", listsChildren: true),
        Target(relativePath: "Library/Developer/Xcode/watchOS DeviceSupport", label: "watchOS Device Support", listsChildren: true),
        Target(relativePath: "Library/Developer/CoreSimulator/Caches", label: "Simulator caches", listsChildren: false),
        Target(relativePath: "Library/Caches/Homebrew", label: "Homebrew cache", listsChildren: false),
        Target(relativePath: "Library/Caches/CocoaPods", label: "CocoaPods cache", listsChildren: false),
        Target(relativePath: "Library/Caches/org.swift.swiftpm", label: "SwiftPM cache", listsChildren: false),
        Target(relativePath: "Library/Caches/Yarn", label: "Yarn cache", listsChildren: false),
        Target(relativePath: "Library/Caches/pip", label: "pip cache", listsChildren: false),
        Target(relativePath: ".npm/_cacache", label: "npm cache", listsChildren: false),
        Target(relativePath: ".gradle/caches", label: "Gradle cache", listsChildren: false),
    ]

    /// Cache folders in ~/Library/Caches that this scanner owns, so System Junk does not list them twice.
    public static let libraryCacheFolderNames: Set<String> = Set(
        targets
            .filter { $0.relativePath.hasPrefix("Library/Caches/") }
            .map { URL(fileURLWithPath: $0.relativePath).lastPathComponent }
    )

    public let category = ScanCategory.developerJunk
    public let home: URL
    /// Folders searched for node_modules.
    public let projectRoots: [URL]
    public let maxProjectDepth: Int

    public init(home: URL, projectRoots: [URL], maxProjectDepth: Int = 6) {
        self.home = home
        self.projectRoots = projectRoots
        self.maxProjectDepth = maxProjectDepth
    }

    public var pathGuard: PathGuard {
        let targetRoots = Self.targets.map { target -> URL in
            let url = home.appendingPathComponent(target.relativePath, isDirectory: true)
            // A whole-folder target is trashed as one item, so its parent is the allowed root.
            return target.listsChildren ? url : url.deletingLastPathComponent()
        }
        return PathGuard(allowedRoots: targetRoots + projectRoots, home: home)
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> ScanResult {
        var reporter = ProgressReporter(category: category, handler: progress)
        var items: [CleanableItem] = []
        var skipped: [SkippedPath] = []
        let fileManager = FileManager.default

        for target in Self.targets {
            let url = home.appendingPathComponent(target.relativePath, isDirectory: true)
            guard fileManager.fileExists(atPath: url.path) else { continue }
            var candidates = [url]
            if target.listsChildren {
                do {
                    candidates = try fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
                        .filter { $0.lastPathComponent != ".DS_Store" }
                } catch {
                    skipped.append(SkippedPath(url: url, reason: error.localizedDescription))
                    continue
                }
            }
            for candidate in candidates {
                try Task.checkCancellation()
                if let item = try makeItem(candidate, label: target.label, selected: true, reporter: &reporter, skipped: &skipped) {
                    items.append(item)
                }
            }
        }

        var seen = Set<String>()
        for root in projectRoots {
            for folder in try findNodeModules(in: root, reporter: &reporter)
            where seen.insert(PathGuard.canonicalPath(folder)).inserted {
                let project = folder.deletingLastPathComponent().lastPathComponent
                // Unselected by default: active projects need a reinstall afterwards.
                if let item = try makeItem(
                    folder, label: "node_modules · \(project)", selected: false,
                    reporter: &reporter, skipped: &skipped
                ) {
                    items.append(item)
                }
            }
        }

        reporter.send()
        return ScanResult(category: category, items: items.sorted { $0.size > $1.size }, skipped: skipped)
    }

    /// Top-level node_modules folders under `root`. Does not descend into a node_modules folder it found.
    func findNodeModules(in root: URL, reporter: inout ProgressReporter) throws -> [URL] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return [] }

        let library = PathGuard.canonicalPath(home.appendingPathComponent("Library"))
        var found: [URL] = []
        while let url = enumerator.nextObject() as? URL {
            try reporter.fileVisited(url)
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isDirectory == true, values.isSymbolicLink != true else { continue }
            if url.lastPathComponent == "node_modules" {
                found.append(url)
                enumerator.skipDescendants()
            } else if enumerator.level >= maxProjectDepth
                || (url.lastPathComponent == "Library" && PathGuard.canonicalPath(url) == library) {
                enumerator.skipDescendants()
            }
        }
        return found
    }
}
