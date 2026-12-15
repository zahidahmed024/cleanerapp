import Foundation

/// One folder in a measured tree. Holds only folders; files are listed on demand with `SpaceAnalyzer.files(in:)`,
/// which keeps memory low for homes with millions of files.
public struct DirectoryNode: Sendable, Identifiable {
    public let url: URL
    /// Bytes on disk of everything below this folder.
    public var size: Int64
    public var fileCount: Int
    /// Subfolders, biggest first.
    public var children: [DirectoryNode]
    /// False when macOS did not allow reading the folder. Its size then shows as zero.
    public let isReadable: Bool

    public init(url: URL, size: Int64, fileCount: Int, children: [DirectoryNode], isReadable: Bool) {
        self.url = url
        self.size = size
        self.fileCount = fileCount
        self.children = children
        self.isReadable = isReadable
    }

    public var id: String { url.path }
    public var name: String { url.lastPathComponent }

    /// The folder at `target`, if it is this folder or below it.
    public func descendant(at target: URL) -> DirectoryNode? {
        let path = target.path
        if path == url.path { return self }
        guard let child = children.first(where: { Self.isPath(path, inOrAt: $0.url.path) }) else { return nil }
        return child.descendant(at: target)
    }

    /// A copy of the tree with the item at `target` gone and its size taken off every parent folder.
    public func removing(_ target: URL, size removedBytes: Int64, fileCount removedFiles: Int) -> DirectoryNode {
        let path = target.path
        guard Self.isPath(path, inside: url.path) else { return self }
        var copy = self
        copy.size = max(copy.size - removedBytes, 0)
        copy.fileCount = max(copy.fileCount - removedFiles, 0)
        if let index = copy.children.firstIndex(where: { $0.url.path == path }) {
            copy.children.remove(at: index)
        } else if let index = copy.children.firstIndex(where: { Self.isPath(path, inside: $0.url.path) }) {
            copy.children[index] = copy.children[index].removing(target, size: removedBytes, fileCount: removedFiles)
            copy.children.sort { $0.size > $1.size }
        }
        return copy
    }

    static func isPath(_ path: String, inside parent: String) -> Bool {
        parent == "/" ? path.count > 1 && path.hasPrefix("/") : path.hasPrefix(parent + "/")
    }

    static func isPath(_ path: String, inOrAt parent: String) -> Bool {
        path == parent || isPath(path, inside: parent)
    }
}

/// One row in the Disk Space view: a folder (from the tree) or a file.
public struct SpaceEntry: Sendable, Identifiable, Hashable {
    public let url: URL
    public let size: Int64
    public let isDirectory: Bool
    /// Files inside a folder; 1 for a file.
    public let fileCount: Int
    public let isReadable: Bool

    public init(url: URL, size: Int64, isDirectory: Bool, fileCount: Int, isReadable: Bool = true) {
        self.url = url
        self.size = size
        self.isDirectory = isDirectory
        self.fileCount = fileCount
        self.isReadable = isReadable
    }

    public init(node: DirectoryNode) {
        self.init(url: node.url, size: node.size, isDirectory: true, fileCount: node.fileCount, isReadable: node.isReadable)
    }

    public var id: String { url.path }
    public var name: String { url.lastPathComponent }
}

/// Measures every folder under a root, like a disk map.
public enum SpaceAnalyzer {
    public typealias Progress = @Sendable (_ filesSeen: Int, _ currentPath: String) -> Void

    /// Protected locations the Disk Space view may trash inside, because the user picks each item by hand.
    /// Keychains, Preferences, Mail, Messages and iCloud folders stay protected.
    public static let unlockedLocations = [
        "Library/Application Support", "Library/Containers", "Library/Group Containers",
    ]

    /// Mount points and system volume folders. Skipped so other disks and firmlinked
    /// copies of the data volume are not counted twice when the root is "/".
    static let skippedPaths: Set<String> = ["/Volumes", "/System/Volumes", "/private/var/vm", "/dev"]

    static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey, .isVolumeKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
    ]
    static let keySet = Set(keys)

    /// Builds the folder tree. Never follows symlinks. Throws `CancellationError` when the task is cancelled.
    /// The root is resolved first (for example /var becomes /private/var), because folder listings
    /// return resolved paths and every node's path must start with the root's path.
    public static func analyze(_ root: URL, progress: @escaping Progress = { _, _ in }) async throws -> DirectoryNode {
        var counter = Counter(progress: progress)
        let resolvedRoot = URL(fileURLWithPath: PathGuard.canonicalPath(root), isDirectory: true)
        let node = try build(resolvedRoot, counter: &counter)
        progress(counter.files, "")
        return node
    }

    /// The regular files directly inside `folder`, biggest first.
    public static func files(in folder: URL) -> [SpaceEntry] {
        guard let contents = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys) else {
            return []
        }
        return contents.compactMap { url -> SpaceEntry? in
            guard let values = try? url.resourceValues(forKeys: keySet),
                  values.isRegularFile == true, values.isSymbolicLink != true else { return nil }
            return SpaceEntry(url: url, size: DirectorySizer.allocatedSize(of: values), isDirectory: false, fileCount: 1)
        }
        .sorted { $0.size > $1.size }
    }

    struct Counter {
        let progress: Progress
        var files = 0

        mutating func tick(_ url: URL) throws {
            files += 1
            guard files % 2_000 == 0 else { return }
            try Task.checkCancellation()
            progress(files, url.path)
        }
    }

    static func build(_ url: URL, counter: inout Counter) throws -> DirectoryNode {
        let contents: [URL]
        do {
            contents = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: keys)
        } catch {
            return DirectoryNode(url: url, size: 0, fileCount: 0, children: [], isReadable: false)
        }

        var size: Int64 = 0
        var fileCount = 0
        var children: [DirectoryNode] = []
        for child in contents {
            guard let values = try? child.resourceValues(forKeys: keySet), values.isSymbolicLink != true else { continue }
            if values.isDirectory == true {
                if values.isVolume == true || skippedPaths.contains(child.path) { continue }
                let node = try build(child, counter: &counter)
                size += node.size
                fileCount += node.fileCount
                children.append(node)
            } else if values.isRegularFile == true {
                size += DirectorySizer.allocatedSize(of: values)
                fileCount += 1
                try counter.tick(child)
            }
        }
        children.sort { $0.size > $1.size }
        return DirectoryNode(url: url, size: size, fileCount: fileCount, children: children, isReadable: true)
    }
}

/// Capacity of the disk that holds a path.
public struct VolumeSpace: Sendable {
    public let name: String
    public let total: Int64
    /// Free space, counting purgeable space macOS can reclaim on demand.
    public let available: Int64

    public var used: Int64 { max(total - available, 0) }

    public static func of(_ url: URL) -> VolumeSpace? {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? url.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return VolumeSpace(name: values.volumeName ?? "Disk", total: Int64(total), available: available)
    }
}
