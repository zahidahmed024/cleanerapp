import Foundation

public struct CleanReport: Sendable {
    public struct Failure: Sendable, Hashable, Identifiable {
        public let item: CleanableItem
        public let reason: String
        public var id: String { item.id }
    }

    public let dryRun: Bool
    /// Items moved to the Trash (or, in a dry run, items that would be moved).
    public var trashed: [CleanableItem] = []
    public var failures: [Failure] = []

    public init(dryRun: Bool) {
        self.dryRun = dryRun
    }

    public var freedBytes: Int64 { trashed.reduce(0) { $0 + $1.size } }
}

/// Result of trashing items the user picked by hand in the Disk Space view.
public struct ManualTrashReport: Sendable {
    public struct Failure: Sendable, Hashable, Identifiable {
        public let entry: SpaceEntry
        public let reason: String
        public var id: String { entry.id }
    }

    public var trashed: [SpaceEntry] = []
    public var failures: [Failure] = []

    public init() {}

    public var freedBytes: Int64 { trashed.reduce(0) { $0 + $1.size } }
}

/// Checks every item against a `PathGuard`, then moves it to the Trash.
public struct Cleaner: Sendable {
    public let guards: [ScanCategory: PathGuard]
    public let trasher: any Trasher
    /// Each trashed or refused path is appended here. Nil disables logging.
    public let logURL: URL?

    public init(guards: [ScanCategory: PathGuard] = [:], trasher: any Trasher = FileManagerTrasher(), logURL: URL? = nil) {
        self.guards = guards
        self.trasher = trasher
        self.logURL = logURL
    }

    public static func defaultLogURL(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Logs/CleanerApp/cleaner.log")
    }

    /// Cleans scan results. Each item is checked against the guard of its category.
    public func clean(_ items: [CleanableItem], dryRun: Bool = false) -> CleanReport {
        var report = CleanReport(dryRun: dryRun)
        var log: [String] = []
        let stamp = ISO8601DateFormatter().string(from: Date())

        for item in items {
            guard let pathGuard = guards[item.category] else {
                report.failures.append(.init(item: item, reason: "No safety rules exist for this category."))
                continue
            }
            if let reason = trashOne(item.url, size: item.size, pathGuard: pathGuard, dryRun: dryRun, stamp: stamp, log: &log) {
                report.failures.append(.init(item: item, reason: reason))
            } else {
                report.trashed.append(item)
            }
        }

        if !dryRun { appendLog(log) }
        return report
    }

    /// Trashes items picked by hand, all checked against one guard.
    public func trash(_ entries: [SpaceEntry], using pathGuard: PathGuard, dryRun: Bool = false) -> ManualTrashReport {
        var report = ManualTrashReport()
        var log: [String] = []
        let stamp = ISO8601DateFormatter().string(from: Date())

        for entry in entries {
            if let reason = trashOne(entry.url, size: entry.size, pathGuard: pathGuard, dryRun: dryRun, stamp: stamp, log: &log) {
                report.failures.append(.init(entry: entry, reason: reason))
            } else {
                report.trashed.append(entry)
            }
        }

        if !dryRun { appendLog(log) }
        return report
    }

    /// Returns nil when the item was trashed (or would be, in a dry run), otherwise the reason it was not.
    private func trashOne(
        _ url: URL, size: Int64, pathGuard: PathGuard, dryRun: Bool, stamp: String, log: inout [String]
    ) -> String? {
        do {
            try pathGuard.validate(url)
            if !dryRun {
                try trasher.trash(url)
                log.append("\(stamp)\tTRASHED\t\(size)\t\(url.path)")
            }
            return nil
        } catch let violation as PathGuard.Violation {
            log.append("\(stamp)\tREFUSED\t\(violation)\t\(url.path)")
            return violation.description
        } catch {
            log.append("\(stamp)\tFAILED\t\(error.localizedDescription)\t\(url.path)")
            return error.localizedDescription
        }
    }

    private func appendLog(_ lines: [String]) {
        guard let logURL, !lines.isEmpty else { return }
        let data = Data((lines.joined(separator: "\n") + "\n").utf8)
        let fileManager = FileManager.default
        try? fileManager.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: logURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: logURL)
        }
    }
}
