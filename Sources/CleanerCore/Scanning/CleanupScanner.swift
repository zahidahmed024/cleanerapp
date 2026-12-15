import Foundation

/// One scanner per `ScanCategory`. Named `CleanupScanner` to avoid a clash with Foundation's `Scanner`.
public protocol CleanupScanner: Sendable {
    var category: ScanCategory { get }
    /// The safety rules for items this scanner produces. The cleaner checks every item against it.
    var pathGuard: PathGuard { get }
    /// Throws `CancellationError` when the surrounding task is cancelled.
    func scan(progress: @escaping ProgressHandler) async throws -> ScanResult
}

extension CleanupScanner {
    /// Measures a file or folder and turns it into an item. Unreadable items go to `skipped`.
    func makeItem(
        _ url: URL,
        label: String,
        selected: Bool,
        groupID: String? = nil,
        minimumSize: Int64 = 1,
        reporter: inout ProgressReporter,
        skipped: inout [SkippedPath]
    ) throws -> CleanableItem? {
        do {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey])
            if values.isSymbolicLink == true { return nil }
            let isDirectory = values.isDirectory == true
            // Probe read access first: privacy-protected folders fail here instead of silently measuring as empty.
            if isDirectory { _ = try FileManager.default.contentsOfDirectory(atPath: url.path) }
            let size = try DirectorySizer.size(of: url) { try reporter.fileVisited($0) }
            guard size >= minimumSize else { return nil }
            reporter.found(bytes: size)
            return CleanableItem(
                url: url,
                category: category,
                size: size,
                lastUsed: values.contentModificationDate,
                isDirectory: isDirectory,
                label: label,
                groupID: groupID,
                isSelected: selected
            )
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            skipped.append(SkippedPath(url: url, reason: error.localizedDescription))
            return nil
        }
    }
}
