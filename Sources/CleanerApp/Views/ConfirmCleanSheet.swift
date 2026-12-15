import CleanerCore
import SwiftUI

/// Asks for confirmation, cleans the selected items of a category, then shows what happened.
/// Sheets are separate hosting views too, so the models are passed in rather than read from the environment.
struct ConfirmCleanSheet: View {
    let category: ScanCategory
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var report: CleanReport?

    var body: some View {
        Group {
            if let report {
                TrashSummaryView(
                    count: report.trashed.count,
                    bytes: report.freedBytes,
                    failures: report.failures.map { TrashFailureLine(path: $0.item.url.tildePath, reason: $0.reason) }
                ) { dismiss() }
            } else {
                let items = model.state(category).selectedItems
                TrashConfirmation(
                    lines: items.map { TrashLine(path: $0.url.tildePath, size: $0.size) },
                    note: note,
                    isWorking: model.isCleaning
                ) {
                    Task { report = await model.clean(category) }
                } cancel: {
                    dismiss()
                }
            }
        }
        .padding(24)
        .frame(width: 540)
    }

    private var note: String {
        var text = "You can restore items from the Trash with Put Back. Disk space is freed when you empty the Trash."
        switch category {
        case .duplicates: text += " At least one copy of each file is always kept."
        case .developerJunk: text += " Tools rebuild these folders when they need them."
        case .appLeftovers: text += " These belong to apps that are no longer installed. If you reinstall one, it starts with fresh settings."
        default: break
        }
        return text
    }
}

/// Same flow for items picked by hand in the Disk Space view.
struct ExplorerTrashSheet: View {
    let entries: [SpaceEntry]
    let explorer: SpaceExplorer
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var report: ManualTrashReport?

    var body: some View {
        Group {
            if let report {
                TrashSummaryView(
                    count: report.trashed.count,
                    bytes: report.freedBytes,
                    failures: report.failures.map { TrashFailureLine(path: $0.entry.url.tildePath, reason: $0.reason) }
                ) { dismiss() }
            } else {
                TrashConfirmation(
                    lines: entries.map { TrashLine(path: $0.url.tildePath, size: $0.size) },
                    note: "You can restore items from the Trash with Put Back. Disk space is freed when you empty the Trash. "
                        + "Protected locations, such as Keychains, Preferences and your main folders, are refused.",
                    isWorking: explorer.isTrashing
                ) {
                    Task {
                        guard let result = await explorer.trash(entries) else { return dismiss() }
                        model.removeItems(atPaths: result.trashed.map(\.url.path))
                        report = result
                    }
                } cancel: {
                    dismiss()
                }
            }
        }
        .padding(24)
        .frame(width: 540)
    }
}

struct TrashLine: Identifiable {
    let path: String
    let size: Int64
    var id: String { path }
}

struct TrashFailureLine: Identifiable {
    let path: String
    let reason: String
    var id: String { path }
}

private struct TrashConfirmation: View {
    let lines: [TrashLine]
    let note: String
    let isWorking: Bool
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        let total = lines.reduce(Int64(0)) { $0 + $1.size }
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "trash")
                    .font(.largeTitle)
                    .foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Move \(lines.count) item\(lines.count == 1 ? "" : "s") to the Trash?")
                        .font(.title3.bold())
                    Text("\(total.formattedBytes) selected")
                        .foregroundStyle(.secondary)
                }
            }
            Text(note)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            List(lines) { line in
                HStack {
                    Text(line.path).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(line.size.formattedBytes).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .listStyle(.bordered)
            .frame(height: 200)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button(role: .destructive, action: confirm) {
                    if isWorking {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Move to Trash")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(lines.isEmpty || isWorking)
            }
        }
    }
}

struct TrashSummaryView: View {
    let count: Int
    let bytes: Int64
    let failures: [TrashFailureLine]
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(failures.isEmpty ? .green : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Moved \(count) item\(count == 1 ? "" : "s") to the Trash")
                        .font(.title3.bold())
                    Text("\(bytes.formattedBytes) will be freed when you empty the Trash.")
                        .foregroundStyle(.secondary)
                }
            }
            if !failures.isEmpty {
                Text("\(failures.count) item\(failures.count == 1 ? "" : "s") could not be moved:")
                    .font(.callout.weight(.semibold))
                List(failures) { failure in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(failure.path).lineLimit(1).truncationMode(.middle)
                        Text(failure.reason).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .listStyle(.bordered)
                .frame(height: 160)
            }
            HStack {
                Spacer()
                Button("Done", action: done)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}
