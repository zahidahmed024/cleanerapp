import CleanerCore
import SwiftUI

/// Asks for confirmation, runs the clean, then shows what happened.
struct ConfirmCleanSheet: View {
    let category: ScanCategory
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var report: CleanReport?

    var body: some View {
        Group {
            if let report {
                ReportView(report: report) { dismiss() }
            } else {
                confirmation
            }
        }
        .padding(24)
        .frame(width: 540)
    }

    private var confirmation: some View {
        let items = model.state(category).selectedItems
        let total = items.reduce(Int64(0)) { $0 + $1.size }
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "trash")
                    .font(.largeTitle)
                    .foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Move \(items.count) item\(items.count == 1 ? "" : "s") to the Trash?")
                        .font(.title3.bold())
                    Text("\(total.formattedBytes) selected")
                        .foregroundStyle(.secondary)
                }
            }
            Text(note)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            List(items) { item in
                HStack {
                    Text(item.url.tildePath).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(item.size.formattedBytes).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .listStyle(.bordered)
            .frame(height: 200)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(role: .destructive) {
                    Task { report = await model.clean(category) }
                } label: {
                    if model.isCleaning {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Move to Trash")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(items.isEmpty || model.isCleaning)
            }
        }
    }

    private var note: String {
        var text = "You can restore items from the Trash with Put Back. Disk space is freed when you empty the Trash."
        if category == .duplicates { text += " At least one copy of each file is always kept." }
        if category == .developerJunk { text += " Tools rebuild these caches when they need them." }
        return text
    }
}

private struct ReportView: View {
    let report: CleanReport
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: report.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(report.failures.isEmpty ? .green : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Moved \(report.trashed.count) item\(report.trashed.count == 1 ? "" : "s") to the Trash")
                        .font(.title3.bold())
                    Text("\(report.freedBytes.formattedBytes) will be freed when you empty the Trash.")
                        .foregroundStyle(.secondary)
                }
            }
            if !report.failures.isEmpty {
                Text("\(report.failures.count) item\(report.failures.count == 1 ? "" : "s") could not be moved:")
                    .font(.callout.weight(.semibold))
                List(report.failures) { failure in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(failure.item.url.tildePath).lineLimit(1).truncationMode(.middle)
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
