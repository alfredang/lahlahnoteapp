# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

LahLah Note — a native **iPad-only** (iPadOS 18+) note-taking app for Apple Pencil. SwiftUI + PencilKit + PDFKit, SwiftData persistence, Swift 6 with **complete strict concurrency** and `@MainActor` isolation throughout. MVVM + Repository pattern.

**Renamed from NotePad to LahLah Note** (1.7, 25 Dec 2026): only what people see changed. Keep the bundle
ID `com.tertiaryinfotech.notepadapp`, the iCloud container `iCloud.com.tertiaryinfotech.notepadapp`, the
`.notebook` file type and the Xcode target name `NotePadApp`: changing any of them cuts people off from
their notes. The app icon is the LahLah family icon, drawn with `swift scripts/icon/make_icon.swift`, which
also writes the Android launcher and Google Play art; edit the script, not the PNGs. The Android app is in
`../../Android/lahlahnoteapp`.

**Pushing to `main` builds and submits a release** (`.github/workflows/ios-release.yml`) unless the commit
message contains `[skip ci]`. Use it when the version was already submitted from this Mac.

## Build & run

The `.xcodeproj` is **generated** from `project.yml` via [XcodeGen](https://github.com/yonsm/XcodeGen) and is **not** the source of truth — never hand-edit the `.xcodeproj`. After changing `project.yml`, target sources, settings, entitlements, or Info.plist wiring, regenerate:

```bash
xcodegen generate            # brew install xcodegen (once)
```

Command-line build (what CI runs — generic device, signing off):

```bash
xcodebuild -project NotePadApp.xcodeproj -scheme NotePadApp \
  -destination 'generic/platform=iOS' -configuration Debug \
  CODE_SIGNING_ALLOWED=NO build
```

Build + run on a booted simulator (iPad — `TARGETED_DEVICE_FAMILY` is iPad-only):

```bash
xcodebuild -project NotePadApp.xcodeproj -scheme NotePadApp -configuration Debug \
  -destination 'id=<SIMULATOR_UDID>' -derivedDataPath /tmp/dd build
xcrun simctl install <UDID> /tmp/dd/Build/Products/Debug-iphonesimulator/NotePadApp.app
xcrun simctl launch <UDID> com.tertiaryinfotech.notepadapp
```

Do not pass `CODE_SIGNING_ALLOWED=NO` for a simulator build you want to run: without the iCloud entitlement
CloudKit ends the app at launch.

**Installing on a real iPad or iPhone that holds notes:** never install the plain Debug build. It uses the
Development iCloud environment, and CloudKit clears the local notes when its account or environment does not
match. Build Release with signing off, then sign it with the "LahLah Note Dev" profile and
`App/NotePadApp.DeviceTest.entitlements` (git-ignored; Production iCloud). Back up first with
`xcrun devicectl device copy from --domain-type appDataContainer`.

**App Store build from this Mac:** `ExportOptions.plist` belongs to CI; do not change it. Locally, archive with
`CODE_SIGNING_ALLOWED=NO`, ad-hoc sign the archived app with Production iCloud and push entitlements, then export
with the "LahLah Note App Store" profile, the distribution certificate by SHA-1 and
`iCloudContainerEnvironment` = `Production` (see the `asc-api-submit` skill). Check the exported app says Production.

There is **no test target** (`testTargets: []`). CI (`.github/workflows/build.yml`) only compiles for the iOS Simulator on every push/PR to `main`.

## Persistence & iCloud sync

- Three SwiftData `@Model`s: `Notebook` (self-referential parent/children nesting), `Page`, and `AudioNote` (voice memos). The single `ModelContainer` is created in [App/NotePadApp.swift](App/NotePadApp.swift) and injected via `.modelContainer`; register every new model in its `Schema([...])`.
- The store is **CloudKit-backed** (`cloudKitDatabase: .private("iCloud.com.tertiaryinfotech.notepadapp")`) — notebooks and pages auto-sync to the user's private iCloud DB. This imposes hard schema rules that are easy to break: **no `@Attribute(.unique)`**, every attribute must have a default value, and **every relationship must be optional** (that's why `Notebook.pages` / `Notebook.children` are `[Page]?` / `[Notebook]?`). Violating any of these makes the container fail to load and the app `fatalError`s at launch. Read array relationships through the non-optional `orderedPages` / `orderedChildren` accessors rather than touching the optionals directly.
- **Before shipping a new synced field or model, deploy it to CloudKit Production** (CloudKit Console: complete the
  Development schema, then Deploy Schema Changes). One missing field makes CloudKit reject every upload and stops
  imports too: this kept sync broken until 26 Dec 2026. A `String`, `Data` or array attribute also needs its
  `CD_<name>_ckAsset` field. Development only learns a field once a device uploads a value for it, so import the
  complete schema instead of relying on that. Production additions cannot be undone.
