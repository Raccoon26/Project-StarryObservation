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
    @AppStorage("starry.locale") private var storedLanguage = AppLanguage.japanese
    #if DEBUG
    @State private var previewLanguage = AppLanguage.launchPreview
    #endif
    @AppStorage("starry.design.theme") private var theme = DesignTheme.standard
    @AppStorage("starry.design.gloves") private var gloves = false
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var navigation = NavigationCoordinator()

    private var language: AppLanguage {
        #if DEBUG
        if let previewLanguage { return previewLanguage }
        #endif
        return storedLanguage
    }

    private var languageSelection: Binding<AppLanguage> {
        Binding(get: { language }, set: { selected in
            guard let installed = AppLanguage(rawValue: selected.rawValue) else { return }
            #if DEBUG
            previewLanguage = nil
            #endif
            storedLanguage = installed
        })
    }

    var body: some View {
        let tab = navigation.state.selected
        DesignDockLayout(route: navigation.adRoute, banner: banner) {
            NavigationStack(path: path(for: tab)) {
                page(NavigationScreen(tab: tab))
                    .navigationDestination(for: ObservationRoute.self) { route in
                        page(NavigationScreen(tab: tab, route: route))
                    }
                    .toolbar(.hidden, for: .navigationBar)
            }
            .id(tab)
            .accessibilityHidden(navigation.state.presentation != nil || navigation.dismissing)
        } dock: {
            if navigation.state.showsDock {
                DesignTabBar(selection: Binding(get: { navigation.state.selected },
                                                set: { navigation.request(.select($0)) }))
            }
        }
        .sheet(item: presentation(.sheet), onDismiss: navigation.presentationDidDismiss) { modal in
            presentationPage(modal)
        }
        .fullScreenCover(item: presentation(.fullScreen), onDismiss: navigation.presentationDidDismiss) { modal in
            presentationPage(modal)
        }
        .modifier(WorkNotice(navigation: navigation, language: language, covering: false))
        .onChange(of: scenePhase) { _, phase in if phase != .active { navigation.flush() } }
        .foregroundStyle(theme.palette.text)
        .background(theme.palette.background.ignoresSafeArea())
        .tint(theme.palette.selectedObject)
        .preferredColorScheme(.dark)
        .environment(\.designTheme, theme)
        .environment(\.gloveMode, gloves)
        .environment(\.designLanguage, language)
        .environment(\.locale, Locale(identifier: language.rawValue))
        .environment(\.layoutDirection, layoutDirection)
    }

    private func path(for tab: RootTab) -> Binding<[ObservationRoute]> {
        Binding(get: { navigation.state.path(for: tab) },
                set: { remaining in
            let original = navigation.state.path(for: tab)
            Task { @MainActor in
                if original == navigation.state.path(for: tab) {
                    navigation.request(.nativePop(tab: tab, remaining: remaining))
                }
            }
        })
    }

    private func presentation(_ form: PresentationForm) -> Binding<NavigationPresentation?> {
        Binding(get: {
            let active = navigation.state.presentation
            return active?.form == form ? active : nil
        }, set: { candidate in
            if candidate == nil && navigation.state.presentation?.form == form { navigation.request(.dismiss) }
        })
    }

    private func page(_ screen: NavigationScreen) -> some View {
        NavigationViewport(navigation: navigation, screen: screen) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                screenContent(screen)
                #if DEBUG
                if navigation.previews {
                    NavigationFixtures(navigation: navigation, screen: screen).padding(.horizontal, DesignTokens.Spacing.screenInset)
                }
                #endif
            }
        }
        .background(theme.palette.background.ignoresSafeArea())
        .accessibilityHidden(navigation.state.screen != screen || navigation.state.presentation != nil || navigation.dismissing)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityAction(.escape) {
            if screen.route != nil { navigation.request(.pop, originatingAt: screen) }
        }
    }

    @ViewBuilder
    private func screenContent(_ screen: NavigationScreen) -> some View {
        if screen.route?.kind == .settings {
            ObservationSettings(language: languageSelection, theme: $theme, gloves: $gloves, openLanguage: {
                if let route = ObservationRoute(.language) { navigation.request(.push(route), originatingAt: screen) }
            }) {
                navigation.request(.pop, originatingAt: screen)
            }
        } else if screen.route?.kind == .language {
            LanguagePicker(language: languageSelection) {
                navigation.request(.pop, originatingAt: screen)
            }
        } else if screen.tab == .home && screen.route == nil {
            ObservationHome(select: { navigation.request(.select($0), originatingAt: screen) },
                            language: language, present: { kind in
                if let route = ObservationRoute(kind) { navigation.request(.present(route), originatingAt: screen) }
            }, openSettings: {
                if let route = ObservationRoute(.settings) { navigation.request(.push(route), originatingAt: screen) }
            })
        } else {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                if let route = screen.route {
                    DesignPageHeader(title: title(route.kind), backTitle: language.text(.commonBack)) {
                        navigation.request(.pop, originatingAt: screen)
                    }
                } else {
                    DesignPageHeader(title: language.text(screen.tab.message))
                }
                DesignCard {
                    DesignStatePanel(status: .unavailable, title: language.text(.unavailable))
                        .accessibilityIdentifier("shell.status")
                }
                #if DEBUG
                if screen.tab == .capture && screen.route == nil && ProcessInfo.processInfo.arguments.contains("--camera-probe") {
                    Button("Camera capability probe") {
                        if let route = ObservationRoute(.cameraControls) {
                            navigation.request(.present(route), originatingAt: screen)
                        }
                    }
                    .buttonStyle(DesignActionStyle())
                }
                #endif
            }
            .padding(DesignTokens.Spacing.screenInset)
        }
    }

    @ViewBuilder
    private func presentationPage(_ modal: NavigationPresentation) -> some View {
        #if DEBUG
        if modal.route.kind == .cameraControls && ProcessInfo.processInfo.arguments.contains("--camera-probe") {
            NavigationStack {
                CameraProbeView().toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(language.text(.commonClose)) { navigation.request(.dismiss) }
                    }
                }
            }
            .interactiveDismissDisabled()
        } else {
            informationPresentation(modal)
        }
        #else
        informationPresentation(modal)
        #endif
    }

    private func informationPresentation(_ modal: NavigationPresentation) -> some View {
        let kind = modal.route.kind
        let sheetTitle = switch kind {
        case .planner: language.text(.homePlan)
        case .tips: language.text(.homeTips)
        default: title(kind)
        }
        let detail = switch kind {
        case .planner: language.text(.homePlannerUnavailable)
        case .tips: language.text(.homeTipDetail)
        default: language.text(.unavailable)
        }
        return DesignInformationSheet(title: sheetTitle, status: kind == .tips ? .info : .unavailable, detail: detail,
                                      close: { navigation.request(.dismiss) })
            .interactiveDismissDisabled()
            .accessibilityAction(.escape) { navigation.request(.dismiss) }
            .modifier(WorkNotice(navigation: navigation, language: language, covering: true))
    }

    private func title(_ kind: RouteKind) -> String {
        #if DEBUG
        if navigation.previews { return NavigationFixtures.title(kind) }
        #endif
        return language.text(.unavailable)
    }

    private var layoutDirection: LayoutDirection {
        #if DEBUG
        if navigation.previews && ProcessInfo.processInfo.arguments.contains("--dev02-rtl") { return .rightToLeft }
        #endif
        return language.direction == .rtl ? .rightToLeft : .leftToRight
    }

    private var banner: DesignBannerSlot? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        let route = navigation.adRoute
        if args.contains("--dev01-banner"), route != .protected {
            var slot = DesignFixtures.banner(language: language, tall: args.contains("--dev01-tall-banner"),
                                             owner: args.contains("--dev01-ad-free"), route: route,
                                             oversized: args.contains("--dev01-oversized-banner"))
            slot.hasFill = !args.contains("--dev01-no-fill")
            slot.policy.isOnline = !args.contains("--dev02-offline")
            slot.policy.hasConsent = !args.contains("--dev02-unconsented")
            slot.policy.isEducationOrEvent = args.contains("--dev02-education")
            if args.contains("--dev02-unverified") { slot.policy.entitlement = .unresolved }
            return slot
        }
        #endif
        return nil
    }
}

