import Foundation

/// The kinds of cleanup the app offers. Each category has its own scanner and its own safety rules.
public enum ScanCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case systemJunk
    case appLeftovers
    case largeOld
    case duplicates
    case developerJunk

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .systemJunk: "System Junk"
        case .appLeftovers: "App Leftovers"
        case .largeOld: "Large & Old Files"
        case .duplicates: "Duplicates"
        case .developerJunk: "Developer Junk"
        }
    }

    public var summary: String {
        switch self {
        case .systemJunk: "App caches and log files in your Library folder."
        case .appLeftovers: "Data and settings left behind by apps you deleted."
        case .largeOld: "Big files in your home folder that you may not need."
        case .duplicates: "Identical copies of the same file."
        case .developerJunk: "Xcode data, package caches, node_modules and project builds like .next."
        }
    }

    /// SF Symbol name.
    public var systemImage: String {
        switch self {
        case .systemJunk: "trash"
        case .appLeftovers: "app.dashed"
        case .largeOld: "shippingbox"
        case .duplicates: "doc.on.doc"
        case .developerJunk: "hammer"
        }
    }

    /// Categories whose items are shown in groups (`CleanableItem.groupID`).
    public var isGrouped: Bool {
        self == .duplicates || self == .appLeftovers
    }
}
