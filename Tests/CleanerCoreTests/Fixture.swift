import Foundation

/// A throwaway folder tree in the temp directory. Deleted when the fixture is released.
final class Fixture {
    let root: URL
    private let fileManager = FileManager.default

    init() throws {
        root = fileManager.temporaryDirectory
            .appendingPathComponent("CleanerCoreTests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        try? fileManager.removeItem(at: root)
    }

    func url(_ relativePath: String) -> URL {
        root.appendingPathComponent(relativePath)
    }

    @discardableResult
    func dir(_ relativePath: String) throws -> URL {
        let url = url(relativePath)
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Writes real bytes (not a sparse file), so allocated size matches content size.
    @discardableResult
    func file(_ relativePath: String, bytes: Int, fill: UInt8 = 0x41, lastByte: UInt8? = nil) throws -> URL {
        let url = url(relativePath)
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data(repeating: fill, count: bytes)
        if let lastByte, bytes > 0 { data[bytes - 1] = lastByte }
        try data.write(to: url)
        return url
    }

    @discardableResult
    func symlink(_ relativePath: String, to destination: URL) throws -> URL {
        let url = url(relativePath)
        try fileManager.createSymbolicLink(at: url, withDestinationURL: destination)
        return url
    }

    func setDates(_ url: URL, created: Date? = nil, modified: Date? = nil) throws {
        var attributes: [FileAttributeKey: Any] = [:]
        if let created { attributes[.creationDate] = created }
        if let modified { attributes[.modificationDate] = modified }
        try fileManager.setAttributes(attributes, ofItemAtPath: url.path)
    }
}
