import Foundation

/// Moves an item to the Trash. A protocol so tests can use a fake instead of the real Trash.
public protocol Trasher: Sendable {
    /// Returns the item's new location in the Trash, when known.
    @discardableResult
    func trash(_ url: URL) throws -> URL?
}

/// Uses `FileManager.trashItem`, so the user can restore items with Finder's "Put Back".
public struct FileManagerTrasher: Trasher {
    public init() {}

    @discardableResult
    public func trash(_ url: URL) throws -> URL? {
        var resulting: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resulting)
        return resulting as URL?
    }
}
