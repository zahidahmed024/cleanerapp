import Foundation

/// Items that belong together: identical copies (Duplicates) or files of one deleted app (App Leftovers).
public struct ItemGroup: Sendable, Identifiable, Hashable {
    /// The shared `groupID`: a content hash for duplicates, a vendor ID such as "com.spotify" for leftovers.
    public let id: String
    /// In scanner order. For duplicates the oldest copy comes first.
    public var items: [CleanableItem]

    public var totalBytes: Int64 { items.reduce(0) { $0 + $1.size } }

    /// Size of one copy (duplicates).
    public var fileSize: Int64 { items.first?.size ?? 0 }
    /// Space freed by removing every copy except one (duplicates).
    public var wastedBytes: Int64 { fileSize * Int64(max(items.count - 1, 0)) }

    /// Groups items by `groupID`, keeping the order in which groups first appear.
    public static func groups(from items: [CleanableItem]) -> [ItemGroup] {
        var order: [String] = []
        var members: [String: [CleanableItem]] = [:]
        for item in items {
            guard let groupID = item.groupID else { continue }
            if members[groupID] == nil { order.append(groupID) }
            members[groupID, default: []].append(item)
        }
        return order.map { ItemGroup(id: $0, items: members[$0] ?? []) }
    }
}
