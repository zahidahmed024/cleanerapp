import Foundation

/// User-adjustable scan options. Sizes use decimal units, like Finder.
public struct ScanSettings: Codable, Sendable, Equatable {
    public var largeFileMinimumMB: Int = 500
    /// 0 means any age.
    public var largeFileMinimumAgeMonths: Int = 0
    public var duplicateMinimumKB: Int = 1_000
    public var systemJunkMinimumKB: Int = 500
    public var duplicateFolders: [String] = []
    /// Folders searched for node_modules and project build folders such as .next.
    public var projectFolders: [String] = []

    public init() {}

    public static func defaults(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> ScanSettings {
        var settings = ScanSettings()
        settings.duplicateFolders = existingFolders(
            ["Downloads", "Documents", "Desktop", "Pictures", "Movies", "Music"], in: home)
        settings.projectFolders = existingFolders(
            ["Desktop", "Documents", "Developer", "Projects", "Code", "dev", "src", "workspace", "repos", "GitHub"], in: home)
        return settings
    }

    /// Folders that exist, without the same folder twice (APFS is usually case-insensitive).
    private static func existingFolders(_ names: [String], in home: URL) -> [String] {
        var seen = Set<String>()
        return names
            .map { home.appendingPathComponent($0, isDirectory: true) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .filter { seen.insert(PathGuard.canonicalPath($0).lowercased()).inserted }
            .map(\.path)
    }

    public func scanner(for category: ScanCategory, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> any CleanupScanner {
        switch category {
        case .systemJunk:
            SystemJunkScanner(home: home, minimumSize: Int64(systemJunkMinimumKB) * 1_000)
        case .appLeftovers:
            AppLeftoversScanner(home: home)
        case .largeOld:
            LargeOldFilesScanner(
                home: home,
                minimumSize: Int64(largeFileMinimumMB) * 1_000_000,
                minimumAge: largeFileMinimumAgeMonths > 0 ? TimeInterval(largeFileMinimumAgeMonths) * 30 * 86_400 : nil
            )
        case .duplicates:
            DuplicateScanner(
                home: home,
                roots: duplicateFolders.map { URL(fileURLWithPath: $0, isDirectory: true) },
                minimumSize: Int64(duplicateMinimumKB) * 1_000
            )
        case .developerJunk:
            DeveloperJunkScanner(home: home, projectRoots: projectFolders.map { URL(fileURLWithPath: $0, isDirectory: true) })
        }
    }
}
