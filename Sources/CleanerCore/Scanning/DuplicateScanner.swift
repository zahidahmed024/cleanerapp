import Foundation

/// Finds files with identical content in three stages, so most files are never read:
/// 1. group by file size, 2. hash the first 64 KB, 3. hash the whole file.
/// In each group the oldest copy stays unselected, so one copy is always kept.
public struct DuplicateScanner: CleanupScanner {
    public let category = ScanCategory.duplicates
    public let home: URL
    public let roots: [URL]
    public let minimumSize: Int64
    public let partialHashBytes: Int

    public init(home: URL, roots: [URL], minimumSize: Int64 = 1_000_000, partialHashBytes: Int = 64 * 1024) {
        self.home = home
        self.roots = roots
        self.minimumSize = max(minimumSize, 1)
        self.partialHashBytes = partialHashBytes
    }

    public var pathGuard: PathGuard {
        PathGuard(allowedRoots: roots, excluding: [home.appendingPathComponent("Library")], home: home)
    }

    /// Build output and installed dependencies hold many identical files by design.
    /// Removing one copy breaks that build, so these folders are not searched.
    public static let skippedFolderNames: Set<String> = ["node_modules", "Pods", "Carthage", "build", "DerivedData"]
    public static let skippedBundleExtensions: Set<String> = ["app", "framework", "xcframework", "bundle", "xcarchive"]

    struct Candidate {
        let url: URL
        let logicalSize: Int64
        let allocatedSize: Int64
        let created: Date
        let modified: Date?
    }

    struct HashGroup {
        let hash: String
        let members: [Candidate]
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> ScanResult {
        var reporter = ProgressReporter(category: category, handler: progress, interval: 250)
        var skipped: [SkippedPath] = []

        var candidates: [Candidate] = []
        var seenPaths = Set<String>()
        for root in roots {
            try collect(in: root, into: &candidates, seenPaths: &seenPaths, reporter: &reporter)
        }

        var groups: [HashGroup] = []
        let sameSize = Dictionary(grouping: candidates, by: \.logicalSize).values.filter { $0.count > 1 }
        for sizeGroup in sameSize {
            let distinct = Self.distinctFiles(sizeGroup)
            guard distinct.count > 1 else { continue }
            let partial = try hashGroups(distinct, maxBytes: partialHashBytes, reporter: &reporter, skipped: &skipped)
            for prefixGroup in partial {
                // A file no bigger than the prefix was hashed completely already.
                if prefixGroup.members[0].logicalSize <= Int64(partialHashBytes) {
                    groups.append(prefixGroup)
                } else {
                    groups += try hashGroups(prefixGroup.members, maxBytes: nil, reporter: &reporter, skipped: &skipped)
                }
            }
        }

        groups.sort { lhs, rhs in
            let left = lhs.members[0].allocatedSize * Int64(lhs.members.count - 1)
            let right = rhs.members[0].allocatedSize * Int64(rhs.members.count - 1)
            return left > right
        }

        var items: [CleanableItem] = []
        for group in groups {
            let ordered = group.members.sorted { $0.created < $1.created }
            reporter.found(bytes: ordered[0].allocatedSize * Int64(ordered.count - 1))
            for (index, member) in ordered.enumerated() {
                items.append(CleanableItem(
                    url: member.url,
                    category: category,
                    size: member.allocatedSize,
                    lastUsed: member.modified,
                    isDirectory: false,
                    label: "\(ordered.count) copies",
                    groupID: group.hash,
                    isSelected: index > 0 // keep the oldest copy
                ))
            }
        }

        reporter.send()
        return ScanResult(category: category, items: items, skipped: skipped)
    }

    private func collect(
        in root: URL,
        into candidates: inout [Candidate],
        seenPaths: inout Set<String>,
        reporter: inout ProgressReporter
    ) throws {
        let keys: [URLResourceKey] = [
            .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey,
            .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .creationDateKey, .contentModificationDateKey,
        ]
        let keySet = Set(keys)
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return }

        let library = PathGuard.canonicalPath(home.appendingPathComponent("Library"))
        while let url = enumerator.nextObject() as? URL {
            try reporter.fileVisited(url)
            guard let values = try? url.resourceValues(forKeys: keySet) else { continue }
            if values.isDirectory == true {
                let name = url.lastPathComponent
                if Self.skippedFolderNames.contains(name)
                    || Self.skippedBundleExtensions.contains(url.pathExtension.lowercased())
                    || (name == "Library" && PathGuard.canonicalPath(url) == library) {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                  let logicalSize = values.fileSize.map(Int64.init), logicalSize >= minimumSize else { continue }
            let allocated = DirectorySizer.allocatedSize(of: values)
            // No blocks on disk: an iCloud placeholder or sparse file. Reading it would download it.
            guard allocated > 0 else { continue }
            guard seenPaths.insert(PathGuard.canonicalPath(url)).inserted else { continue }
            candidates.append(Candidate(
                url: url,
                logicalSize: logicalSize,
                allocatedSize: allocated,
                created: values.creationDate ?? values.contentModificationDate ?? .distantPast,
                modified: values.contentModificationDate
            ))
        }
    }

    /// Hard links share one inode: they look like copies but removing one frees nothing.
    static func distinctFiles(_ candidates: [Candidate]) -> [Candidate] {
        var seen = Set<String>()
        return candidates.filter { candidate in
            var info = stat()
            guard lstat(candidate.url.path, &info) == 0 else { return false }
            return seen.insert("\(info.st_dev):\(info.st_ino)").inserted
        }
    }

    private func hashGroups(
        _ candidates: [Candidate],
        maxBytes: Int?,
        reporter: inout ProgressReporter,
        skipped: inout [SkippedPath]
    ) throws -> [HashGroup] {
        var byHash: [String: [Candidate]] = [:]
        for candidate in candidates {
            try reporter.fileVisited(candidate.url)
            do {
                let hash = try FileHasher.sha256(of: candidate.url, maxBytes: maxBytes)
                byHash[hash, default: []].append(candidate)
            } catch let cancellation as CancellationError {
                throw cancellation
            } catch {
                skipped.append(SkippedPath(url: candidate.url, reason: error.localizedDescription))
            }
        }
        return byHash
            .filter { $0.value.count > 1 }
            .map { HashGroup(hash: $0.key, members: $0.value) }
    }
}
