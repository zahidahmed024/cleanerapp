import CleanerCore
import Foundation
import Observation

enum ScanStatus: Equatable {
    case idle
    case scanning
    case finished
    case cancelled
    case failed(String)
}

struct CategoryState {
    var items: [CleanableItem] = []
    var skipped: [SkippedPath] = []
    var status: ScanStatus = .idle
    var progress: ScanProgress?
    /// Safety rules of the scanner that produced `items`. The cleaner uses them.
    var pathGuard: PathGuard?

    var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedItems: [CleanableItem] { items.filter(\.isSelected) }
    var selectedSize: Int64 { selectedItems.reduce(0) { $0 + $1.size } }
}

@MainActor
@Observable
final class AppModel {
    private(set) var states: [ScanCategory: CategoryState]
    var settings: ScanSettings
    private(set) var isCleaning = false

    @ObservationIgnored private var scanTasks: [ScanCategory: Task<Void, Never>] = [:]
    /// Identifies the latest scan per category, so a cancelled older scan cannot overwrite a newer one.
    @ObservationIgnored private var scanTokens: [ScanCategory: UUID] = [:]
    @ObservationIgnored let home: URL
    private static let settingsKey = "scanSettings.v1"

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
        self.states = Dictionary(uniqueKeysWithValues: ScanCategory.allCases.map { ($0, CategoryState()) })
        if let data = UserDefaults.standard.data(forKey: Self.settingsKey),
           let saved = try? JSONDecoder().decode(ScanSettings.self, from: data) {
            self.settings = saved
        } else {
            self.settings = .defaults(home: home)
        }
    }

    // MARK: - Derived state

    func state(_ category: ScanCategory) -> CategoryState {
        states[category] ?? CategoryState()
    }

    var isScanning: Bool { states.values.contains { $0.status == .scanning } }
    var hasResults: Bool { states.values.contains { $0.status == .finished } }
    var totalFound: Int64 { uniqueSize { _ in true } }
    var totalSelected: Int64 { uniqueSize(\.isSelected) }

    /// Sums sizes across categories, counting a path once even if two categories list it
    /// (an app's leftover cache is also System Junk; a large file can also be a duplicate).
    private func uniqueSize(_ include: (CleanableItem) -> Bool) -> Int64 {
        var seen = Set<String>()
        var total: Int64 = 0
        for state in states.values {
            for item in state.items where include(item) && seen.insert(item.id).inserted {
                total += item.size
            }
        }
        return total
    }

    // MARK: - Scanning

    func scanAll() {
        for category in ScanCategory.allCases {
            scan(category)
        }
    }

    func scan(_ category: ScanCategory) {
        scanTasks[category]?.cancel()
        let scanner = settings.scanner(for: category, home: home)
        let token = UUID()
        scanTokens[category] = token
        states[category] = CategoryState(status: .scanning, pathGuard: scanner.pathGuard)

        let progress: ProgressHandler = { [weak self] update in
            Task { @MainActor in self?.apply(update, token: token) }
        }
        // Scanners are nonisolated async functions, so the work runs off the main thread.
        scanTasks[category] = Task { [weak self] in
            do {
                let result = try await scanner.scan(progress: progress)
                self?.finish(category, token: token, result: result, status: .finished)
            } catch is CancellationError {
                self?.finish(category, token: token, result: nil, status: .cancelled)
            } catch {
                self?.finish(category, token: token, result: nil, status: .failed(error.localizedDescription))
            }
        }
    }

    func cancel(_ category: ScanCategory) {
        scanTasks[category]?.cancel()
    }

    func cancelAll() {
        scanTasks.values.forEach { $0.cancel() }
    }

    private func apply(_ progress: ScanProgress, token: UUID) {
        guard scanTokens[progress.category] == token, states[progress.category]?.status == .scanning else { return }
        states[progress.category]?.progress = progress
    }

    private func finish(_ category: ScanCategory, token: UUID, result: ScanResult?, status: ScanStatus) {
        guard scanTokens[category] == token else { return }
        scanTasks[category] = nil
        var state = states[category] ?? CategoryState()
        state.status = status
        state.progress = nil
        if let result {
            state.items = result.items
            state.skipped = result.skipped
        }
        states[category] = state
    }

    // MARK: - Selection

    func setSelected(_ selected: Bool, item: CleanableItem) {
        guard var state = states[item.category],
              let index = state.items.firstIndex(where: { $0.id == item.id }) else { return }
        // Never let the user select every copy of a duplicate: one copy must stay.
        if selected, item.category == .duplicates, let group = item.groupID {
            let keptCopies = state.items.filter { $0.groupID == group && !$0.isSelected }
            guard keptCopies.count > 1 else { return }
        }
        state.items[index].isSelected = selected
        states[item.category] = state
    }

    func isLastKeptCopy(_ item: CleanableItem) -> Bool {
        guard item.category == .duplicates, let group = item.groupID, !item.isSelected else { return false }
        return state(item.category).items.filter { $0.groupID == group && !$0.isSelected }.count <= 1
    }

    /// Select or clear everything. For duplicates, "select all" keeps the oldest copy in each group.
    func selectAll(_ category: ScanCategory, _ selected: Bool) {
        guard var state = states[category] else { return }
        var keptGroups = Set<String>()
        for index in state.items.indices {
            if selected, category == .duplicates, let group = state.items[index].groupID,
               keptGroups.insert(group).inserted {
                state.items[index].isSelected = false
            } else {
                state.items[index].isSelected = selected
            }
        }
        states[category] = state
    }

    /// Select or clear one group, for example every leftover of one deleted app. Not for duplicates.
    func setGroupSelected(_ selected: Bool, groupID: String, category: ScanCategory) {
        guard category != .duplicates, var state = states[category] else { return }
        for index in state.items.indices where state.items[index].groupID == groupID {
            state.items[index].isSelected = selected
        }
        states[category] = state
    }

    // MARK: - Cleaning

    /// Moves the selected items of one category to the Trash and drops them from every list.
    func clean(_ category: ScanCategory) async -> CleanReport? {
        guard let state = states[category], let pathGuard = state.pathGuard else { return nil }
        let items = state.selectedItems
        guard !items.isEmpty, !isCleaning else { return nil }

        isCleaning = true
        defer { isCleaning = false }
        let cleaner = Cleaner(guards: [category: pathGuard], logURL: Cleaner.defaultLogURL(home: home))
        let report = await Task.detached(priority: .userInitiated) { cleaner.clean(items) }.value

        removeItems(atPaths: report.trashed.map(\.url.path))
        return report
    }

    /// Drops trashed paths, and anything inside them, from every category list.
    /// The same file can appear in two categories, and the Disk Space view trashes items too.
    func removeItems(atPaths paths: [String]) {
        guard !paths.isEmpty else { return }
        for category in ScanCategory.allCases {
            states[category]?.items.removeAll { item in
                paths.contains { item.url.path == $0 || item.url.path.hasPrefix($0 + "/") }
            }
        }
    }

    // MARK: - Settings

    func saveSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: Self.settingsKey)
    }

    func resetSettings() {
        settings = .defaults(home: home)
        saveSettings()
    }
}
