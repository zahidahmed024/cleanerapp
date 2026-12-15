import Foundation

/// One file or folder that a scanner found and that the user can move to the Trash.
public struct CleanableItem: Sendable, Identifiable, Hashable {
    public let url: URL
    public let category: ScanCategory
    /// Bytes on disk (allocated size), not the logical file length.
    public let size: Int64
    /// Last time the item was opened or modified, when known.
    public let lastUsed: Date?
    public let isDirectory: Bool
    /// Short description shown in the "Kind" column, for example "Xcode DerivedData".
    public let label: String
    /// Items with the same group ID are identical copies (duplicates only).
    public let groupID: String?
    public var isSelected: Bool

    public init(
        url: URL,
        category: ScanCategory,
        size: Int64,
        lastUsed: Date?,
        isDirectory: Bool,
        label: String,
        groupID: String? = nil,
        isSelected: Bool
    ) {
        self.url = url
        self.category = category
        self.size = size
        self.lastUsed = lastUsed
        self.isDirectory = isDirectory
        self.label = label
        self.groupID = groupID
        self.isSelected = isSelected
    }

    public var id: String { url.path }
    public var name: String { url.lastPathComponent }
    /// Non-optional date, so tables can sort on it.
    public var lastUsedSortKey: Date { lastUsed ?? .distantPast }
}

/// A location a scanner could not read, usually because macOS privacy protection denied access.
public struct SkippedPath: Sendable, Hashable, Identifiable {
    public let url: URL
    public let reason: String

    public init(url: URL, reason: String) {
        self.url = url
        self.reason = reason
    }

    public var id: String { url.path }
}

/// What one scanner returns.
public struct ScanResult: Sendable {
    public var category: ScanCategory
    public var items: [CleanableItem]
    public var skipped: [SkippedPath]

    public init(category: ScanCategory, items: [CleanableItem], skipped: [SkippedPath]) {
        self.category = category
        self.items = items
        self.skipped = skipped
    }

    public var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }
}
