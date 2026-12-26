import SwiftUI

/// The bottom navigation: your notebooks, the starred ones, tags and settings.
enum AppTab: String, CaseIterable, Identifiable {
    case notebooks, favorites, tags, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notebooks: "Notebooks"
        case .favorites: "Favorites"
        case .tags: "Tags"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .notebooks: "books.vertical"
        case .favorites: "star"
        case .tags: "tag"
        case .settings: "gearshape"
        }
    }
}

extension EnvironmentValues {
    /// The selected tab, so a tab's first screen can show the iPad bottom bar.
    @Entry var appTab: Binding<AppTab>?
}

extension View {
    /// Marks a tab's first screen. iPadOS floats the system tab bar at the top of
    /// the screen, so on iPad that bar is hidden and this screen gets its own at the
    /// bottom. Screens pushed on top, such as the editor, cover it.
    func tabRootBar(isHidden: Bool = false) -> some View {
        modifier(TabRootBar(isHidden: isHidden))
    }
}

private struct TabRootBar: ViewModifier {
    @Environment(\.appTab) private var selection
    let isHidden: Bool

    func body(content: Content) -> some View {
        if DeviceKind.isPad {
            content
                .toolbar(.hidden, for: .tabBar)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if let selection, !isHidden { PadTabBar(selection: selection) }
                }
        } else {
            content
        }
    }
}

private struct PadTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.systemImage)
                            .symbolVariant(selection == tab ? .fill : .none)
                            .font(.system(size: 21, weight: .medium))
                            .frame(height: 26)
                        Text(tab.title).font(.caption.weight(.medium))
                    }
                    .foregroundStyle(selection == tab ? AnyShapeStyle(.tint) : AnyShapeStyle(Brand.muted))
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }
        }
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .background(Brand.panel.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Brand.hairline.frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tab bar")
    }
}
