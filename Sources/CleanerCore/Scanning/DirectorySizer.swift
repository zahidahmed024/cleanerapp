import Foundation

/// Measures how much disk space a file or folder tree uses.
public enum DirectorySizer {
    static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
    ]
    static let keySet = Set(keys)

    public static func allocatedSize(of values: URLResourceValues) -> Int64 {
        Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
    }

    /// Sums allocated bytes of every regular file below `url`.
    /// Never follows symlinks, so link loops cannot hang it and linked data is not counted.
    /// Unreadable subfolders are skipped. Throws `CancellationError` when the task is cancelled.
    public static func size(of url: URL, onFile: (URL) throws -> Void = { _ in }) throws -> Int64 {
        let rootValues = try url.resourceValues(forKeys: keySet)
        if rootValues.isSymbolicLink == true { return 0 }
        guard rootValues.isDirectory == true else { return allocatedSize(of: rootValues) }

        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else { return 0 }

        var total: Int64 = 0
        var visited = 0
        while let next = enumerator.nextObject() as? URL {
            visited += 1
            if visited % 1024 == 0 { try Task.checkCancellation() }
            guard let values = try? next.resourceValues(forKeys: keySet) else { continue }
            if values.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if values.isRegularFile == true {
                total += allocatedSize(of: values)
                try onFile(next)
            }
        }
        return total
    }
}
