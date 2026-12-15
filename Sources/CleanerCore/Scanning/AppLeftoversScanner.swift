import CoreServices
import Foundation

/// The bundle IDs of apps installed on this Mac.
public struct InstalledApps: Sendable {
    /// Lowercased bundle IDs.
    public let bundleIDs: Set<String>
    /// Lowercased first two parts of each ID, for example "com.spotify".
    let vendors: Set<String>

    public init<S: Sequence>(bundleIDs: S) where S.Element == String {
        let ids = Set(bundleIDs.map { $0.lowercased() })
        self.bundleIDs = ids
        self.vendors = Set(ids.compactMap(Self.vendor(of:)))
    }

    /// "com.spotify.client" becomes "com.spotify".
    public static func vendor(of bundleID: String) -> String? {
        let parts = bundleID.lowercased().split(separator: ".")
        guard parts.count >= 2 else { return nil }
        return "\(parts[0]).\(parts[1])"
    }

    /// True when an installed app could own data stored under this ID.
    ///
    /// Any installed app from the same vendor counts as an owner, because one app often keeps
    /// data under its helpers' IDs (for example "com.docker.helper" for "com.docker.docker").
    /// This misses leftovers of a deleted app whose vendor still has another app installed,
    /// which is the safe direction to be wrong in.
    public func owns(_ bundleID: String) -> Bool {
        let id = bundleID.lowercased()
        if bundleIDs.contains(id) { return true }
        guard let vendor = Self.vendor(of: id) else { return true }
        return vendors.contains(vendor)
    }

    /// Finds installed apps with Spotlight and by walking the usual app folders.
    public static func discover(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> InstalledApps {
        let roots = [
            "/Applications", "/System/Applications", "/System/Library/CoreServices",
            "/Library/Application Support", home.appendingPathComponent("Applications").path,
        ].map { URL(fileURLWithPath: $0, isDirectory: true) }
        return InstalledApps(bundleIDs: spotlightBundleIDs() + bundleIDsOfApps(in: roots))
    }

    static func spotlightBundleIDs() -> [String] {
        let queryText = "kMDItemContentType == 'com.apple.application-bundle'" as CFString
        guard let query = MDQueryCreate(kCFAllocatorDefault, queryText, [kMDItemCFBundleIdentifier] as CFArray, nil),
              MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        defer { MDQueryStop(query) }
        var ids: [String] = []
        for index in 0..<MDQueryGetResultCount(query) {
            guard let raw = MDQueryGetResultAtIndex(query, index) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            if let id = MDItemCopyAttribute(item, kMDItemCFBundleIdentifier) as? String {
                ids.append(id)
            }
        }
        return ids
    }

    static func bundleIDsOfApps(in roots: [URL], maxDepth: Int = 3) -> [String] {
        var ids: [String] = []
        for root in roots {
            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else { continue }
            while let url = enumerator.nextObject() as? URL {
                if url.pathExtension == "app" {
                    if let id = Bundle(url: url)?.bundleIdentifier { ids.append(id) }
                } else if enumerator.level >= maxDepth {
                    enumerator.skipDescendants()
                }
            }
        }
        return ids
    }
}

public enum AppLeftoversError: LocalizedError {
    case appListUnavailable

    public var errorDescription: String? {
        "Could not list the installed apps (Spotlight may be turned off), so leftovers cannot be identified safely."
    }
}

/// Finds data that apps keep in your Library folder, for apps that are no longer installed.
///
/// Only entries named with a bundle ID (such as "com.spotify.client") are considered, because a
/// plain name like "MobileSync" cannot be tied to an app safely. Apple's own IDs are never listed.
/// Items are grouped by vendor and are never selected by default: Application Support can hold
/// documents you may want back if you reinstall.
public struct AppLeftoversScanner: CleanupScanner {
    public struct Location: Sendable, Hashable {
        public let relativePath: String
        public let label: String
    }

    public static let locations: [Location] = [
        Location(relativePath: "Library/Application Support", label: "Application Support"),
        Location(relativePath: "Library/Containers", label: "Container"),
        Location(relativePath: "Library/Group Containers", label: "Group Container"),
        Location(relativePath: "Library/Caches", label: "Cache"),
        Location(relativePath: "Library/Preferences", label: "Preferences"),
        Location(relativePath: "Library/Saved Application State", label: "Saved State"),
        Location(relativePath: "Library/HTTPStorages", label: "Web Storage"),
        Location(relativePath: "Library/WebKit", label: "WebKit Data"),
        Location(relativePath: "Library/Logs", label: "Logs"),
    ]

    /// Protected locations this category must be able to clean inside.
    public static let unlockedLocations = [
        "Library/Application Support", "Library/Containers", "Library/Group Containers", "Library/Preferences",
    ]

    public let category = ScanCategory.appLeftovers
    public let home: URL
    /// Nil: discover installed apps when the scan starts.
    public let installedApps: InstalledApps?

    public init(home: URL, installedApps: InstalledApps? = nil) {
        self.home = home
        self.installedApps = installedApps
    }

