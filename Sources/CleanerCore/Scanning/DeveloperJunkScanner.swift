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

    /// A folder inside a project that its build tool recreates.
    public struct ProjectArtifact: Sendable, Hashable {
        public let folderName: String
        public let label: String
        /// The folder counts only when one of these files sits next to it, which proves it belongs
        /// to that tool and is not a folder of yours with the same name. Empty: always counts.
        public let markers: [String]
    }

    public static let projectArtifacts: [ProjectArtifact] = [
        ProjectArtifact(folderName: "node_modules", label: "node_modules", markers: []),
        ProjectArtifact(folderName: ".next", label: "Next.js build", markers: ["package.json"]),
        ProjectArtifact(folderName: ".nuxt", label: "Nuxt build", markers: ["package.json"]),
        ProjectArtifact(folderName: ".svelte-kit", label: "SvelteKit build", markers: ["package.json"]),
        ProjectArtifact(folderName: ".turbo", label: "Turborepo cache", markers: ["package.json", "turbo.json"]),
        ProjectArtifact(folderName: ".parcel-cache", label: "Parcel cache", markers: ["package.json"]),
        ProjectArtifact(folderName: ".angular", label: "Angular cache", markers: ["angular.json"]),
        ProjectArtifact(folderName: "target", label: "Rust build", markers: ["Cargo.toml"]),
        ProjectArtifact(folderName: ".build", label: "SwiftPM build", markers: ["Package.swift"]),
        ProjectArtifact(folderName: "build", label: "Flutter build", markers: ["pubspec.yaml"]),
        ProjectArtifact(folderName: "build", label: "Gradle build", markers: ["build.gradle", "build.gradle.kts"]),
        ProjectArtifact(folderName: ".gradle", label: "Gradle project cache",
                        markers: ["settings.gradle", "settings.gradle.kts", "build.gradle", "build.gradle.kts"]),
        ProjectArtifact(folderName: ".dart_tool", label: "Dart tool cache", markers: ["pubspec.yaml"]),
        ProjectArtifact(folderName: "Pods", label: "CocoaPods", markers: ["Podfile"]),
    ]

    /// Cache folders in ~/Library/Caches that this scanner owns, so System Junk does not list them twice.
    public static let libraryCacheFolderNames: Set<String> = Set(
        targets
            .filter { $0.relativePath.hasPrefix("Library/Caches/") }
            .map { URL(fileURLWithPath: $0.relativePath).lastPathComponent }
    )

    public let category = ScanCategory.developerJunk
    public let home: URL
    /// Folders searched for node_modules and other project build folders.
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
            for (folder, artifact) in try findProjectArtifacts(in: root, reporter: &reporter)
            where seen.insert(PathGuard.canonicalPath(folder)).inserted {
                let project = folder.deletingLastPathComponent().lastPathComponent
                // Unselected by default: an active project needs a reinstall or rebuild afterwards.
                if let item = try makeItem(
                    folder, label: "\(artifact.label) · \(project)", selected: false,
                    reporter: &reporter, skipped: &skipped
                ) {
                    items.append(item)
                }
            }
        }

        reporter.send()
        return ScanResult(category: category, items: items.sorted { $0.size > $1.size }, skipped: skipped)
    }

    /// The artifact rule that matches a folder, if any.
    static func artifact(for folder: URL) -> ProjectArtifact? {
        let name = folder.lastPathComponent
        let parent = folder.deletingLastPathComponent()
        return projectArtifacts.first { artifact in
            artifact.folderName == name
                && (artifact.markers.isEmpty || artifact.markers.contains {
                    FileManager.default.fileExists(atPath: parent.appendingPathComponent($0).path)
                })
        }
    }

    /// Build and dependency folders under `root`. Does not descend into a folder it found,
    /// into other hidden folders (such as .git), or into packages.
    func findProjectArtifacts(in root: URL, reporter: inout ProgressReporter) throws -> [(URL, ProjectArtifact)] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsPackageDescendants], // hidden folders are needed: .next, .build, .gradle
            errorHandler: { _, _ in true }
        ) else { return [] }

        let library = PathGuard.canonicalPath(home.appendingPathComponent("Library"))
        var found: [(URL, ProjectArtifact)] = []
        while let url = enumerator.nextObject() as? URL {
            try reporter.fileVisited(url)
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isDirectory == true, values.isSymbolicLink != true else { continue }
            let name = url.lastPathComponent
            if let artifact = Self.artifact(for: url) {
                found.append((url, artifact))
                enumerator.skipDescendants()
            } else if name.hasPrefix(".")
                || enumerator.level >= maxProjectDepth
                || (name == "Library" && PathGuard.canonicalPath(url) == library) {
                enumerator.skipDescendants()
            }
        }
        return found
    }
}
