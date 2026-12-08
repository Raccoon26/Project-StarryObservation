import SwiftUI
import StarryCore

@main
struct StarryObservationApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--camera-probe-report") {
                NavigationStack {
                    CameraProbeView(runDeviceReport: true, testPhotos: arguments.contains("--camera-probe-test-photos"))
                }
            } else if arguments.contains("--dev01-gallery") {
                DesignGallery()
            } else {
                ObservationTabs()
            }
            #else
            ObservationTabs()
            #endif
        }
    }
}

private struct ObservationTabs: View {
    @AppStorage("starry.locale") private var language = AppLanguage.japanese
    @AppStorage("starry.design.theme") private var theme = DesignTheme.standard
    @AppStorage("starry.design.gloves") private var gloves = false
    @State private var selection = RootTab.home
    @State private var homeSheet: ObservationHomeSheet?
    @State private var settingsPresented = false

    var body: some View {
        NavigationStack {
            DesignDockedPage(route: adRoute, banner: banner) {
                if selection == .home {
                    ObservationHome(selection: $selection, language: language, sheet: $homeSheet) {
                        settingsPresented = true
                    }
                } else {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                        DesignPageHeader(title: language.text(selection.rawValue))
                        DesignCard {
                            DesignStatePanel(status: .unavailable, title: language.text("unavailable"))
                                .accessibilityIdentifier("shell.status")
                        }
                        #if DEBUG
                        if selection == .capture && ProcessInfo.processInfo.arguments.contains("--camera-probe") {
                            NavigationLink("Camera capability probe") {
                                CameraProbeView().toolbar(.visible, for: .navigationBar)
                            }
                            .buttonStyle(DesignActionStyle())
                        }
                        #endif
                    }
                    .padding(DesignTokens.Spacing.screenInset)
                }
            } dock: {
                DesignTabBar(selection: $selection)
            }
            .background(theme.palette.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $settingsPresented) {
                ObservationSettings(selection: $selection, language: $language, theme: $theme, gloves: $gloves)
            }
        }
        .foregroundStyle(theme.palette.text)
        .tint(theme.palette.selectedObject)
        .preferredColorScheme(.dark)
        .environment(\.designTheme, theme)
        .environment(\.gloveMode, gloves)
        .environment(\.designLanguage, language)
        .environment(\.locale, Locale(identifier: language.rawValue))
    }

    private var adRoute: AdRoute {
        guard homeSheet == nil, !settingsPresented else { return .protected }
        switch selection {
        case .home: return .home
        case .encyclopedia: return .encyclopediaList
        case .records: return .recordsList
        case .sky, .capture: return .protected
        }
    }

    private var banner: DesignBannerSlot? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--dev01-banner"), adRoute != .protected {
            var slot = DesignFixtures.banner(language: language, tall: args.contains("--dev01-tall-banner"),
                                             owner: args.contains("--dev01-ad-free"), route: adRoute,
                                             oversized: args.contains("--dev01-oversized-banner"))
            slot.hasFill = !args.contains("--dev01-no-fill")
            return slot
        }
        #endif
        return nil
    }
}
