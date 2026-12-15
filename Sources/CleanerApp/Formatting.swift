import AppKit
import CleanerCore
import SwiftUI

extension Int64 {
    var formattedBytes: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}

extension URL {
    /// Path with the home folder shown as "~".
    var tildePath: String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}

extension ScanCategory {
    var tint: Color {
        switch self {
        case .systemJunk: .blue
        case .appLeftovers: .pink
        case .largeOld: .orange
        case .duplicates: .purple
        case .developerJunk: .green
        }
    }
}

@MainActor
enum Finder {
    static func reveal(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
}