- CloudKit requires the iCloud entitlements in [App/NotePadApp.entitlements](App/NotePadApp.entitlements) and the `remote-notification` background mode in `Info.plist`; signing is Automatic (team selected in Xcode).

## Architecture

```
SwiftUI Views ─> ViewModels (@Observable) ─> Repositories ─> SwiftData ─> CloudKit
                      ├─> AutoSaveService (debounced persistence)
                      └─> ExportService (PNG / JPG / PDF)
```

- **DI is constructor-based, rooted at [App/RootView.swift](App/RootView.swift)**: it reads `modelContext` from the environment and hands a `NotebookRepository` to `DashboardViewModel`. Repositories ([Services/Repositories.swift](Services/Repositories.swift)) wrap `ModelContext` behind `NotebookRepositoryProtocol` / `PageRepositoryProtocol` and are the **only** place that calls `context.save()`. All repo methods use Swift typed throws (`throws(StorageError)`).
- **Page ordering** is an explicit `pageIndex` field, re-indexed on every insert/delete/move/duplicate (see `PageRepository.reindex`). `sortIndex` plays the same role for sibling notebooks.

### The editor (the subtle part)

The editor stacks two independent layers per page and resolves a three-way gesture conflict (draw vs. pan vs. zoom):

- A single outer zoom/pan `UIScrollView` ([PencilKit/CanvasContainerView](PencilKit/)) owns pan & zoom and hosts a vertical stack of `PageContainerView`s. Each page's `PKCanvasView` has its **internal scrolling disabled** and `drawingPolicy = .pencilOnly`, so the Pencil draws while fingers pan/zoom. Finger-drawing is an opt-in toggle (`.anyInput`).
- **Layer 1 — handwriting**: `PKCanvasView`, serialized to `Page.drawingData` (`PKDrawing.dataRepresentation()`).
- **Layer 2 — vector overlay**: `ShapeOverlayView` renders shapes + flowchart connectors from `[CanvasItem]` (JSON-encoded into `Page.shapesData`; access via the `Page.items` computed property). `CanvasItem`/`ShapeKind` ([Models/Shape.swift](Models/Shape.swift)) is a plain `Codable` model — **not** SwiftData. Shapes use `frame`; line-like items use `start`/`end`; flowchart connectors bind to node ids and re-route when a node moves. Colors are stored as `RGBAColor` (SwiftUI/UIColor aren't `Codable`).
- **`EditorViewModel`** holds tool-palette state and resolves the active `PKTool` via its `pkTool`/`drawingPolicy` computed properties. **`CanvasController`** ([ViewModels/CanvasController.swift](ViewModels/CanvasController.swift)) is a closure-bag bridge letting SwiftUI toolbar buttons invoke imperative actions (delete/duplicate selection, undo/redo, zoom, scroll-to-page) on the UIKit canvas.
- **`AutoSaveService`** debounces edits (~0.4s) into a single `context.save()`, with an immediate `saveNow()` on editor exit/background. There is no save button.

## Look (LahLah family)

- **Navigation** is `AppTab` ([App/AppTabs.swift](App/AppTabs.swift)): Notebooks, Favorites, Tags, Settings. Tab screens
  have no navigation bar. iPadOS floats the system tab bar at the top, so on iPad it is hidden and `.tabRootBar()` draws
  one at the bottom. Sub-notebook folders are pushed onto their tab's own `NavigationStack`; do not nest another one.
- Colours are the `Brand` tokens in [App/Theme.swift](App/Theme.swift), each with a light and a dark value; the light
  ones are LahLah Ember (LahLah Video, `UI/Brand.swift`). The ember accent is the asset catalog's `AccentColor`.
  Screens call `.brandBackground()`, and list rows need `.listRowBackground(Brand.card)` to show in dark mode.
- Theme choice (Light, the default, Dark or System) is `AppAppearance`, applied to the window by `WindowAppearance`.
  It lives in `UserDefaults`, not `AppSettings`: a new synced field needs a CloudKit Production schema deploy.

## Conventions

- New `@Model` properties must stay CloudKit-compatible (optional or defaulted; no unique constraints) or the app won't launch — see the persistence section above.
- Everything is `@MainActor`; ViewModels are `@Observable` (Observation framework, not Combine). Keep new types `Sendable` where they cross concurrency boundaries — strict concurrency is set to `complete`.
- Repositories own all saves; views/view models mutate models and call repo methods rather than touching `ModelContext` directly.
