import CleanerCore
import SwiftUI

/// Shows how much space each folder uses. Double-click a folder to open it; trash what you pick.
struct DiskSpaceView: View {
    @Environment(SpaceExplorer.self) private var explorer
    @Environment(AppModel.self) private var model
    @State private var selection = Set<SpaceEntry.ID>()
    @State private var trashRequest: TrashRequest?
    @State private var choosingFolder = false

    struct TrashRequest: Identifiable {
        let id = UUID()
        let entries: [SpaceEntry]
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .navigationTitle("Disk Space")
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { explorer.goUp() } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .help("Go to the enclosing folder (⌘[)")
                .keyboardShortcut("[", modifiers: .command)
                .disabled(explorer.stack.count < 2)
            }
            ToolbarItemGroup {
                Button { choosingFolder = true } label: {
                    Label("Choose Folder", systemImage: "folder")
                }
                .help("Measure another folder or disk")
                if explorer.phase == .scanning {
                    Button { explorer.cancel() } label: { Label("Stop", systemImage: "stop.circle") }
                } else {
                    Button { explorer.rescan() } label: { Label("Rescan", systemImage: "arrow.clockwise") }
                        .disabled(explorer.scannedURL == nil)
                }
            }
        }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { explorer.scan(url) }
        }
        .sheet(item: $trashRequest) { request in
            ExplorerTrashSheet(entries: request.entries, explorer: explorer, model: model)
        }
        .onChange(of: explorer.current?.id) { selection = [] }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "internaldrive")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(.teal)
                .frame(width: 44, height: 44)
                .background(Color.teal.opacity(0.12), in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text("Disk Space").font(.title2.weight(.semibold))
                Text("See which folders use the most space. Open folders to dig in.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let volume = VolumeSpace.of(explorer.scannedURL ?? explorer.home) {
                VolumeGauge(volume: volume)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch explorer.phase {
        case .idle:
            ContentUnavailableView {
                Label("See what takes up space", systemImage: "internaldrive")
            } description: {
                Text("Measures every folder, biggest first. Nothing is removed unless you choose it.")
            } actions: {
                Button("Scan Home Folder") { explorer.scan(explorer.home) }
                    .buttonStyle(.borderedProminent)
                Button("Choose Folder…") { choosingFolder = true }
            }
        case .scanning:
            VStack(spacing: 12) {
                ProgressView()
                Text("\(explorer.filesSeen.formatted()) files measured")
                    .monospacedDigit()
                Text(explorer.currentPath.isEmpty ? " " : explorer.currentPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 480)
                Button("Stop") { explorer.cancel() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView("Scan failed", systemImage: "exclamationmark.triangle", description: Text(message))
        case .ready:
            browser
        }
    }

    private var browser: some View {
        VStack(spacing: 0) {
            Breadcrumb(explorer: explorer)
            Divider()
            if explorer.entries.isEmpty {
                ContentUnavailableView("Empty folder", systemImage: "folder")
            } else {
                table
            }
            bottomBar
        }
    }

    private var table: some View {
        let entries = explorer.entries
        let folderSize = max(explorer.current?.size ?? 1, 1)
        return Table(entries, selection: $selection) {
            TableColumn("Name") { entry in
                HStack(spacing: 6) {
                    FileIcon(url: entry.url).frame(width: 16, height: 16)
                    Text(entry.name).lineLimit(1)
                    if !entry.isReadable {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(.secondary)
                            .help("macOS did not allow reading this folder, so its size is unknown.")
                    }
                }
                .help(entry.url.path)
            }
            .width(min: 180, ideal: 300)

            TableColumn("Share") { entry in
                let fraction = Double(entry.size) / Double(folderSize)
                HStack(spacing: 8) {
                    SizeBar(fraction: fraction, tint: entry.isDirectory ? .teal : .orange)
                    Text(fraction.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 36, alignment: .trailing)
                }
            }
            .width(min: 120, ideal: 180)

            TableColumn("Size") { entry in
                Text(entry.size.formattedBytes).monospacedDigit()
            }
            .width(90)

            TableColumn("Files") { entry in
                Text(entry.isDirectory ? entry.fileCount.formatted() : "")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(80)

            TableColumn("") { entry in
                if entry.isDirectory {
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
            }
            .width(14)
        }
        .contextMenu(forSelectionType: SpaceEntry.ID.self) { ids in
            let chosen = entries.filter { ids.contains($0.id) }
            if chosen.count == 1, let folder = chosen.first, folder.isDirectory {
                Button("Open") { explorer.open(folder) }
            }
            Button("Reveal in Finder") { Finder.reveal(chosen.map(\.url)) }
            Divider()
            Button("Move to Trash…") { trashRequest = TrashRequest(entries: chosen) }
                .disabled(chosen.isEmpty)
        } primaryAction: { ids in
            let chosen = entries.filter { ids.contains($0.id) }
            if chosen.count == 1, let folder = chosen.first, folder.isDirectory {
                explorer.open(folder)
            } else {
                Finder.reveal(chosen.map(\.url))
            }
        }
    }

    private var selectedEntries: [SpaceEntry] {
        explorer.entries.filter { selection.contains($0.id) }
    }

    private var bottomBar: some View {
        let chosen = selectedEntries
        let chosenSize = chosen.reduce(Int64(0)) { $0 + $1.size }
        return HStack(spacing: 10) {
            if chosen.isEmpty {
                Text("Double-click a folder to open it. Select items to move them to the Trash.")
                    .foregroundStyle(.secondary)
            } else {
                Text("\(chosen.count) selected · \(chosenSize.formattedBytes)")
                    .monospacedDigit()
            }
            Spacer()
            Button("Reveal in Finder") { Finder.reveal(chosen.map(\.url)) }
                .disabled(chosen.isEmpty)
            Button("Move to Trash…") { trashRequest = TrashRequest(entries: chosen) }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(chosen.isEmpty || explorer.isTrashing)
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

/// Clickable path from the scan root to the folder on screen.
private struct Breadcrumb: View {
    let explorer: SpaceExplorer

    var body: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(explorer.stack.enumerated()), id: \.element.id) { level, node in
                        if level > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        let isCurrent = level == explorer.stack.count - 1
                        Button(level == 0 ? node.url.tildePath : node.name) {
                            explorer.go(toLevel: level)
                        }
                        .buttonStyle(.plain)
                        .fontWeight(isCurrent ? .semibold : .regular)
                        .foregroundStyle(isCurrent ? Color.primary : Color.secondary)
                    }
                }
            }
            if let current = explorer.current {
                Text("\(current.size.formattedBytes) · \(current.fileCount.formatted()) files")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

private struct SizeBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(tint.gradient)
                    .frame(width: fraction > 0 ? max(geometry.size.width * min(fraction, 1), 3) : 0)
            }
        }
        .frame(height: 8)
    }
}

private struct VolumeGauge: View {
    let volume: VolumeSpace

    var body: some View {
        let fraction = Double(volume.used) / Double(max(volume.total, 1))
        VStack(alignment: .trailing, spacing: 4) {
            Text("\(volume.available.formattedBytes) free of \(volume.total.formattedBytes)")
                .font(.callout)
                .monospacedDigit()
            ProgressView(value: fraction)
                .tint(fraction > 0.9 ? Color.red : Color.accentColor)
                .frame(width: 200)
            Text(volume.name)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
