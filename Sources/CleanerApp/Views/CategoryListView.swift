import CleanerCore
import SwiftUI

/// Sortable table of items for System Junk, Large & Old Files and Developer Junk.
struct CategoryListView: View {
    let category: ScanCategory
    @Environment(AppModel.self) private var model
    @State private var sortOrder = [KeyPathComparator(\CleanableItem.size, order: .reverse)]
    @State private var tableSelection = Set<CleanableItem.ID>()
    @State private var confirming = false

    var body: some View {
        let state = model.state(category)
        VStack(spacing: 0) {
            CategoryHeader(category: category, state: state, isCleaning: model.isCleaning) { confirming = true }
            Divider()
            CategoryStateView(category: category, state: state, model: model) {
                table(state.items.sorted(using: sortOrder))
            }
            SkippedFooter(skipped: state.skipped)
        }
        .navigationTitle(category.title)
        .toolbar { CategoryToolbar(category: category, model: model) }
        .sheet(isPresented: $confirming) { ConfirmCleanSheet(category: category, model: model) }
    }

    private func table(_ items: [CleanableItem]) -> some View {
        Table(items, selection: $tableSelection, sortOrder: $sortOrder) {
            TableColumn("") { item in
                SelectionCheckbox(item: item, model: model)
            }
            .width(24)

            TableColumn("Name", value: \.name) { item in
                HStack(spacing: 6) {
                    FileIcon(url: item.url).frame(width: 16, height: 16)
                    Text(item.name).lineLimit(1)
                }
                .help(item.url.path)
            }
            .width(min: 160, ideal: 240)

            TableColumn("Kind", value: \.label) { item in
                Text(item.label).foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 150)

            TableColumn("Location") { item in
                Text(item.url.deletingLastPathComponent().tildePath)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            TableColumn("Last Used", value: \.lastUsedSortKey) { item in
                Text(item.lastUsed?.formatted(date: .abbreviated, time: .omitted) ?? "—")
                    .foregroundStyle(.secondary)
            }
            .width(110)

            TableColumn("Size", value: \.size) { item in
                Text(item.size.formattedBytes).monospacedDigit()
            }
            .width(90)
        }
        .contextMenu(forSelectionType: CleanableItem.ID.self) { ids in
            Button("Reveal in Finder") { Finder.reveal(urls(ids, in: items)) }
            Divider()
            Button("Select for Cleaning") { setSelected(true, ids, in: items) }
            Button("Deselect") { setSelected(false, ids, in: items) }
        } primaryAction: { ids in
            Finder.reveal(urls(ids, in: items))
        }
    }

    private func urls(_ ids: Set<CleanableItem.ID>, in items: [CleanableItem]) -> [URL] {
        items.filter { ids.contains($0.id) }.map(\.url)
    }

    private func setSelected(_ selected: Bool, _ ids: Set<CleanableItem.ID>, in items: [CleanableItem]) {
        for item in items where ids.contains(item.id) {
            model.setSelected(selected, item: item)
        }
    }
}