    var launchAgents: URL { home.appendingPathComponent("Library/LaunchAgents", isDirectory: true) }

    public var pathGuard: PathGuard {
        let roots = Self.locations.map { home.appendingPathComponent($0.relativePath, isDirectory: true) } + [launchAgents]
        return PathGuard(allowedRoots: roots, home: home, unlocking: Self.unlockedLocations)
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> ScanResult {
        let installed = installedApps ?? InstalledApps.discover(home: home)
        // Too few apps means discovery failed. Flagging everything would be wrong and dangerous.
        guard installedApps != nil || installed.bundleIDs.count >= 10 else {
            throw AppLeftoversError.appListUnavailable
        }

        var reporter = ProgressReporter(category: category, handler: progress)
        var items: [CleanableItem] = []
        var skipped: [SkippedPath] = []
        let fileManager = FileManager.default

        for location in Self.locations {
            let folder = home.appendingPathComponent(location.relativePath, isDirectory: true)
            guard let names = try? fileManager.contentsOfDirectory(atPath: folder.path) else { continue }
            for name in names.sorted() {
                try Task.checkCancellation()
                // Tool caches such as org.swift.swiftpm belong to Developer Junk, not to an app.
                guard !DeveloperJunkScanner.libraryCacheFolderNames.contains(name),
                      let id = Self.bundleID(fromEntryName: name), !Self.isSystem(id), !installed.owns(id) else { continue }
                if let item = try makeItem(
                    folder.appendingPathComponent(name), label: location.label, selected: false,
                    groupID: InstalledApps.vendor(of: id) ?? id, reporter: &reporter, skipped: &skipped
                ) {
                    items.append(item)
                }
            }
        }

        // Launch agents whose program no longer exists: they keep failing at every login.
        if let names = try? fileManager.contentsOfDirectory(atPath: launchAgents.path) {
            for name in names.sorted() where name.hasSuffix(".plist") {
                let url = launchAgents.appendingPathComponent(name)
                guard let label = Self.orphanedAgentLabel(at: url), !Self.isSystem(label) else { continue }
                if let item = try makeItem(
                    url, label: "Launch Agent", selected: false,
                    groupID: InstalledApps.vendor(of: label) ?? label, reporter: &reporter, skipped: &skipped
                ) {
                    items.append(item)
                }
            }
        }

        reporter.send()
        return ScanResult(category: category, items: Self.sortedByGroupSize(items), skipped: skipped)
    }

    /// Turns a Library entry name into a bundle ID, or nil when the name is not one.
    /// Handles "com.x.app.plist", "com.x.app.savedState", "group.com.x.app", "TEAMID1234.com.x.app"
    /// and combinations such as "TEAMID1234.group.com.x.app".
    static func bundleID(fromEntryName name: String) -> String? {
        var id = name
        for suffix in [".plist", ".savedState", ".binarycookies"] where id.hasSuffix(suffix) {
            id.removeLast(suffix.count)
        }
        var stripped = true
        while stripped {
            stripped = false
            for prefix in ["group.", "groups."] where id.hasPrefix(prefix) {
                id.removeFirst(prefix.count)
                stripped = true
            }
            if let dot = id.firstIndex(of: "."),
               id.distance(from: id.startIndex, to: dot) == 10,
               id[..<dot].allSatisfy({ $0.isUppercase || $0.isNumber }) {
                id = String(id[id.index(after: dot)...]) // team ID prefix
                stripped = true
            }
        }

        let parts = id.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3,
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" } }),
              let first = parts.first, (2...6).contains(first.count), first.allSatisfy({ $0.isLowercase })
        else { return nil }
        return id
    }

    /// Apple's own IDs, including old ones Apple still uses ("is.workflow" is the Shortcuts app's
    /// original ID; its group containers keep that name), and this app's own ID.
    static let systemPrefixes = ["com.apple.", "is.workflow."]

    static func isSystem(_ bundleID: String) -> Bool {
        let id = bundleID.lowercased()
        return systemPrefixes.contains { id.hasPrefix($0) } || id == "local.cleanerapp"
    }

    /// The agent's label when its program path is absolute and missing, else nil.
    static func orphanedAgentLabel(at url: URL) -> String? {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        let program = (plist["Program"] as? String) ?? (plist["ProgramArguments"] as? [String])?.first
        guard let program, program.hasPrefix("/"), !FileManager.default.fileExists(atPath: program) else { return nil }
        return (plist["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
    }

    /// Biggest groups first; inside a group, biggest items first.
    static func sortedByGroupSize(_ items: [CleanableItem]) -> [CleanableItem] {
        var totals: [String: Int64] = [:]
        for item in items { totals[item.groupID ?? "", default: 0] += item.size }
        return items.sorted { lhs, rhs in
            let left = lhs.groupID ?? "", right = rhs.groupID ?? ""
            if left != right {
                let leftTotal = totals[left] ?? 0, rightTotal = totals[right] ?? 0
                return leftTotal != rightTotal ? leftTotal > rightTotal : left < right
            }
            return lhs.size > rhs.size
        }
    }
}
