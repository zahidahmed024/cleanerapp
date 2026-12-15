import Foundation

/// A set of files with identical content.
public struct DuplicateGroup: Sendable, Identifiable, Hashable {
    /// Content hash shared by every file in the group.
    public let id: String
    /// Ordered oldest first. The scanner keeps the first copy unselected.
    public var items: [CleanableItem]

    public var fileSize: Int64 { items.first?.size ?? 0 }
    /// Space that is freed if every copy except one is removed.
    public var wastedBytes: Int64 { fileSize * Int64(max(items.count - 1, 0)) }

    /// Groups duplicate items by `groupID`, keeping the order in which groups first appear.
    public static func groups(from items: [CleanableItem]) -> [DuplicateGroup] {
        var order: [String] = []
        var members: [String: [CleanableItem]] = [:]
        for item in items {
            guard let groupID = item.groupID else { continue }
            if members[groupID] == nil { order.append(groupID) }
            members[groupID, default: []].append(item)
        }
        return order.map { DuplicateGroup(id: $0, items: members[$0] ?? []) }
    }
}
