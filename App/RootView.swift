import SwiftUI
import SwiftData

/// Top-level router. A bottom bar switches between all notebooks, starred ones,
/// tags and settings (which holds Feedback and About). Opening a notebook pushes
/// the editor within the active tab's navigation stack.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settingsRecords: [AppSettings]
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.defaultValue
    @State private var tab = AppTab.notebooks

    var body: some View {
        TabView(selection: $tab) {
            ForEach(AppTab.allCases) { item in
                screen(for: item)
                    .tabItem { Label(item.title, systemImage: item.systemImage) }
                    .tag(item)
            }
        }
        .environment(\.appTab, $tab)
        .background(WindowAppearance(appearance: appearance))
        .background { settingsShortcut }
        .task {
            syncSettingsToLocalDefaults()
            // Pay PencilKit's one-time engine start-up cost now so the first
            // stroke on a freshly opened notebook isn't laggy (iPad editing only).
            if DeviceKind.isPad { PencilKitWarmUp.warmUp() }
        }
        .onChange(of: settingsRecords.map(\.updatedAt)) { _, _ in
            syncSettingsToLocalDefaults()
        }
        // Files handed in via AirDrop, "Open in LahLah Note", or the Files app.
        .onOpenURL { url in
            ExternalImport.handle(url: url, context: modelContext)
        }
        // A shared notebook link was accepted → import the downloaded copy.
        .onReceive(NotificationCenter.default.publisher(for: .notebookShareAccepted)) { note in
            if let url = note.object as? URL {
                ExternalImport.handle(url: url, context: modelContext)
            }
        }
    }

    @ViewBuilder
    private func screen(for item: AppTab) -> some View {
        switch item {
        case .notebooks: gallery(.folder)
        case .favorites: gallery(.favorites)
        case .tags: gallery(.tags)
        case .settings: SettingsView()
        }
    }

    private func gallery(_ scope: DashboardViewModel.Scope) -> some View {
        DashboardView(viewModel: DashboardViewModel(
            repository: NotebookRepository(context: modelContext), scope: scope
        ))
    }

    /// Command-comma opens Settings from any tab, as on the Mac.
    private var settingsShortcut: some View {
        Button("Settings") { tab = .settings }
            .keyboardShortcut(",", modifiers: .command)
            .opacity(0)
            .accessibilityHidden(true)
    }

    private func syncSettingsToLocalDefaults() {
        AppSettingsSync.migrateLocalDefaultsIfNeeded(records: settingsRecords, context: modelContext)
        if let settings = AppSettingsSync.current(from: settingsRecords) {
            AppSettingsSync.applyToUserDefaults(settings)
        }
    }
}
