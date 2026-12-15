import CleanerCore
import SwiftUI

enum SidebarItem: Hashable {
    case smartScan
    case category(ScanCategory)
}

struct ContentView: View {
    @State private var selection: SidebarItem? = .smartScan

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $selection)
        } detail: {
            switch selection ?? .smartScan {
            case .smartScan:
                DashboardView(selection: $selection)
            case .category(.duplicates):
                DuplicateGroupsView()
            case .category(let category):
                CategoryListView(category: category)
                    .id(category) // fresh sort and selection state per category
            }
        }
    }
}

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: SidebarItem?

    var body: some View {
        List(selection: $selection) {
            Label("Smart Scan", systemImage: "sparkles")
                .tag(SidebarItem.smartScan)
            Section("Cleanup") {
                ForEach(ScanCategory.allCases) { category in
                    SidebarRow(category: category, state: model.state(category))
                        .tag(SidebarItem.category(category))
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 210, ideal: 230)
    }
}

private struct SidebarRow: View {
    let category: ScanCategory
    let state: CategoryState

    var body: some View {
        HStack {
            Label {
                Text(category.title)
            } icon: {
                Image(systemName: category.systemImage)
                    .foregroundStyle(category.tint)
            }
            Spacer()
            if state.status == .scanning {
                ProgressView().controlSize(.mini)
            } else if state.status == .finished, state.totalSize > 0 {
                Text(state.totalSize.formattedBytes)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }
}
