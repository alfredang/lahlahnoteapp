import SwiftUI
import UIKit

/// Light / Dark / System choice (Settings > Appearance). It is kept on each device
/// rather than in `AppSettings`, so an iPad and an iPhone can differ and the
/// production CloudKit schema does not need a new field.
enum AppAppearance: String, CaseIterable, Identifiable {
    case light, dark, system

    static let storageKey = "appAppearance"
    /// Light is the default: the family's warm paper look.
    static let defaultValue = AppAppearance.light

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: "Light"
        case .dark: "Dark"
        case .system: "System"
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: .unspecified
        }
    }
}

/// Applies the chosen appearance to the whole window. `.preferredColorScheme(nil)`
/// leaves an open sheet in its old colours when switching back to System; the
/// window override changes every sheet, menu and UIKit view at once.
struct WindowAppearance: UIViewRepresentable {
    let appearance: AppAppearance

    func makeUIView(context: Context) -> StyleView { StyleView() }

    func updateUIView(_ view: StyleView, context: Context) {
        view.style = appearance.interfaceStyle
    }

    final class StyleView: UIView {
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { window?.overrideUserInterfaceStyle = style }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.overrideUserInterfaceStyle = style
        }
    }
}
