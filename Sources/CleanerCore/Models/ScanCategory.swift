import Foundation

/// The kinds of cleanup the app offers. Each category has its own scanner and its own safety rules.
public enum ScanCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case systemJunk
    case largeOld
    case duplicates
    case developerJunk

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .systemJunk: "System Junk"
        case .largeOld: "Large & Old Files"
        case .duplicates: "Duplicates"
        case .developerJunk: "Developer Junk"
        }
    }

    public var summary: String {
        switch self {
        case .systemJunk: "App caches and log files in your Library folder."
        case .largeOld: "Big files in your home folder that you may not need."
        case .duplicates: "Identical copies of the same file."
        case .developerJunk: "Xcode build data, package caches and node_modules."
        }
    }

    /// SF Symbol name.
    public var systemImage: String {
        switch self {
        case .systemJunk: "trash"
        case .largeOld: "shippingbox"
        case .duplicates: "doc.on.doc"
        case .developerJunk: "hammer"
        }
    }
}
