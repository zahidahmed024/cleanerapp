import AppKit
import CleanerCore
import SwiftUI

enum SidebarItem: Hashable {
    case smartScan
    case diskSpace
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
            case .diskSpace:
                DiskSpaceView()
            case .category(let category):
                // .id gives each category fresh sort and selection state.
                if category.isGrouped {
                    GroupedItemsView(category: category).id(category)
                } else {
                    CategoryListView(category: category).id(category)
                }
            }
        }
    }
}

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(SpaceExplorer.self) private var explorer
    @Binding var selection: SidebarItem?

    var body: some View {
        List(selection: $selection) {
            Label("Smart Scan", systemImage: "sparkles")
                .tag(SidebarItem.smartScan)
            HStack {
                Label {
                    Text("Disk Space")
                } icon: {
                    Image(systemName: "internaldrive").foregroundStyle(.teal)
                }
                Spacer()
                if explorer.phase == .scanning {
                    ProgressView().controlSize(.mini)
                } else if let root = explorer.root {
                    Text(root.size.formattedBytes)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .tag(SidebarItem.diskSpace)

            Section("Cleanup") {
                ForEach(ScanCategory.allCases) { category in
                    SidebarRow(category: category, state: model.state(category))
                        .tag(SidebarItem.category(category))
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        .safeAreaInset(edge: .bottom) { VersionFooter() }
    }
}

/// App name and version, pinned to the bottom of the sidebar.
private struct VersionFooter: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text("Cleaner")
                    .font(.caption.weight(.semibold))
                Text("Version \(AppVersion.version) (\(AppVersion.build))")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .textSelection(.enabled)
        .help("Cleaner version \(AppVersion.version), build \(AppVersion.build)")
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
