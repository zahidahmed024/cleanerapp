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

/// Checks every item against its category's `PathGuard`, then moves it to the Trash.
public struct Cleaner: Sendable {
    public let guards: [ScanCategory: PathGuard]
    public let trasher: any Trasher
    /// Each trashed or refused path is appended here. Nil disables logging.
    public let logURL: URL?

    public init(guards: [ScanCategory: PathGuard], trasher: any Trasher = FileManagerTrasher(), logURL: URL? = nil) {
        self.guards = guards
        self.trasher = trasher
        self.logURL = logURL
    }

    public static func defaultLogURL(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Logs/CleanerApp/cleaner.log")
    }

    public func clean(_ items: [CleanableItem], dryRun: Bool = false) -> CleanReport {
        var report = CleanReport(dryRun: dryRun)
        var log: [String] = []
        let stamp = ISO8601DateFormatter().string(from: Date())

        for item in items {
            guard let pathGuard = guards[item.category] else {
                report.failures.append(.init(item: item, reason: "No safety rules exist for this category."))
                continue
            }
            do {
                try pathGuard.validate(item.url)
                if !dryRun {
                    try trasher.trash(item.url)
                    log.append("\(stamp)\tTRASHED\t\(item.size)\t\(item.url.path)")
                }
                report.trashed.append(item)
            } catch let violation as PathGuard.Violation {
                report.failures.append(.init(item: item, reason: violation.description))
                log.append("\(stamp)\tREFUSED\t\(violation)\t\(item.url.path)")
            } catch {
                report.failures.append(.init(item: item, reason: error.localizedDescription))
                log.append("\(stamp)\tFAILED\t\(error.localizedDescription)\t\(item.url.path)")
            }
        }

        if !dryRun { appendLog(log) }
        return report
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
