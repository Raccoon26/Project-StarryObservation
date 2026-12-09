import SwiftUI
import StarryCore

extension RootTab {
    var symbol: String {
        switch self {
        case .home: "house"
        case .sky: "sparkles"
        case .capture: "camera"
        case .encyclopedia: "book"
        case .records: "list.bullet.rectangle"
        }
    }
}

struct DesignTabBar: View {
    @Binding var selection: RootTab
    @Environment(\.designLanguage) private var language
    @Environment(\.designColors) private var colors
    @Environment(\.designHitTarget) private var hitTarget
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                ScrollViewReader { scroll in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: DesignTokens.Spacing.sm) {
                            ForEach(RootTab.allCases) { tab in item(tab, flexible: false).id(tab) }
                        }
                    }
                    .onAppear { scroll.scrollTo(selection) }
                    .onChange(of: selection) { _, tab in scroll.scrollTo(tab) }
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(RootTab.allCases) { tab in item(tab, flexible: true) }
                }
            }
        }
        .padding(DesignTokens.Spacing.xs)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.modal))
        .overlay { RoundedRectangle(cornerRadius: DesignTokens.Radius.modal)
            .strokeBorder(colors.border, lineWidth: DesignTokens.Controls.borderWidth) }
        .padding(.horizontal, DesignTokens.Spacing.screenInset)
        .padding(.bottom, DesignTokens.Spacing.xs)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("design.tabs")
    }

    private func item(_ tab: RootTab, flexible: Bool) -> some View {
        let selected = tab == selection
        let title = language.text(tab.rawValue)
        return Button {
            selection = tab
        } label: {
            VStack(spacing: DesignTokens.Spacing.xs) {
                DesignIcon(tab.symbol, size: DesignTokens.Controls.tabIcon)
                Text(title)
                    .designFont(.caption, weight: selected ? .semibold : .regular)
                    .fixedSize(horizontal: !flexible, vertical: true)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, DesignTokens.Spacing.xs)
            .padding(.horizontal, flexible ? 0 : DesignTokens.Spacing.sm)
            .frame(minWidth: hitTarget, maxWidth: flexible ? .infinity : nil, minHeight: hitTarget)
            .foregroundStyle(selected ? colors.onPrimaryButton : colors.textSecondary)
            .background(selected ? colors.primaryButton : Color.clear,
                        in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : .easeInOut(duration: DesignTokens.standardTransition), value: selected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("tab.\(tab.rawValue)")
    }
}

struct DesignBannerSlot {
    var policy: BannerContext
    let size: CGSize
    let content: AnyView
    var hasFill = true
}

private struct DockHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The viewport, optional banner and bottom control bar occupy separate vertical sibling regions.
struct DesignDockedPage<Content: View, Dock: View>: View {
    var route: AdRoute = .protected
    var banner: DesignBannerSlot?
    @ViewBuilder var content: Content
    @ViewBuilder var dock: Dock

    var body: some View {
        DesignDockLayout(route: route, banner: banner) {
            ScrollView { content }
                .accessibilityIdentifier("page.content")
        } dock: { dock }
    }
}

struct DesignDockLayout<Viewport: View, Dock: View>: View {
    var route: AdRoute
    var banner: DesignBannerSlot?
    @ViewBuilder var viewport: Viewport
    @ViewBuilder var dock: Dock

    @State private var dockHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var bodySize = DesignTokens.Typography.body
    @Environment(\.designTheme) private var theme
    @Environment(\.designHitTarget) private var hitTarget

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                viewport
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Group {
                    if let banner, canShow(banner, available: geometry.size) {
                        banner.content
                            .frame(width: banner.size.width, height: banner.size.height)
                            .padding(.vertical, DesignTokens.Monetization.minimumNoninteractiveSeparationPt)
                    }
                }
                .transaction { $0.animation = nil }
                dock
                    .background {
                        GeometryReader { dockGeometry in
                            Color.clear.preference(key: DockHeightKey.self, value: dockGeometry.size.height)
                        }
                    }
            }
            .onPreferenceChange(DockHeightKey.self) { dockHeight = $0 }
        }
    }

    private func canShow(_ banner: DesignBannerSlot, available: CGSize) -> Bool {
        guard route == banner.policy.route, dockHeight > 0, banner.size.width.isFinite, banner.size.height.isFinite,
              banner.size.width > 0, banner.size.height > 0 else { return false }
        let gap = DesignTokens.Monetization.minimumNoninteractiveSeparationPt
        let readableViewport = 2 * max(hitTarget, bodySize + DesignTokens.Spacing.lg)
        var policy = banner.policy
        policy.isNightRed = policy.isNightRed || theme != .standard
        policy.hasSpace = banner.size.width + 2 * DesignTokens.Spacing.screenInset <= available.width &&
            available.height - dockHeight - banner.size.height - gap * 2 >= readableViewport
        return policy.mayShowBanner(hasFill: banner.hasFill)
    }
}
