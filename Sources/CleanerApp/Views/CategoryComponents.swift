import AppKit
import CleanerCore
import SwiftUI

/// Title, selected total and the "Move to Trash…" button at the top of a category page.
struct CategoryHeader: View {
    let category: ScanCategory
    let state: CategoryState
    let isCleaning: Bool
    let onClean: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: category.systemImage)
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(category.tint)
                .frame(width: 44, height: 44)
                .background(category.tint.opacity(0.12), in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(category.title).font(.title2.weight(.semibold))
                Text(category.summary).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(state.selectedSize.formattedBytes)
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                Text("\(state.selectedItems.count) of \(state.items.count) selected")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button("Move to Trash…", action: onClean)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(state.selectedItems.isEmpty || isCleaning || state.status == .scanning)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }
}

/// Shows the idle, scanning, failed and empty states; shows `content` when there are results.
struct CategoryStateView<Content: View>: View {
    let category: ScanCategory
    let state: CategoryState
    let model: AppModel
    @ViewBuilder let content: () -> Content

    var body: some View {
        switch state.status {
        case .idle:
            ContentUnavailableView {
                Label("Not scanned yet", systemImage: category.systemImage)
            } description: {
                Text(category.summary)
            } actions: {
                Button("Scan") { model.scan(category) }
                    .buttonStyle(.borderedProminent)
            }
        case .scanning:
            VStack(spacing: 12) {
                ProgressView()
                Text("\(state.progress?.filesSeen ?? 0) files checked")
                    .monospacedDigit()
                Text(state.progress?.currentPath ?? " ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 480)
                Button("Stop") { model.cancel(category) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView("Scan failed", systemImage: "exclamationmark.triangle", description: Text(message))
        case .cancelled where state.items.isEmpty:
            ContentUnavailableView {
                Label("Scan stopped", systemImage: "stop.circle")
            } actions: {
                Button("Scan Again") { model.scan(category) }
            }
        default:
            if state.items.isEmpty {
                ContentUnavailableView("Nothing to clean", systemImage: "checkmark.circle", description: Text("No items were found."))
            } else {
                content()
            }
        }
    }
}

/// Footer that lists locations macOS did not let the scanner read.
struct SkippedFooter: View {
    let skipped: [SkippedPath]
    @State private var showingDetails = false

    var body: some View {
        if !skipped.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill").foregroundStyle(.secondary)
                Text("\(skipped.count) location\(skipped.count == 1 ? "" : "s") could not be read.")
                Spacer()
                Button("Details") { showingDetails = true }
                    .popover(isPresented: $showingDetails) {
                        List(skipped) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.url.tildePath).lineLimit(1).truncationMode(.middle)
                                Text(entry.reason).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 460, height: 280)
                    }
            }
            .font(.callout)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }
}

/// Checkbox bound to an item's selection in the model.
///
/// The model is passed in, not read from the environment: on macOS every Table and List cell is
/// its own hosting view, and a reused cell can be laid out before its environment is set, which
/// crashes an `@Environment(AppModel.self)` lookup. Row-level views must not read the environment.
struct SelectionCheckbox: View {
    let item: CleanableItem
    let model: AppModel

    var body: some View {
        Toggle(isOn: Binding(
            get: { item.isSelected },
            set: { model.setSelected($0, item: item) }
        )) {
            EmptyView()
        }
        .toggleStyle(.checkbox)
        .labelsHidden()
        .disabled(model.isLastKeptCopy(item))
        .help(model.isLastKeptCopy(item) ? "One copy is always kept." : "Select for cleaning")
    }
}

struct FileIcon: View {
    let url: URL

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
    }
}

struct CategoryToolbar: ToolbarContent {
    let category: ScanCategory
    let model: AppModel

    var body: some ToolbarContent {
        ToolbarItemGroup {
            Menu {
                Button("Select All") { model.selectAll(category, true) }
                Button("Select None") { model.selectAll(category, false) }
            } label: {
                Label("Selection", systemImage: "checklist")
            }
            .disabled(model.state(category).items.isEmpty)

            if model.state(category).status == .scanning {
                Button { model.cancel(category) } label: {
                    Label("Stop", systemImage: "stop.circle")
                }
            } else {
                Button { model.scan(category) } label: {
                    Label("Rescan", systemImage: "arrow.clockwise")
                }
            }
        }
    }
}
