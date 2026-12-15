import CleanerCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Large & Old Files") {
                Picker("Minimum size", selection: $model.settings.largeFileMinimumMB) {
                    ForEach([100, 250, 500, 1_000, 2_000, 5_000], id: \.self) { megabytes in
                        Text((Int64(megabytes) * 1_000_000).formattedBytes).tag(megabytes)
                    }
                }
                Picker("Not used for", selection: $model.settings.largeFileMinimumAgeMonths) {
                    Text("Any time").tag(0)
                    Text("3 months").tag(3)
                    Text("6 months").tag(6)
                    Text("1 year").tag(12)
                    Text("2 years").tag(24)
                }
            }

            Section("Duplicates") {
                Picker("Ignore files smaller than", selection: $model.settings.duplicateMinimumKB) {
                    ForEach([1, 100, 1_000, 10_000], id: \.self) { kilobytes in
                        Text((Int64(kilobytes) * 1_000).formattedBytes).tag(kilobytes)
                    }
                }
                FolderListEditor(title: "Folders to search", paths: $model.settings.duplicateFolders)
            }

            Section("Developer Junk") {
                FolderListEditor(title: "Project folders searched for node_modules", paths: $model.settings.projectFolders)
            }

            Section {
                Button("Restore Defaults") { model.resetSettings() }
            } footer: {
                Text("Changes apply to the next scan.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 580)
        .onChange(of: model.settings) { model.saveSettings() }
    }
}

private struct FolderListEditor: View {
    let title: String
    @Binding var paths: [String]
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            if paths.isEmpty {
                Text("No folders").foregroundStyle(.secondary)
            }
            ForEach(paths, id: \.self) { path in
                HStack {
                    Image(systemName: "folder").foregroundStyle(.secondary)
                    Text(URL(fileURLWithPath: path).tildePath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button {
                        paths.removeAll { $0 == path }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove folder")
                }
            }
            Button("Add Folder…") { importing = true }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            for url in urls where !paths.contains(url.path) {
                paths.append(url.path)
            }
        }
    }
}
