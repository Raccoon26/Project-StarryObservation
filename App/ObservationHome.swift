import SwiftUI
import StarryCore

struct ObservationHome: View {
    let select: (RootTab) -> Void
    let language: AppLanguage
    let present: (RouteKind) -> Void
    let openSettings: () -> Void

    @Environment(\.designColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            hero.navigationAnchor("home.header")
            ObservationCard(kind: .recommendation, title: language.text(.homeTonight)) {
                DesignStatePanel(status: .unavailable, title: language.text(.homeNoRecommendations),
                                 detail: language.text(.homeNoRecommendationsDetail))
            }
            .navigationAnchor("home.recommendation")
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                DesignSectionHeader(title: language.text(.homeExplore))
                let columns = typeSize.isAccessibilitySize
                    ? [GridItem(.flexible())]
                    : [GridItem(.adaptive(minimum: 102), spacing: DesignTokens.Spacing.sm, alignment: .top)]
                LazyVGrid(columns: columns, alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    shortcut(.homeFind, symbol: "sparkle.magnifyingglass") { select(.sky) }
                    shortcut(.homePhotograph, symbol: "camera") { select(.capture) }
                    shortcut(.homePlan, symbol: "calendar") { present(.planner) }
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
            .navigationAnchor("home.shortcuts")
            ObservationCard(kind: .record, title: language.text(.homeRecent)) {
                DesignStatePanel(status: .empty, title: language.text(.homeNoRecords))
            }
            .navigationAnchor("home.records")
            DesignCard {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    DesignSectionHeader(title: language.text(.homeTips), symbol: "lightbulb")
                    Text(language.text(.homeTipSummary))
                        .designFont(.secondary)
                        .foregroundStyle(colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(language.text(.homeReadTip)) { present(.tips) }
                        .buttonStyle(DesignActionStyle())
                        .accessibilityIdentifier("home.tips.action")
                }
            }
            .navigationAnchor("home.tips")
        }
        .padding(.horizontal, DesignTokens.Spacing.screenInset)
        .padding(.bottom, DesignTokens.Spacing.md)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Spacer(minLength: 0)
                Button(action: openSettings) {
                    SettingsIcon(title: language.text(.settings))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(language.text(.settings)))
                .accessibilityIdentifier("home.settings")
            }
            Text(language.text(.product))
                .designFont(.largeTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home.productHeading")
            DesignStatusBadge(status: .info, title: language.text(.homeOfflineShell))
        }
        .foregroundStyle(colors.text)
        .padding(DesignTokens.Spacing.md)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .bottomLeading)
        .background { DesignSkyBackdrop() }
    }

    private func shortcut(_ key: MessageKey, symbol: String, action: @escaping () -> Void) -> some View {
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
            select(tab)
        } label: {
            Label(language.text(tab.message), systemImage: tab.symbol)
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
    var backIdentifier = "page.back"
    var back: (() -> Void)? = nil

    @Environment(\.designColors) private var colors

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            if let back, let backTitle {
                DesignIconButton(title: backTitle, symbol: "chevron.backward", action: back)
                    .accessibilityIdentifier(backIdentifier)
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

struct DesignInformationSheet: View {
    let title: String
    let status: DesignStatus
    let detail: String
    let close: () -> Void
    @Environment(\.designLanguage) private var language
    @Environment(\.designColors) private var colors

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                DesignPageHeader(title: title, backTitle: language.text(.commonClose),
                                 backIdentifier: "modal.close", back: close)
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
    @Binding var language: AppLanguage
    @Binding var theme: DesignTheme
    @Binding var gloves: Bool

    let openLanguage: () -> Void
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            DesignPageHeader(title: language.text(.settings), backTitle: language.text(.commonBack),
                             back: back)
                .padding(DesignTokens.Spacing.sm)
                .background { DesignSkyBackdrop() }
                .navigationAnchor("settings.header")

            DesignCard(emphasized: true) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    Button(action: openLanguage) {
                        DesignListRow(title: language.text(.language), detail: language.text(.languageBrowse),
                                      symbol: "globe", accessory: "chevron.forward")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("language.open")
                    .navigationAnchor("settings.language")
                    ForEach(AppLanguage.allCases) { option in
                        if option != AppLanguage.allCases.first { DesignDivider() }
                        DesignSettingsRow(title: option.autonym, symbol: "character.bubble",
                                          selected: option == language) {
                            language = option
                        }
                        .accessibilityIdentifier("locale.\(option.rawValue)")
                        .navigationAnchor("locale.\(option.rawValue)")
                    }
                }
            }
            DesignCard {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    DesignSectionHeader(title: language.text(.settingsDisplay), symbol: "circle.lefthalf.filled")
                        .navigationAnchor("settings.display")
                    ForEach(DesignTheme.allCases) { option in
                        DesignSettingsRow(title: language.text(option.titleMessage), symbol: option == .standard ? "moon.stars" : "moon",
                                          selected: theme == option) {
                            theme = option
                        }
                        .accessibilityIdentifier(option.titleKey)
                        .navigationAnchor(option.titleKey)
                    }
                    DesignDivider()
                    DesignToggleRow(title: language.text(.settingsGloves), isOn: $gloves)
                        .navigationAnchor("settings.gloves")
                }
            }
        }
        .padding(DesignTokens.Spacing.screenInset)
    }
}
