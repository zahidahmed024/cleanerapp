import Foundation

/// A progress snapshot that a scanner sends while it runs.
public struct ScanProgress: Sendable, Equatable {
    public var category: ScanCategory
    public var currentPath: String
    public var filesSeen: Int
    public var bytesFound: Int64

    public init(category: ScanCategory, currentPath: String, filesSeen: Int, bytesFound: Int64) {
        self.category = category
        self.currentPath = currentPath
        self.filesSeen = filesSeen
        self.bytesFound = bytesFound
    }
}

public typealias ProgressHandler = @Sendable (ScanProgress) -> Void

/// Counts visited files, sends a progress snapshot every `interval` files,
/// and checks for task cancellation at the same rate.
struct ProgressReporter {
    let category: ScanCategory
    let handler: ProgressHandler
    let interval: Int
    private(set) var filesSeen = 0
    private(set) var bytesFound: Int64 = 0

    init(category: ScanCategory, handler: @escaping ProgressHandler, interval: Int = 500) {
        self.category = category
        self.handler = handler
        self.interval = max(interval, 1)
    }

    mutating func fileVisited(_ url: URL) throws {
        filesSeen += 1
        guard filesSeen % interval == 0 else { return }
        try Task.checkCancellation()
        send(currentPath: url.path)
    }

    mutating func found(bytes: Int64) {
        bytesFound += bytes
    }

    func send(currentPath: String = "") {
        handler(ScanProgress(category: category, currentPath: currentPath, filesSeen: filesSeen, bytesFound: bytesFound))
    }
}
