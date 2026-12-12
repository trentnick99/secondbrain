import SwiftUI
import SecondBrainCore

// MARK: - Search in Settings
//
// The index (every row with its section and extra words) is `SettingsSearch.entries` in the engine,
// so it can be tested. Each row a result scrolls to carries `.settingsAnchor` in SettingsView, and
// `SettingsSearchTests` checks every anchor in the index is placed there exactly once.

extension View {
    /// Settings search: a search field, the matching rows in place of the list while you type, and a
    /// jump to the row you pick (highlighted for a moment) or straight to its screen.
    func settingsSearch(open: @escaping (SettingsScreen) -> Void) -> some View {
        modifier(SettingsSearchModifier(open: open))
    }

    /// Marks a Settings row so a search result can scroll to it and highlight it.
    func settingsAnchor(_ anchor: SettingsAnchor) -> some View {
        modifier(SettingsAnchorModifier(anchor: anchor))
    }
}

private struct SettingsHighlightKey: EnvironmentKey {
    static let defaultValue: SettingsAnchor? = nil
}

extension EnvironmentValues {
    /// The row a search just jumped to, highlighted for a moment.
    var settingsHighlight: SettingsAnchor? {
        get { self[SettingsHighlightKey.self] }
        set { self[SettingsHighlightKey.self] = newValue }
    }
}

private struct SettingsAnchorModifier: ViewModifier {
    let anchor: SettingsAnchor
    @Environment(\.settingsHighlight) private var highlighted

    /// nil keeps the list's own row background.
    private var background: Color? {
        highlighted == anchor ? Theme.accent.opacity(0.2) : nil
    }

    func body(content: Content) -> some View {
        // The id goes outermost so the list finds the row by it when scrolling.
        content
            .listRowBackground(background)
            .id(anchor)
    }
}

private struct SettingsSearchModifier: ViewModifier {
    let open: (SettingsScreen) -> Void

    @State private var query = ""
    @State private var isSearching = false
    @State private var jump: Jump?
    @State private var highlighted: SettingsAnchor?

    /// A row to scroll to. Each pick is new, so picking the same row twice still scrolls.
    private struct Jump: Equatable {
        let anchor: SettingsAnchor
        let id = UUID()
    }

    private var isFiltering: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            // Results take the list's place while you type (a hidden list underneath stayed reachable
            // with VoiceOver), and the list comes back to scroll to the row you picked.
            Group {
                if isFiltering {
                    SettingsSearchResults(query: query, pick: pick)
                } else {
                    content
                }
            }
            .environment(\.settingsHighlight, highlighted)
            .task(id: jump) { await scroll(proxy) }
        }
        .searchable(text: $query, isPresented: $isSearching,
                    placement: .navigationBarDrawer(displayMode: .always), prompt: "Search settings")
    }

    private func pick(_ entry: SettingsSearchEntry) {
        switch entry.place {
        case .row(let anchor):
            query = ""
            isSearching = false
            jump = Jump(anchor: anchor)
        case .screen(let screen):
            open(screen)   // the search stays, so Back returns to the results
        case .elsewhere:
            break
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) async {
        guard let jump else { return }
        // The list comes back once the search closes; then scroll to the row.
        // Try a few times: on a slow phone (or iOS 26's search animation) the list may not be back yet.
        try? await Task.sleep(for: .milliseconds(450))
        for attempt in 0..<3 {
            guard !Task.isCancelled else { return }
            withAnimation { proxy.scrollTo(jump.anchor, anchor: .center) }
            if attempt == 0 { highlighted = jump.anchor }
            try? await Task.sleep(for: .milliseconds(350))
        }
        try? await Task.sleep(for: .seconds(1.6))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.4)) { highlighted = nil }
    }
}

/// What matches the search, in place of the Settings list: settings first (tap to go there), then
/// things people look for in Settings that live somewhere else, with where to find them.
private struct SettingsSearchResults: View {
    let query: String
    let pick: (SettingsSearchEntry) -> Void

    var body: some View {
        let results = SettingsSearch.results(for: query)
        if results.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            list(results)
        }
    }

    private func list(_ results: [SettingsSearchEntry]) -> some View {
        let settings = results.filter { $0.section != SettingsSearch.notInSettings }
        let elsewhere = results.filter { $0.section == SettingsSearch.notInSettings }
        return Form {
            if !settings.isEmpty {
                Section {
                    ForEach(settings) { entry in
                        resultButton(entry)
                    }
                }
            }
            if !elsewhere.isEmpty {
                Section(SettingsSearch.notInSettings) {
                    ForEach(elsewhere) { entry in
                        elsewhereRow(entry)
                    }
                }
            }
        }
    }

    private func resultButton(_ entry: SettingsSearchEntry) -> some View {
        Button { pick(entry) } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title).foregroundStyle(Color.primary)
                    Text(entry.section).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .accessibilityHint(isScreen(entry) ? "Opens it" : "Shows it in Settings")
        .accessibilityIdentifier("settingsSearchResult-\(entry.title)")
    }

    private func elsewhereRow(_ entry: SettingsSearchEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).font(.body.weight(.semibold))
            Text(note(entry)).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settingsSearchResult-\(entry.title)")
    }

    private func isScreen(_ entry: SettingsSearchEntry) -> Bool {
        if case .screen = entry.place { return true }
        return false
    }

    private func note(_ entry: SettingsSearchEntry) -> String {
        if case .elsewhere(let note) = entry.place { return note }
        return ""
    }
}

/// A screen opened straight from a search result. Recurring tasks and Share your setup open as
/// sheets from SettingsView instead.
struct SettingsScreenView: View {
    let screen: SettingsScreen
    @AppStorage(SettingsKey.userRole, store: AppGroup.defaults) private var roleJSON = ""

    var body: some View {
        switch screen {
        case .role: RoleSettingsView()
        case .starterPack: StarterPackView(area: RoleStorage.decode(roleJSON)?.primaryArea)
        case .suggestedRoutines: RoutinesView()
        case .weatherAlerts: WeatherSettingsView()
        case .recurringTasks, .shareSetup: EmptyView()
        }
    }
}
