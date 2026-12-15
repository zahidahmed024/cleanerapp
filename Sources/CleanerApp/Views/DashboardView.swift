import CleanerCore
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: SidebarItem?

    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                header
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                    ForEach(ScanCategory.allCases) { category in
                        CategoryCard(category: category, state: model.state(category)) {
                            selection = .category(category)
                        }
                    }
                }
                Text("Cleaning moves items to the Trash. Disk space is freed when you empty the Trash.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(32)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Smart Scan")
        .toolbar {
            ToolbarItem {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 96, height: 96)
                Image(systemName: "sparkles")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .symbolEffect(.pulse, isActive: model.isScanning)
            }
            Text(headline)
                .font(.system(size: 28, weight: .bold))
                .contentTransition(.numericText())
            Text(subtitle)
                .foregroundStyle(.secondary)
            if model.isScanning {
                Button("Stop Scan") { model.cancelAll() }
                    .controlSize(.large)
            } else {
                Button {
                    model.scanAll()
                } label: {
                    Text(model.hasResults ? "Scan Again" : "Start Scan")
                        .frame(minWidth: 140)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
        .animation(.default, value: model.totalFound)
    }

    private var headline: String {
        if model.isScanning { return "Scanning… \(model.totalFound.formattedBytes) found" }
        if model.hasResults { return "\(model.totalFound.formattedBytes) can be cleaned" }
        return "Free up space on your Mac"
    }

    private var subtitle: String {
        if model.isScanning { return "Nothing is removed until you review and confirm." }
        if model.hasResults { return "\(model.totalSelected.formattedBytes) selected. Open a category to review it." }
        return "Scan for caches, large files, duplicates and developer junk."
    }
}

private struct CategoryCard: View {
    let category: ScanCategory
    let state: CategoryState
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: category.systemImage)
                        .font(.title2)
                        .foregroundStyle(category.tint)
                        .frame(width: 30)
                    Text(category.title)
                        .font(.headline)
                    Spacer()
                    if state.status == .finished {
                        Text(state.totalSize.formattedBytes)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                    }
                }
                Text(category.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                statusLine
                    .font(.caption)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08)))
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var statusLine: some View {
        switch state.status {
        case .idle:
            Text("Not scanned yet").foregroundStyle(.secondary)
        case .scanning:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("\(state.progress?.filesSeen ?? 0) files checked")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        case .finished:
            Text("\(state.items.count) items · \(state.selectedSize.formattedBytes) selected")
                .foregroundStyle(.secondary)
        case .cancelled:
            Text("Scan stopped").foregroundStyle(.secondary)
        case .failed(let message):
            Text(message).foregroundStyle(.red).lineLimit(2)
        }
    }
}
