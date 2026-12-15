import CoreServices
import Foundation

/// Finds big files in the home folder. Skips ~/Library, hidden folders and the inside of
/// packages (apps, Photos libraries). Optionally keeps only files not used for a while.
public struct LargeOldFilesScanner: CleanupScanner {
    public let category = ScanCategory.largeOld
    public let home: URL
    public let roots: [URL]
    public let minimumSize: Int64
    /// Keep only files whose last use is older than this. Nil: any age.
    public let minimumAge: TimeInterval?
    public let now: Date

    public init(home: URL, roots: [URL]? = nil, minimumSize: Int64, minimumAge: TimeInterval? = nil, now: Date = Date()) {
        self.home = home
        self.roots = roots ?? [home]
        self.minimumSize = minimumSize
        self.minimumAge = minimumAge
        self.now = now
    }

    public var pathGuard: PathGuard {
        PathGuard(allowedRoots: roots, excluding: [home.appendingPathComponent("Library")], home: home)
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> ScanResult {
        var reporter = ProgressReporter(category: category, handler: progress)
        var items: [CleanableItem] = []
        var seen = Set<String>()
        for root in roots {
            try collect(in: root, items: &items, seen: &seen, reporter: &reporter)
        }
        reporter.send()
        return ScanResult(category: category, items: items.sorted { $0.size > $1.size }, skipped: [])
    }

    private func collect(
        in root: URL,
        items: inout [CleanableItem],
        seen: inout Set<String>,
        reporter: inout ProgressReporter
    ) throws {
        let keys: [URLResourceKey] = [
            .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .contentModificationDateKey,
        ]
        let keySet = Set(keys)
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return }

        let library = PathGuard.canonicalPath(home.appendingPathComponent("Library"))
        let cutoff = minimumAge.map { now.addingTimeInterval(-$0) }

        while let url = enumerator.nextObject() as? URL {
            try reporter.fileVisited(url)
            guard let values = try? url.resourceValues(forKeys: keySet) else { continue }
            if values.isDirectory == true {
                let name = url.lastPathComponent
                // node_modules is listed by Developer Junk; listing its files here too would double-count.
                if name == "node_modules" || (name == "Library" && PathGuard.canonicalPath(url) == library) {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }

            let size = DirectorySizer.allocatedSize(of: values)
            guard size >= minimumSize else { continue }
            let lastUsed = Self.lastUsedDate(of: url, modified: values.contentModificationDate)
            if let cutoff, let lastUsed, lastUsed > cutoff { continue }
            guard seen.insert(PathGuard.canonicalPath(url)).inserted else { continue }

            reporter.found(bytes: size)
            items.append(CleanableItem(
                url: url,
                category: category,
                size: size,
                lastUsed: lastUsed,
                isDirectory: false,
                label: url.pathExtension.isEmpty ? "File" : "\(url.pathExtension.uppercased()) file",
                isSelected: false // user data: never pre-selected
            ))
        }
    }

    /// The later of Spotlight's "last opened" date and the modification date.
    static func lastUsedDate(of url: URL, modified: Date?) -> Date? {
        var dates: [Date] = []
        if let modified { dates.append(modified) }
        if let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL),
           let opened = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date {
            dates.append(opened)
        }
        return dates.max()
    }
}
