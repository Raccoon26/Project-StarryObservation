import SwiftUI

enum ObservationHomeSheet: String, Identifiable {
    case planner, tips
    var id: Self { self }
}

struct ObservationHome: View {
    @Binding var selection: RootTab
    let language: AppLanguage
    @Binding var sheet: ObservationHomeSheet?
    let openSettings: () -> Void

    @Environment(\.designColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            hero
            ObservationCard(kind: .recommendation, title: language.text("home.tonight")) {
                DesignStatePanel(status: .unavailable, title: language.text("home.noRecommendations"),
                                 detail: language.text("home.noRecommendationsDetail"))
            }
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                DesignSectionHeader(title: language.text("home.explore"))
                let columns = typeSize.isAccessibilitySize
                    ? [GridItem(.flexible())]
                    : [GridItem(.adaptive(minimum: 102), spacing: DesignTokens.Spacing.sm, alignment: .top)]
                LazyVGrid(columns: columns, alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    shortcut("home.find", symbol: "sparkle.magnifyingglass") { selection = .sky }
                    shortcut("home.photograph", symbol: "camera") { selection = .capture }
                    shortcut("home.plan", symbol: "calendar") { sheet = .planner }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        secondaryRoute(.encyclopedia).fixedSize(horizontal: true, vertical: false)
                        secondaryRoute(.records).fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(spacing: DesignTokens.Spacing.sm) {
                        secondaryRoute(.encyclopedia)
                        secondaryRoute(.records)
                    }
                }
            }
            ObservationCard(kind: .record, title: language.text("home.recent")) {
                DesignStatePanel(status: .empty, title: language.text("home.noRecords"))
            }
            DesignCard {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    DesignSectionHeader(title: language.text("home.tips"), symbol: "lightbulb")
                    Text(language.text("home.tipSummary"))
                        .designFont(.secondary)
                        .foregroundStyle(colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(language.text("home.readTip")) { sheet = .tips }
                        .buttonStyle(DesignActionStyle())
                        .accessibilityIdentifier("home.tips.action")
                }
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.screenInset)
        .padding(.bottom, DesignTokens.Spacing.md)
        .sheet(item: $sheet) { item in
            switch item {
            case .planner:
                DesignInformationSheet(title: language.text("home.plan"), status: .unavailable,
                                       detail: language.text("home.plannerUnavailable"))
            case .tips:
                DesignInformationSheet(title: language.text("home.tips"), status: .info,
                                       detail: language.text("home.tipDetail"))
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Spacer(minLength: 0)
                Button(action: openSettings) {
                    SettingsIcon(title: language.text("settings"))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(language.text("settings")))
                .accessibilityIdentifier("home.settings")
            }
            Text(language.text("product"))
                .designFont(.largeTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home.productHeading")
            DesignStatusBadge(status: .info, title: language.text("home.offlineShell"))
        }
        .foregroundStyle(colors.text)
        .padding(DesignTokens.Spacing.md)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .bottomLeading)
        .background { DesignSkyBackdrop() }
    }

    private func shortcut(_ key: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: DesignTokens.Spacing.sm) {
                DesignIcon(symbol)
                Text(language.text(key)).frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(DesignActionStyle(kind: .primary))
    }

    private func secondaryRoute(_ tab: RootTab) -> some View {
        Button {
            selection = tab
        } label: {
            Label(language.text(tab.rawValue), systemImage: tab.symbol)
        }
        .buttonStyle(DesignActionStyle())
    }
}

struct SettingsIcon: View {
    let title: String
    @Environment(\.designColors) private var colors
    @Environment(\.designHitTarget) private var hitTarget

    var body: some View {
        DesignIcon("gearshape")
            .frame(width: hitTarget, height: hitTarget)
            .foregroundStyle(colors.text)
            .background(colors.surface, in: Circle())
            .overlay { Circle().strokeBorder(colors.border, lineWidth: DesignTokens.Controls.borderWidth) }
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
    }
}

struct DesignSkyBackdrop: View {
    @Environment(\.designTheme) private var theme

    var body: some View {
        let c = theme.palette
        ZStack {
            if theme == .standard {
                GeometryReader { geometry in
                    Image("DesignHorizon")
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottom)
                        .clipped()
                }
                LinearGradient(stops: [
                    .init(color: c.background.opacity(0.72), location: 0),
                    .init(color: c.background.opacity(0.34), location: 0.67),
                    .init(color: c.background.opacity(0.78), location: 1)
                ], startPoint: .topLeading, endPoint: .bottomLeading)
            } else if theme == .nightRed {
                LinearGradient(colors: [c.elevated, c.background], startPoint: .topTrailing, endPoint: .bottomLeading)
            } else {
                c.background
            }
        }
        .background(c.background)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
        .accessibilityHidden(true)
    }
}

struct DesignPageHeader: View {
    let title: String
    var backTitle: String? = nil
    var back: (() -> Void)? = nil

    @Environment(\.designColors) private var colors

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            if let back, let backTitle {
                DesignIconButton(title: backTitle, symbol: "chevron.backward", action: back)
            }
            Text(title)
                .designFont(.largeTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("page.heading")
            Spacer(minLength: 0)
        }
        .foregroundStyle(colors.text)
    }
}

private struct DesignInformationSheet: View {
    let title: String
    let status: DesignStatus
    let detail: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.designLanguage) private var language
    @Environment(\.designColors) private var colors

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                DesignPageHeader(title: title, backTitle: language.text("common.close"), back: { dismiss() })
                DesignCard {
                    DesignStatePanel(status: status, title: detail)
                }
            }
            .padding(DesignTokens.Spacing.screenInset)
        }
        .background(colors.background.ignoresSafeArea())
    }
}

struct ObservationSettings: View {
    @Binding var selection: RootTab
    @Binding var language: AppLanguage
    @Binding var theme: DesignTheme
    @Binding var gloves: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.designColors) private var colors

    var body: some View {
        DesignDockedPage {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                DesignPageHeader(title: language.text("settings"), backTitle: language.text("common.back"),
                                 back: { dismiss() })
                    .padding(DesignTokens.Spacing.sm)
                    .background { DesignSkyBackdrop() }

                DesignCard(emphasized: true) {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        DesignSectionHeader(title: language.text("language"), symbol: "globe")
                        ForEach(AppLanguage.allCases) { option in
                            if option != AppLanguage.allCases.first { DesignDivider() }
                            DesignSettingsRow(title: option.autonym, symbol: "character.bubble",
                                              selected: option == language) {
                                language = option
                            }
                            .accessibilityIdentifier("locale.\(option.rawValue)")
                        }
                    }
                }
                DesignCard {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        DesignSectionHeader(title: language.text("settings.display"), symbol: "circle.lefthalf.filled")
                        ForEach(DesignTheme.allCases) { option in
                            DesignSettingsRow(title: language.text(option.titleKey), symbol: option == .standard ? "moon.stars" : "moon",
                                              selected: theme == option) {
                                theme = option
                            }
                            .accessibilityIdentifier(option.titleKey)
                        }
                        DesignDivider()
                        DesignToggleRow(title: language.text("settings.gloves"), isOn: $gloves)
                    }
                }
            }
            .padding(DesignTokens.Spacing.screenInset)
        } dock: {
            DesignTabBar(selection: $selection, onSelect: { dismiss() })
        }
        .background(colors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        // Override ancestor values immediately when the user changes a setting from this screen.
        .environment(\.designLanguage, language)
        .environment(\.designTheme, theme)
        .environment(\.gloveMode, gloves)
        .environment(\.locale, Locale(identifier: language.rawValue))
    }
}
