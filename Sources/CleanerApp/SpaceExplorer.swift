import CleanerCore
import Foundation
import Observation

/// State of the Disk Space view: the measured folder tree and where the user is in it.
@MainActor
@Observable
final class SpaceExplorer {
    enum Phase: Equatable {
        case idle
        case scanning
        case ready
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var filesSeen = 0
    private(set) var currentPath = ""
    /// Folders from the scan root down to the folder on screen.
    private(set) var stack: [DirectoryNode] = []
    /// Files directly inside the folder on screen.
    private(set) var files: [SpaceEntry] = []
    private(set) var isTrashing = false
    private(set) var scannedURL: URL?

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var token = UUID()
    @ObservationIgnored let home: URL

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    var root: DirectoryNode? { stack.first }
    var current: DirectoryNode? { stack.last }

    /// Subfolders and files of the folder on screen, biggest first.
    var entries: [SpaceEntry] {
        guard let current else { return [] }
        return (current.children.map(SpaceEntry.init(node:)) + files).sorted { $0.size > $1.size }
    }

    // MARK: - Scanning

    func scan(_ url: URL) {
        task?.cancel()
        let scanToken = UUID()
        token = scanToken
        scannedURL = url
        phase = .scanning
        filesSeen = 0
        currentPath = ""
        stack = []
        files = []

        let progress: SpaceAnalyzer.Progress = { [weak self] seen, path in
            Task { @MainActor in self?.applyProgress(seen, path, token: scanToken) }
        }
        task = Task { [weak self] in
            do {
                let tree = try await SpaceAnalyzer.analyze(url, progress: progress)
                self?.finish(tree, token: scanToken)
            } catch is CancellationError {
                self?.stop(token: scanToken)
            } catch {
                self?.fail(error.localizedDescription, token: scanToken)
            }
        }
    }

    func rescan() {
        if let scannedURL { scan(scannedURL) }
    }

    func cancel() {
        task?.cancel()
    }

    private func applyProgress(_ seen: Int, _ path: String, token scanToken: UUID) {
        guard token == scanToken, phase == .scanning else { return }
        filesSeen = seen
        if !path.isEmpty { currentPath = path }
    }

    private func finish(_ tree: DirectoryNode, token scanToken: UUID) {
        guard token == scanToken else { return }
        stack = [tree]
        phase = .ready
        loadFiles()
    }

    private func stop(token scanToken: UUID) {
        guard token == scanToken else { return }
        phase = .idle
    }

    private func fail(_ message: String, token scanToken: UUID) {
        guard token == scanToken else { return }
        phase = .failed(message)
    }

    // MARK: - Navigation

    func open(_ entry: SpaceEntry) {
        guard entry.isDirectory, let child = current?.children.first(where: { $0.url == entry.url }) else { return }
        stack.append(child)
        loadFiles()
    }

    func goUp() {
        guard stack.count > 1 else { return }
        stack.removeLast()
        loadFiles()
    }

    /// Jumps to a folder in the breadcrumb. 0 is the scan root.
    func go(toLevel level: Int) {
        guard level >= 0, level < stack.count - 1 else { return }
        stack.removeSubrange((level + 1)...)
        loadFiles()
    }

    private func loadFiles() {
        files = current.map { SpaceAnalyzer.files(in: $0.url) } ?? []
    }

    // MARK: - Trash

    /// Moves hand-picked items to the Trash and takes their size off the tree.
    func trash(_ entries: [SpaceEntry]) async -> ManualTrashReport? {
        guard let root, !entries.isEmpty, !isTrashing else { return nil }
        isTrashing = true
        defer { isTrashing = false }

        let pathGuard = PathGuard(allowedRoots: [root.url], home: home, unlocking: SpaceAnalyzer.unlockedLocations)
        let cleaner = Cleaner(logURL: Cleaner.defaultLogURL(home: home))
        let report = await Task.detached(priority: .userInitiated) {
            cleaner.trash(entries, using: pathGuard)
        }.value

        // Rebuild the path to the current folder from the updated tree.
        var tree = self.root ?? root
        for entry in report.trashed {
            tree = tree.removing(entry.url, size: entry.size, fileCount: entry.fileCount)
        }
        let path = stack.map(\.url)
        stack = path.compactMap { tree.descendant(at: $0) }
        if stack.isEmpty { stack = [tree] }
        loadFiles()
        return report
    }
}