private struct WorkNotice: ViewModifier {
    @ObservedObject var navigation: NavigationCoordinator
    let language: AppLanguage
    let covering: Bool

    func body(content: Content) -> some View {
        content.alert(language.text(.navigationWorkTitle), isPresented: Binding(
            get: { navigation.notice != nil && (navigation.state.presentation != nil) == covering },
            set: { shown in
                guard !shown, let notice = navigation.notice else { return }
                let pendingExit = navigation.state.pendingExit
                // SwiftUI can reset the presentation binding during a view update.
                Task { @MainActor in
                    await Task.yield()
                    guard navigation.notice == notice, navigation.state.pendingExit == pendingExit else { return }
                    if notice == .confirm { navigation.cancelExit() }
                    else { navigation.notice = nil }
                }
            }
        ), presenting: navigation.notice) { notice in
            if notice == .confirm {
                Button(language.text(.navigationWorkStay), role: .cancel, action: navigation.cancelExit)
                Button(language.text(.navigationWorkSafeExit), action: confirm)
            } else {
                Button(language.text(.commonClose), role: .cancel) { navigation.notice = nil }
            }
        } message: { notice in
            switch notice {
            case .working: Text(language.text(.navigationWorkWait))
            case .confirm: Text(language.text(.navigationWorkConfirm))
            case .exitFailed: Text(language.text(.navigationWorkFailed))
            }
        }
    }

    private func confirm() {
        #if DEBUG
        if navigation.previews {
            navigation.confirmExit { request in navigation.finishExit(requestID: request.id, succeeded: true) }
            return
        }
        #endif
        navigation.confirmExit(requestSafeExit: nil)
    }
}
