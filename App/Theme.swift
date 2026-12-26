import SwiftUI
import CoreGraphics

/// Canonical A4 page size in points (A4 @ 96 dpi, aspect 1:√2).
enum PageGeometry {
    static let a4 = CGSize(width: 794, height: 1123)
    static var aspectRatio: CGFloat { a4.width / a4.height }
}

/// Runtime device classification for per-platform UI tweaks.
@MainActor
enum DeviceKind {
    /// Running as a Mac (Catalyst) app.
    static var isMac: Bool { ProcessInfo.processInfo.isMacCatalystApp }
    /// Running on iPhone (compact phone idiom).
    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
    /// Running on iPad.
    static var isPad: Bool { !isMac && UIDevice.current.userInterfaceIdiom == .pad }
    /// Devices without an Apple Pencil — drawing must accept finger / pointer
    /// input, otherwise the user can't draw at all.
    static var drawsWithoutPencil: Bool { isMac || isPhone }
}

/// Light is LahLah Ember, the scheme the LahLah phone apps share (source of truth:
/// LahLah Video, UI/Brand.swift): warm paper, white cards, dark ink and one ember
/// accent. Each token also has a warm dark value.
/// The ember accent itself is the asset catalog's AccentColor, a deeper ember in light
/// mode so small text stays readable on paper.
enum Brand {
    /// App background: warm paper / warm charcoal.
    static let sandUI = dynamic(0xF3F1EB, 0x1C1B19)
    /// Bars and side panels.
    static let panelUI = dynamic(0xFFFFFF, 0x262522)
    static let sand = Color(uiColor: sandUI)
    static let panel = Color(uiColor: panelUI)
    /// Cards, rows and input boxes.
    static let card = Color(uiColor: dynamic(0xFFFFFF, 0x2D2B28))
    /// Text.
    static let ink = Color(uiColor: dynamic(0x1C1B19, 0xF3F1EB))
    /// Secondary text.
    static let muted = Color(uiColor: dynamic(0x6B6961, 0xB3AFA5))
    /// Thin borders.
    static let hairline = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.12)
            : UIColor(red: 0xE4 / 255, green: 0xE0 / 255, blue: 0xD6 / 255, alpha: 1)
    })
    /// The logo's ember ring, the same in light and dark.
    static let ember = Color(red: 0xE8 / 255, green: 0x74 / 255, blue: 0x3B / 255)
    /// Text and icons on an ember fill.
    static let onEmber = Color(red: 0x1C / 255, green: 0x1B / 255, blue: 0x19 / 255)

    private static func dynamic(_ light: Int, _ dark: Int) -> UIColor {
        UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }
}

/// The LahLah Note mark: a notepad inside an ember ring, as on the app icon.
struct LahLahMark: View {
    var size: CGFloat = 52

    var body: some View {
        Image(systemName: "note.text")
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(Color(red: 0.11, green: 0.106, blue: 0.098))
            .frame(width: size, height: size)
            .background(.white, in: Circle())
            .overlay { Circle().strokeBorder(Brand.ember, lineWidth: max(1.5, size * 0.07)) }
            .accessibilityHidden(true)
    }
}

/// Main action: ember fill with dark ink text, used across the LahLah apps.
struct EmberButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Brand.onEmber)
            .padding(.horizontal, 20)
            .frame(minHeight: 50)
            .background(Brand.ember.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isEnabled ? 1 : 0.35)
    }
}

/// Shared visual styling tokens for the paper-notebook look.
enum Theme {
    static let paper = Color.white
    static let cardCornerRadius: CGFloat = 14
    static let pageCornerRadius: CGFloat = 6
    static let toolbarCornerRadius: CGFloat = 18

    static let softShadow = ShadowStyle(color: .black.opacity(0.12), radius: 10, x: 0, y: 4)

    struct ShadowStyle {
        let color: Color
        let radius: CGFloat
        let x: CGFloat
        let y: CGFloat
    }
}

extension View {
    /// Applies the standard soft shadow used across cards and pages.
    func softShadow(_ style: Theme.ShadowStyle = Theme.softShadow) -> some View {
        shadow(color: style.color, radius: style.radius, x: style.x, y: style.y)
    }

    /// A card with a thin border, the main surface throughout the LahLah apps.
    func brandCard(cornerRadius: CGFloat = Theme.cardCornerRadius) -> some View {
        background(Brand.card, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Brand.hairline)
            }
    }

    /// Shows the warm paper background behind a List, Form or ScrollView.
    func brandBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Brand.sand.ignoresSafeArea())
    }
}
