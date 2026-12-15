import Foundation

/// Lists each app's folder in ~/Library/Caches and ~/Library/Logs as one item.
public struct SystemJunkScanner: CleanupScanner {
    public let category = ScanCategory.systemJunk
    public let home: URL
    public let minimumSize: Int64

    /// Folders another category owns, or that this app writes itself.
    public static let excludedNames: Set<String> =
        DeveloperJunkScanner.libraryCacheFolderNames.union(["CleanerApp", ".DS_Store"])

    public init(home: URL, minimumSize: Int64 = 500_000) {
        self.home = home
        self.minimumSize = minimumSize
    }

    var roots: [(url: URL, label: String)] {
        [
            (home.appendingPathComponent("Library/Caches", isDirectory: true), "App cache"),
            (home.appendingPathComponent("Library/Logs", isDirectory: true), "Log files"),
        ]
    }

    public var pathGuard: PathGuard {
        PathGuard(allowedRoots: roots.map(\.url), home: home)
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> ScanResult {
        var reporter = ProgressReporter(category: category, handler: progress)
        var items: [CleanableItem] = []
        var skipped: [SkippedPath] = []

        for root in roots {
            guard FileManager.default.fileExists(atPath: root.url.path) else { continue }
            let children: [URL]
            do {
                children = try FileManager.default.contentsOfDirectory(at: root.url, includingPropertiesForKeys: nil)
            } catch {
                skipped.append(SkippedPath(url: root.url, reason: error.localizedDescription))
                continue
            }
            for child in children where !Self.excludedNames.contains(child.lastPathComponent) {
                try Task.checkCancellation()
                if let item = try makeItem(
                    child, label: root.label, selected: true, minimumSize: minimumSize,
                    reporter: &reporter, skipped: &skipped
                ) {
                    items.append(item)
                }
            }
        }

        reporter.send()
        return ScanResult(category: category, items: items.sorted { $0.size > $1.size }, skipped: skipped)
    }
}
