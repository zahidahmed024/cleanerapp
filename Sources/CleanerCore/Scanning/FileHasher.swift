import CryptoKit
import Foundation

public enum FileHasher {
    /// SHA-256 of the file's content, read in chunks so large files do not fill memory.
    /// - Parameter maxBytes: hash only the first `maxBytes` bytes; nil hashes the whole file.
    public static func sha256(of url: URL, maxBytes: Int? = nil, chunkSize: Int = 1 << 20) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        var remaining = maxBytes ?? Int.max
        while remaining > 0 {
            try Task.checkCancellation()
            let finished: Bool = try autoreleasepool {
                guard let data = try handle.read(upToCount: min(chunkSize, remaining)), !data.isEmpty else {
                    return true
                }
                hasher.update(data: data)
                remaining -= data.count
                return false
            }
            if finished { break }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
