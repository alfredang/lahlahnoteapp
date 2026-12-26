import SwiftUI
import SwiftData

/// Settings tab: theme, notebook options and drawing defaults, plus Feedback and About.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settingsRecords: [AppSettings]
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.defaultValue
    @AppStorage(NotebookSort.storageKey) private var sort = NotebookSort.defaultValue
    @State private var sync = CloudSyncMonitor.shared
    private let defaultPatterns: [PaperPattern] = [.blank, .grid, .lined]

    private var settings: AppSettings {
        if let settings = AppSettingsSync.current(from: settingsRecords) {
            return settings
        }
        return AppSettingsSync.createDefault(in: modelContext)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Appearance") {
                        Picker("Theme", selection: $appearance) {
                            ForEach(AppAppearance.allCases) { choice in
                                Text(choice.title).tag(choice)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text("System follows your device. Your pages keep their own paper color.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Section("Notebooks") {
                        Picker("Sort by", selection: $sort) {
                            ForEach(NotebookSort.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Button(action: syncNow) {
                            LabeledContent {
                                if sync.isSyncing { ProgressView() }
                            } label: {
                                Text("Sync with iCloud")
                                Text(syncStatus).foregroundStyle(Brand.muted)
                            }
                        }
                        .disabled(sync.isSyncing)
                    }
                    Section("Apple Pencil") {
                        Toggle("Allow finger drawing", isOn: settingBinding(\.allowsFingerDrawing))
                        Text("When off, fingers pan and zoom while Apple Pencil draws.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Picker("Double-tap Pencil", selection: settingBinding(\.pencilDoubleTapActionRaw)) {
                            ForEach(PencilDoubleTapAction.allCases) { action in
                                Text(action.title).tag(action.rawValue)
                            }
                        }
                        Text("Choose what a double-tap (or squeeze) on your Apple Pencil does.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Section("Defaults") {
                        Picker("Default pen width", selection: settingBinding(\.defaultPenWidth)) {
                            ForEach(ToolDefaults.penSizes, id: \.self) { size in
                                Text("\(Int(size)) px").tag(Double(size))
                            }
                        }
                        Picker("Default eraser size", selection: settingBinding(\.defaultEraserWidth)) {
                            ForEach(ToolDefaults.eraserSizes, id: \.self) { size in
                                Text("\(Int(size)) px").tag(Double(size))
                            }
                        }
                        Toggle("Show page numbers", isOn: settingBinding(\.showPageNumbers))
                        Toggle("Show date and time stamp", isOn: settingBinding(\.showDateTimeStamp))
                    }
                    Section("Default Template") {
                        Text("Applied to new notebooks. Existing notebooks keep their template.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Picker("Mode", selection: settingBinding(\.defaultPaperLayoutRaw)) {
                            ForEach(PaperLayout.allCases) { layout in
                                Text(layout.displayName).tag(layout.rawValue)
                            }
                        }
                        Picker("Surface", selection: settingBinding(\.defaultPaperSurfaceRaw)) {
                            ForEach(PaperSurface.allCases) { surface in
                                Text(surface.displayName).tag(surface.rawValue)
                            }
                        }
                        Picker("Pattern", selection: settingBinding(\.defaultPaperPatternRaw)) {
                            ForEach(defaultPatterns) { pattern in
                                Text(pattern.displayName).tag(pattern.rawValue)
                            }
                        }
                    }
                    Section("Help") {
                        NavigationLink { FeedbackView() } label: {
                            Label("Feedback", systemImage: "bubble.left.and.bubble.right")
                        }
                        NavigationLink { AboutView() } label: {
                            LabeledContent {
                                Text(appVersion)
                            } label: {
                                Label("About", systemImage: "info.circle")
                            }
                        }
                    }
                }
                .listRowBackground(Brand.card)
            }
            .brandBackground()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .tabRootBar()
            .task { sync.refreshAccountStatus() }
        }
    }

    private var syncStatus: String {
        if sync.iCloudUnavailable { return "Sign in to iCloud on this device to sync your notebooks." }
        if sync.isSyncing { return "Syncing…" }
        if let error = sync.lastErrorMessage { return "Last sync failed: \(error)" }
        if let date = sync.lastImportDate { return "Up to date, \(date.formatted(date: .omitted, time: .shortened))" }
        return "Your notebooks sync automatically."
    }

    /// Saves anything pending, which starts an upload, and checks the account again.
    private func syncNow() {
        try? modelContext.save()
        sync.refreshAccountStatus()
    }

    private func settingBinding<Value>(_ keyPath: ReferenceWritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { newValue in
                let settings = settings
                settings[keyPath: keyPath] = newValue
                settings.touch()
                try? modelContext.save()
                AppSettingsSync.applyToUserDefaults(settings)
            }
        )
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }
}
