import CleanerCore
import SwiftUI

/// Items shown in groups: identical copies (Duplicates) or the files of one deleted app (App Leftovers).
struct GroupedItemsView: View {
    let category: ScanCategory
    @Environment(AppModel.self) private var model
    @State private var confirming = false

    var body: some View {
        let state = model.state(category)
        VStack(spacing: 0) {
            CategoryHeader(category: category, state: state, isCleaning: model.isCleaning) { confirming = true }
            Divider()
            CategoryStateView(category: category, state: state, model: model) {
                List {
                    ForEach(ItemGroup.groups(from: state.items)) { group in
                        Section {
                            ForEach(group.items) { item in
                                GroupedItemRow(item: item, model: model)
                            }
                        } header: {
                            GroupHeader(category: category, group: group, model: model)
                        }
                    }
                }
            }
            SkippedFooter(skipped: state.skipped)
        }
        .navigationTitle(category.title)
        .toolbar { CategoryToolbar(category: category, model: model) }
        .sheet(isPresented: $confirming) { ConfirmCleanSheet(category: category, model: model) }
    }
}

/// Rows and headers get the model passed in; see `SelectionCheckbox` for why.
private struct GroupHeader: View {
    let category: ScanCategory
    let group: ItemGroup
    let model: AppModel

    var body: some View {
        HStack(spacing: 6) {
            if category == .duplicates {
                Text("\(group.items.count) copies · \(group.fileSize.formattedBytes) each")
                Spacer()
                Text("\(group.wastedBytes.formattedBytes) wasted").monospacedDigit()
            } else {
                Text(group.id).fontWeight(.semibold)
                Text("· \(group.items.count) item\(group.items.count == 1 ? "" : "s")")
                Spacer()
                Text(group.totalBytes.formattedBytes).monospacedDigit()
                let allSelected = group.items.allSatisfy(\.isSelected)
                Button(allSelected ? "Deselect All" : "Select All") {
                    model.setGroupSelected(!allSelected, groupID: group.id, category: category)
                }
                .buttonStyle(.link)
            }
        }
    }
}

private struct GroupedItemRow: View {
    let item: CleanableItem
    let model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            SelectionCheckbox(item: item, model: model)
            FileIcon(url: item.url).frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if item.category == .duplicates, !item.isSelected {
                Text("Kept")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.green.opacity(0.15), in: Capsule())
            }
            Text(item.size.formattedBytes)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 70, alignment: .trailing)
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

    private var detail: String {
        let location = item.url.deletingLastPathComponent().tildePath
        return item.category == .duplicates ? location : "\(item.label) · \(location)"
    }
}
