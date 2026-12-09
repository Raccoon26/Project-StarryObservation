#if DEBUG
import SwiftUI
import StarryCore

enum DesignFixtures {
    static func banner(language: AppLanguage, tall: Bool, owner: Bool, route: AdRoute = .home,
                       oversized: Bool = false) -> DesignBannerSlot {
        var policy = BannerContext()
        policy.route = route
        policy.entitlement = owner ? .verifiedAdFree : .verifiedAdSupported
        policy.isOnline = true
        policy.hasConsent = true
        return DesignBannerSlot(
            policy: policy,
            size: CGSize(width: 280, height: oversized ? 720 : (tall ? 92 : 48)),
            content: AnyView(FixtureBanner(title: language == .japanese ? "広告レイアウト検証（テスト）" : "Banner layout fixture"))
        )
    }
}

private struct FixtureBanner: View {
    let title: String
    @Environment(\.designColors) private var colors

    var body: some View {
        Text(title)
            .designFont(.caption)
            .multilineTextAlignment(.center)
            .foregroundStyle(colors.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.elevated, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.small))
            .accessibilityIdentifier("fixture.banner")
    }
}

struct DesignGallery: View {
    @State private var mode: DesignTheme
    @State private var gloves: Bool
    @State private var rtl: Bool
    @State private var longCopy: Bool
    @State private var banner: Bool
    @State private var disabled = false
    @State private var selected = false
    @State private var showConfirmation = false
    @State private var query = ""
    @State private var value = 42.0
    @State private var feedback = "Ready"
    @State private var tab: RootTab = .home
    @AppStorage("starry.locale") private var language = AppLanguage.japanese

    init() {
        let args = ProcessInfo.processInfo.arguments
        _mode = State(initialValue: args.contains("--dev01-red") ? .nightRed :
            (args.contains("--dev01-power") ? .powerSaving : .standard))
        _gloves = State(initialValue: args.contains("--dev01-gloves"))
        _rtl = State(initialValue: args.contains("--dev01-rtl"))
        _longCopy = State(initialValue: args.contains("--dev01-long"))
        _banner = State(initialValue: args.contains("--dev01-banner"))
    }

    var body: some View {
        DesignDockedPage(route: tab == .home ? .home : .protected,
                         banner: banner ? DesignFixtures.banner(language: language, tall: false, owner: false) : nil) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                DesignPageHeader(title: "Component Gallery")
                DesignStatusBadge(status: .info, title: "DEV-01 · Test fixtures")
                configuration
                controls
                statuses
                observing
            }
            .padding(DesignTokens.Spacing.screenInset)
        } dock: {
            DesignTabBar(selection: $tab)
        }
        .foregroundStyle(mode.palette.text)
        .background(mode.palette.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .environment(\.designTheme, mode)
        .environment(\.gloveMode, gloves)
        .environment(\.designLanguage, language)
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: rtl ? "ar" : (longCopy ? "de" : language.rawValue)))
        .designConfirmation("Delete fixture result?", explanation: "Only this gallery’s sample state will change.",
                            confirm: "Delete", cancel: "Cancel", isPresented: $showConfirmation,
                            destructive: true) { feedback = "Fixture deleted" }
    }

    private var configuration: some View {
        DesignCard(emphasized: true) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                DesignSectionHeader(title: "Theme", symbol: "circle.lefthalf.filled")
                DesignSegmentedControl(title: "Theme", options: DesignTheme.allCases,
                                       label: { language.text($0.titleMessage) }, selection: $mode)
                DesignToggleRow(title: "Glove mode", isOn: $gloves)
                DesignToggleRow(title: "Right-to-left", isOn: $rtl)
                DesignToggleRow(title: "Long translation", isOn: $longCopy)
                DesignToggleRow(title: "Disable sample actions", isOn: $disabled)
                DesignToggleRow(title: "Banner fixture", isOn: $banner)
            }
        }
    }

    private var longLabel: String {
        if rtl { return "إعدادات عرض إحداثيات الأجرام السماوية ونتائج جلسة الرصد" }
        if longCopy { return "Beobachtungsinformationen für den ausgewählten Himmelskörper anzeigen" }
        return "Show observation details"
    }

    private var controls: some View {
        DesignCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                DesignSectionHeader(title: "Controls")
                Button(longLabel) { feedback = "Primary action selected" }
                    .buttonStyle(DesignActionStyle(kind: .primary))
                    .accessibilityIdentifier("gallery.primary")
                    .disabled(disabled)
                Button("Secondary action") { feedback = "Secondary action selected" }
                    .buttonStyle(DesignActionStyle())
                    .disabled(disabled)
                Button("Delete fixture") { showConfirmation = true }
                    .buttonStyle(DesignActionStyle(kind: .destructive))
                    .disabled(disabled)
                DesignIconButton(title: "Reset sample inputs", symbol: "arrow.counterclockwise") {
                    value = 42
                    query = ""
                    feedback = "Inputs reset"
                }
                .accessibilityIdentifier("gallery.icon")
                DesignFilterChip(title: "Visible targets", selected: selected) { selected.toggle() }
                DesignDivider()
                DesignListRow(title: longLabel, detail: "Fixture list row", symbol: "list.bullet")
                DesignNumericInput(title: "Fixture value", value: $value)
                DesignSlider(title: "Fixture adjustment", value: $value, bounds: 0...100)
                DesignSearchField(title: "Search examples", query: $query)
                DesignStatePanel(status: .info, title: feedback)
            }
        }
    }

    private var statuses: some View {
        DesignCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                DesignSectionHeader(title: "States")
                DesignStatePanel(status: .loading, title: "Loading observations")
                DesignStatePanel(status: .empty, title: "No records")
                DesignStatePanel(status: .error, title: "Sample could not be opened")
                DesignStatePanel(status: .permissionDenied, title: "Camera permission denied")
                DesignStatePanel(status: .offline, title: "Offline")
                DesignStatePanel(status: .unavailable, title: "Feature unavailable")
                DesignStatePanel(status: .warning, title: "Check storage before continuing",
                                 detail: "Sample warning. No storage was scanned.")
                DesignStatusBadge(status: .success, title: "Sample status")
                DesignProgress(title: "Determinate sample", amount: 0.6)
            }
        }
    }

    private var observing: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            ObservationCard(kind: .object, title: "Object fixture") {
                ObservationImage(image: nil, accessibilityTitle: "Image unavailable", presentation: .thumbnail)
                CoordinateDisplay(azimuth: .init(title: "Azimuth · sample", value: "132.4°"),
                                  altitude: .init(title: "Altitude · sample", value: "48.2°"))
            }
            ObservationCard(kind: .recommendation, title: "Recommendation fixture") {
                DesignStatePanel(status: .empty, title: "No recommendation data")
            }
            ObservationCard(kind: .record, title: "Record fixture") {
                ObservationImage(image: nil, accessibilityTitle: "Preview unavailable", presentation: .preview)
            }
            ObservationCard(kind: .equipment, title: "Equipment fixture") {
                ObservationMetric(title: "Focal length · sample", value: "50 mm")
            }
            CaptureStatusPanel(elapsed: "01:12:38", elapsedTitle: "Elapsed · sample",
                               progressTitle: "Unlimited capture · sample", completion: nil)
            StorageUsageDisplay(title: "Storage · sample", summary: "1.24 GB", fraction: 0.35)
            DesignCaptureControls(title: "Simulate shutter") { feedback = "Sample shutter tapped" }
                .accessibilityIdentifier("gallery.shutter")
        }
    }
}
#endif
