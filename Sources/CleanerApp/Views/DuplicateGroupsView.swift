import CleanerCore
import SwiftUI

/// Duplicates shown as groups of identical files. The oldest copy in each group is kept by default.
struct DuplicateGroupsView: View {
    private let category = ScanCategory.duplicates
    @Environment(AppModel.self) private var model
    @State private var confirming = false

    var body: some View {
        let state = model.state(category)
        VStack(spacing: 0) {
            CategoryHeader(category: category, state: state, isCleaning: model.isCleaning) { confirming = true }
            Divider()
            CategoryStateView(category: category, state: state) {
                List {
                    ForEach(DuplicateGroup.groups(from: state.items)) { group in
                        Section {
                            ForEach(group.items) { item in
                                DuplicateRow(item: item)
                            }
                        } header: {
                            HStack {
                                Text("\(group.items.count) copies · \(group.fileSize.formattedBytes) each")
                                Spacer()
                                Text("\(group.wastedBytes.formattedBytes) wasted")
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            SkippedFooter(skipped: state.skipped)
        }
        .navigationTitle(category.title)
        .toolbar { CategoryToolbar(category: category, model: model) }
        .sheet(isPresented: $confirming) { ConfirmCleanSheet(category: category) }
    }
}

private struct DuplicateRow: View {
    let item: CleanableItem

    var body: some View {
        HStack(spacing: 10) {
            SelectionCheckbox(item: item)
            FileIcon(url: item.url).frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).lineLimit(1)
                Text(item.url.deletingLastPathComponent().tildePath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if !item.isSelected {
                Text("Kept")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.green.opacity(0.15), in: Capsule())
            }
            Text(item.lastUsed?.formatted(date: .abbreviated, time: .omitted) ?? "—")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 90, alignment: .trailing)
            Button {
                Finder.reveal([item.url])
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Reveal in Finder")
        }
        .padding(.vertical, 2)
    }
}
