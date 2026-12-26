import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Navigation route values for the dashboard stack.
enum DashboardRoute: Hashable {
    case editor(Notebook)
    case folder(Notebook)
}

/// A grid of notebooks with search. Used for the Notebooks, Favorites and Tags tabs,
/// and for sub-notebook folders. The tabs have no navigation bar: search, Import and
/// New sit in a row above the grid, and everything else is in the Settings tab.
struct DashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    /// Live CloudKit sync status (drives the auto-refresh).
    @State private var sync = CloudSyncMonitor.shared
    @State private var viewModel: DashboardViewModel
    @State private var ownPath = NavigationPath()
    /// Set for a folder, which is pushed onto the stack of the tab it was opened from.
    private let tabPath: Binding<NavigationPath>?
    private var path: Binding<NavigationPath> { tabPath ?? $ownPath }
    @AppStorage(NotebookSort.storageKey) private var sort = NotebookSort.defaultValue
    @FocusState private var isSearching: Bool
    @State private var showingNewNotebook = false
    @State private var newNotebookName = ""
    @State private var notebookToOpenAfterCreate: Notebook?
    /// Pending deletion awaiting confirmation.
    @State private var pendingDelete: Notebook?
    /// Notebook archive to share via the export sheet.
    @State private var shareItem: ExportRequest?
    /// `.notebook` archive importer.
    @State private var showingImporter = false
    /// PDF importer (PDF / GoodNotes / Notability / Apple Notes migration).
    @State private var showingPDFImporter = false
    /// Notebook whose tags are being edited.
    @State private var taggingNotebook: Notebook?
    /// Notebook being shared as an iCloud copy-link.
    @State private var shareLinkNotebook: Notebook?
    /// Transient banner shown when the user pulls down to sync.
    @State private var syncFeedback: SyncFeedback?

    /// Status shown in the sync toast.
    enum SyncFeedback: Equatable {
        case syncing
        case updated
        case failed(String)
    }

    /// The folder's name; nil on a tab, which the bottom bar already names.
    private let folderTitle: String?

    init(viewModel: DashboardViewModel) {
        _viewModel = State(initialValue: viewModel)
        tabPath = nil
        folderTitle = nil
    }

    init(viewModel: DashboardViewModel, folderTitle: String, path: Binding<NavigationPath>) {
        _viewModel = State(initialValue: viewModel)
        tabPath = path
        self.folderTitle = folderTitle
    }

    @Environment(\.horizontalSizeClass) private var hSizeClass
    @Environment(\.verticalSizeClass) private var vSizeClass

    /// iPhone held upright: always two columns. Everything else fits as many as it can.
    private var isPhonePortrait: Bool { hSizeClass == .compact && vSizeClass == .regular }

    private var columns: [GridItem] {
        isPhonePortrait
            ? Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 2)
            : [GridItem(.adaptive(minimum: 200, maximum: 260), spacing: 20, alignment: .top)]
    }

    var body: some View {
        if let folderTitle {
            content
                .navigationTitle(folderTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .tabBar)
        } else {
            NavigationStack(path: $ownPath) {
                content
                    .toolbar(.hidden, for: .navigationBar)
                    // Hide the tab bar the moment we navigate into a notebook/folder
                    // (in sync with the push) so it doesn't flash then vanish; the
                    // editor also pins it hidden, keeping it gone for the whole stack.
                    .toolbar(ownPath.isEmpty ? .automatic : .hidden, for: .tabBar)
                    .tabRootBar(isHidden: isSearching)
                    .navigationDestination(for: DashboardRoute.self) { route in
                        switch route {
                        case .editor(let notebook):
                            NotebookView(notebook: notebook)
                        case .folder(let notebook):
                            SubNotebookView(parent: notebook, path: $ownPath)
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        ScrollView {
            if viewModel.filteredNotebooks.isEmpty {
                emptyState
            } else {
                LazyVGrid(columns: columns, spacing: isPhonePortrait ? 14 : 24) {
                    ForEach(viewModel.filteredNotebooks) { notebook in
                        NotebookCard(
                            notebook: notebook,
                            onOpen: { path.wrappedValue.append(DashboardRoute.editor(notebook)) },
                            onOpenFolder: { path.wrappedValue.append(DashboardRoute.folder(notebook)) },
                            onRename: { viewModel.rename(notebook, to: $0) },
                            onDuplicate: { viewModel.duplicate(notebook) },
                            onDelete: { pendingDelete = notebook },
                            onAddSubNotebook: {
                                if let child = viewModel.createSubNotebook(title: "Untitled Notebook", under: notebook) {
                                    path.wrappedValue.append(DashboardRoute.editor(child))
                                }
                            },
                            onShare: { shareItem = .notebookArchive(notebook) },
                            onShareLink: { shareLinkNotebook = notebook },
                            onEditTags: { taggingNotebook = notebook },
                            onToggleFavorite: { viewModel.toggleFavorite(notebook) }
                        )
                    }
                }
                .padding(isPhonePortrait ? 16 : 24)
            }
        }
        .brandBackground()
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await runSync() }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        // Another tab may have changed the notebooks or the sort order.
        .onAppear { viewModel.sort = sort }
        .overlay(alignment: .bottom) { syncToast }
        .animation(.spring(duration: 0.3), value: syncFeedback)
        .task {
            sync.refreshAccountStatus()
            viewModel.restoreFromCloudIfNeeded()
        }
        // A remote import finished → surface the newly synced notebooks.
        .onChange(of: sync.lastImportDate) { _, _ in viewModel.reload() }
        // Returning to the app triggers CloudKit's foreground fetch; refresh too.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                sync.refreshAccountStatus()
                viewModel.reload()
                viewModel.restoreFromCloudIfNeeded()
            }
        }
        .onChange(of: showingNewNotebook) { _, isShowing in
            guard !isShowing, let notebook = notebookToOpenAfterCreate else { return }
            notebookToOpenAfterCreate = nil
            path.wrappedValue.append(DashboardRoute.editor(notebook))
        }
        // A sheet (not an .alert) so a long name can't push the Create button
        // behind the keyboard — Create lives in the nav bar and is always reachable.
        .sheet(isPresented: $showingNewNotebook) {
            NewNotebookSheet(name: $newNotebookName) {
                if let notebook = viewModel.createNotebook(title: newNotebookName) {
                    notebookToOpenAfterCreate = notebook
                }
                newNotebookName = ""
                showingNewNotebook = false
            } onCancel: {
                newNotebookName = ""
                showingNewNotebook = false
            }
        }
        .alert(
            "Delete \(pendingDelete?.title ?? "")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let nb = pendingDelete { viewModel.delete(nb) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("This permanently deletes the notebook and all of its pages and sub-notebooks.")
        }
        .sheet(item: $shareItem) { request in
            ExportSheet(request: request)
        }
        .sheet(item: $taggingNotebook) { nb in
            TagEditorView(title: nb.title, currentTags: nb.tags, suggestions: viewModel.allTags) {
                viewModel.setTags($0, on: nb)
            }
        }
        .sheet(item: $shareLinkNotebook) { nb in
            ShareLinkSheet(notebook: nb)
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [NotebookArchiveService.contentType]
        ) { result in
            if case .success(let url) = result {
                viewModel.importArchive(from: url, into: modelContext)
            }
        }
        .fileImporter(
            isPresented: $showingPDFImporter,
            allowedContentTypes: [.pdf]
        ) { result in
            if case .success(let url) = result {
                viewModel.importPDF(from: url)
            }
        }
        // A file imported elsewhere (AirDrop / Open in LahLah Note) → refresh the list.
        .onReceive(NotificationCenter.default.publisher(for: .externalNotebookImported)) { _ in
            viewModel.reload()
        }
    }

    /// Runs a manual iCloud sync and shows a transient status banner: a spinner
    /// while it works, then "Notebooks updated" (or an error). The on-device
    /// CloudKit fetch is asynchronous, so we give it a short window before
    /// re-reading and reporting the result.
    private func runSync() async {
        guard syncFeedback != .syncing else { return }
        syncFeedback = .syncing
        viewModel.syncNow()                 // push local changes + refresh now
        try? await Task.sleep(for: .seconds(2))   // let CloudKit import land
        viewModel.reload()
        if let error = sync.lastErrorMessage {
            syncFeedback = .failed(error)
        } else {
            syncFeedback = .updated
        }
        Task {
            try? await Task.sleep(for: .seconds(2))
            if syncFeedback != .syncing { syncFeedback = nil }
        }
    }

    @ViewBuilder
    private var syncToast: some View {
        if let syncFeedback {
            HStack(spacing: 8) {
                switch syncFeedback {
                case .syncing:
                    ProgressView()
                    Text("Syncing with iCloud…")
                case .updated:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Notebooks updated")
                case .failed(let message):
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("Sync failed: \(message)").lineLimit(2)
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 6, y: 2)
            .padding(.bottom, 24)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// Importing and creating are iPad-only (iPhone & Mac are view-only).
    private var canCreate: Bool { DeviceKind.isPad && viewModel.scope == .folder }

    /// Search, Import and New, then the tags in the Tags tab. Stays put while the grid scrolls.
    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                searchField
                if canCreate {
                    importMenu
                    newNotebookButton
                }
            }
            .padding(.horizontal, isPhonePortrait ? 16 : 24)
            if viewModel.scope == .tags, !viewModel.tagCounts.isEmpty { tagRow }
        }
        .padding(.vertical, 10)
        .background(Brand.sand)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Brand.muted)
                .accessibilityHidden(true)
            TextField(
                "Search notebooks",
                text: $viewModel.searchText,
                prompt: Text("Search notebooks & handwriting").foregroundStyle(Brand.muted)
            )
            .focused($isSearching)
            .submitLabel(.search)
            .autocorrectionDisabled()
            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Brand.muted)
                        .frame(width: 32, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .brandCard()
    }

    private var importMenu: some View {
        Menu {
            Section("Migrate from another app") {
                Button { showingPDFImporter = true } label: {
                    Label("GoodNotes (PDF)…", systemImage: "doc.richtext")
                }
                Button { showingPDFImporter = true } label: {
                    Label("Notability (PDF)…", systemImage: "doc.richtext")
                }
                Button { showingPDFImporter = true } label: {
                    Label("Apple Notes (PDF)…", systemImage: "doc.richtext")
                }
            }
            Section {
                Button { showingPDFImporter = true } label: {
                    Label("Import PDF…", systemImage: "doc")
                }
                Button { showingImporter = true } label: {
                    Label("Import Notebook (.notebook)…", systemImage: "books.vertical")
                }
            }
            Section {
                Label("Tip: AirDrop a PDF or .notebook to this iPad and choose LahLah Note to import.",
                      systemImage: "dot.radiowaves.left.and.right")
            }
        } label: {
            Image(systemName: "square.and.arrow.down")
                .font(.system(size: 18, weight: .medium))
                .frame(width: 46, height: 46)
                .brandCard()
        }
        .accessibilityLabel("Import")
    }

    private var newNotebookButton: some View {
        Button {
            showingNewNotebook = true
        } label: {
            Label("New", systemImage: "plus")
                .font(.headline)
                .foregroundStyle(Brand.onEmber)
                .padding(.horizontal, 16)
                .frame(height: 46)
                .background(Brand.ember, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .keyboardShortcut("n", modifiers: .command)
        .accessibilityLabel("New Notebook")
    }

    /// "All" and every tag in use, each with its number of notebooks.
    private var tagRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                tagChip("All", count: viewModel.notebooks.count, value: nil)
                ForEach(viewModel.tagCounts, id: \.tag) { item in
                    tagChip(item.tag, count: item.count, value: item.tag)
                }
            }
            .padding(.horizontal, isPhonePortrait ? 16 : 24)
        }
    }

    private func tagChip(_ title: String, count: Int, value: String?) -> some View {
        let isSelected = viewModel.selectedTag == value
        return Button {
            viewModel.selectedTag = value
        } label: {
            HStack(spacing: 6) {
                Text(title).fontWeight(.medium)
                Text(count, format: .number).opacity(0.75)
            }
            .font(.subheadline)
            .foregroundStyle(isSelected ? Brand.onEmber : Brand.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 38)
            .background(isSelected ? Brand.ember : Brand.card, in: Capsule())
            .overlay { Capsule().strokeBorder(isSelected ? .clear : Brand.hairline) }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), ^[\(count) notebook](inflect: true)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var emptyState: some View {
        Group {
            if !viewModel.searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView.search(text: viewModel.searchText)
            } else if viewModel.scope == .tags {
                ContentUnavailableView {
                    Label("No Tags", systemImage: "tag")
                } description: {
                    Text("Touch and hold a notebook, then choose Edit Tags to group it with others.")
                }
            } else if viewModel.scope == .favorites {
                ContentUnavailableView {
                    Label("No Favorites", systemImage: "star")
                } description: {
                    Text("Tap the star on a notebook to add it here for quick access.")
                }
            } else if viewModel.isRestoringFromCloud {
                VStack(spacing: 14) {
                    ProgressView()
                    ContentUnavailableView {
                        Label("Syncing Notebooks", systemImage: "icloud.and.arrow.down")
                    } description: {
                        Text("Restoring your notebooks from iCloud.")
                    }
                }
            } else if sync.iCloudUnavailable {
                ContentUnavailableView {
                    Label("Sign in to iCloud", systemImage: "icloud.slash")
                } description: {
                    Text("Your notebooks sync through iCloud. Sign in to iCloud in Settings to restore and back them up.")
                } actions: {
                    if DeviceKind.isPad {
                        Button("Create Notebook") { showingNewNotebook = true }
                            .buttonStyle(EmberButtonStyle())
                    }
                }
            } else {
                ContentUnavailableView {
                    Label("No Notebooks", systemImage: "book.closed")
                } description: {
                    Text(DeviceKind.isPad
                         ? "Create your first notebook to start taking notes."
                         : "Create notebooks on your iPad — they'll appear here once iCloud syncs.")
                } actions: {
                    HStack {
                        Button("Sync with iCloud") { Task { await runSync() } }
                            .buttonStyle(EmberButtonStyle())
                        if DeviceKind.isPad {
                            Button("Create Notebook") { showingNewNotebook = true }
                        }
                    }
                }
            }
        }
        .padding(.top, 80)
    }
}

/// Sheet for naming a new notebook. Replaces the old `.alert` TextField, whose
/// Create button could slide behind the keyboard with longer names. Here Create
/// sits in the navigation bar and is always tappable.
private struct NewNotebookSheet: View {
    @Binding var name: String
    let onCreate: () -> Void
    let onCancel: () -> Void
    @FocusState private var focused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    TextField("Notebook name", text: $name)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { if !trimmed.isEmpty { onCreate() } }
                }
                .listRowBackground(Brand.card)
            }
            .brandBackground()
            .navigationTitle("New Notebook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onCancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { onCreate() }
                        .disabled(trimmed.isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }
}

/// A nested dashboard scoped to one notebook's sub-notebooks.
struct SubNotebookView: View {
    @Environment(\.modelContext) private var modelContext
    let parent: Notebook
    @Binding var path: NavigationPath

    var body: some View {
        DashboardView(
            viewModel: DashboardViewModel(
                repository: NotebookRepository(context: modelContext),
                parent: parent
            ),
            folderTitle: parent.title,
            path: $path
        )
    }
}
