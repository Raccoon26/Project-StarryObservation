import SwiftUI
import StarryCore
#if DEBUG
import Darwin
#endif

@main
struct StarryObservationApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "--dev07-sky-performance"),
               arguments.count > index + 1, let count = Int(arguments[index + 1]),
               [1_000, 133_000, 500_000].contains(count) {
                SkyPerformancePreview(count: count)
            } else if arguments.contains("--dev05-astronomy-diagnostic") {
                AstronomyDiagnosticView()
            } else if let fixtureIndex = arguments.firstIndex(of: "--dev04-storage-smoke"),
               arguments.count > fixtureIndex + 2,
               let id = StorageID(arguments[fixtureIndex + 1]),
               let phase = StorageSmokePhase(rawValue: arguments[fixtureIndex + 2]) {
                StorageSmokeView(id: id, phase: phase)
            } else if arguments.contains("--camera-probe-report") {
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
    @State private var sensors = DeviceSensorCoordinator()
    @State private var favorites = SearchFavorites()
    private let searchEngine = CelestialSearchEngine()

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
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { navigation.flush() }
            configureDirection()
        }
        .onChange(of: directionVisible, initial: true) { _, _ in configureDirection() }
        .onChange(of: theme) { _, _ in configureDirection() }
        .onDisappear { sensors.configure(visible: false, foreground: false, powerSaving: true) }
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

    private var directionVisible: Bool {
        navigation.state.screen == NavigationScreen(tab: .sky) &&
            navigation.state.presentation == nil && !navigation.dismissing
    }

    private func configureDirection() {
        sensors.configure(visible: directionVisible, foreground: scenePhase == .active, powerSaving: theme == .powerSaving)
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
                if screen.tab == .sky && screen.route == nil {
                    SkyMapScreen(sensors: sensors, language: language, active: directionVisible && scenePhase == .active,
                                 favorites: favorites)
                        .padding(.horizontal, DesignTokens.Spacing.screenInset)
                }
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
        } else if !navigation.previews, let kind = screen.route?.kind,
                  [.skySearch, .catalogSearch, .favorites, .skyObject, .catalogObject].contains(kind) {
            searchDestination(screen, kind: kind)
        } else if screen.tab == .sky && screen.route == nil {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                DesignPageHeader(title: language.text(.sky))
                searchLinks(screen, kind: .skySearch)
            }
            .padding([.horizontal, .top], DesignTokens.Spacing.screenInset)
        } else {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                if let route = screen.route {
                    DesignPageHeader(title: title(route.kind), backTitle: language.text(.commonBack)) {
                        navigation.request(.pop, originatingAt: screen)
                    }
                } else {
                    DesignPageHeader(title: language.text(screen.tab.message))
                }
                if screen.tab == .encyclopedia && screen.route == nil {
                    searchLinks(screen, kind: .catalogSearch)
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

    private func searchLinks(_ screen: NavigationScreen, kind: RouteKind) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack { searchLink(screen, kind: kind); searchLink(screen, kind: .favorites) }
            VStack(alignment: .leading) { searchLink(screen, kind: kind); searchLink(screen, kind: .favorites) }
        }
    }

    private func searchLink(_ screen: NavigationScreen, kind: RouteKind) -> some View {
        Button {
            if let route = ObservationRoute(kind) {
                navigation.request(.open(route), originatingAt: screen)
            }
        } label: {
            Label(language.text(kind == .favorites ? .searchFavorites : .searchTitle),
                  systemImage: kind == .favorites ? "star" : "magnifyingglass")
        }
        .buttonStyle(DesignActionStyle(kind: .chip))
        .accessibilityIdentifier("search.open." + kind.rawValue)
    }

    @ViewBuilder
    private func searchDestination(_ screen: NavigationScreen, kind: RouteKind) -> some View {
        let active = navigation.state.screen == screen && navigation.state.presentation == nil &&
            !navigation.dismissing && scenePhase == .active
        if case .object(let id) = screen.route?.reference {
            let body = SolarSystemBody(navigationID: id)
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                searchHeader(body.map { language.text($0.message) } ?? language.text(.searchUnavailableObject), screen: screen)
                if body != nil {
                    SkyMapScreen(sensors: sensors, language: language, active: active, focusedID: id, favorites: favorites)
                } else {
                    DesignCard {
                        DesignStatePanel(status: .unavailable, title: language.text(.searchMissingFavorite),
                                         detail: id.value)
                    }
                }
            }
            .padding(DesignTokens.Spacing.screenInset)
        } else {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                searchHeader(language.text(kind == .favorites ? .searchFavorites : .searchTitle), screen: screen)
                if kind != .favorites { searchLink(screen, kind: .favorites) }
                CelestialSearchScreen(language: language, engine: searchEngine, favorites: favorites,
                                      favoritesOnly: kind == .favorites, active: active,
                                      observer: SkyMapScreen.observationLocation(sensors),
                                      initial: navigation.state.state(for: screen)) { text, category in
                    navigation.updateScreen(screen) { state in
                        state.setQuery(text)
                        state.setFilters(NavigationID(category.rawValue).map { [$0] } ?? [])
                    }
                } open: { id in
                    let destination: RouteKind = kind == .skySearch ? .skyObject : .catalogObject
                    if let route = ObservationRoute(destination, reference: .object(id)) {
                        navigation.request(.push(route), originatingAt: screen)
                    }
                }
            }
            .padding(DesignTokens.Spacing.screenInset)
        }
    }

    private func searchHeader(_ title: String, screen: NavigationScreen) -> some View {
        DesignPageHeader(title: title, backTitle: language.text(.commonBack)) {
            navigation.request(.pop, originatingAt: screen)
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
        if ProcessInfo.processInfo.arguments.contains("--dev08-rtl") ||
            (navigation.previews && ProcessInfo.processInfo.arguments.contains("--dev02-rtl")) { return .rightToLeft }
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

#if DEBUG
private enum StorageSmokePhase: String { case seed, read }

private struct StorageSmokeView: View {
    let id: StorageID
    let phase: StorageSmokePhase
    @State private var report = "Checking storage"

    var body: some View {
        Text(report)
            .accessibilityIdentifier("dev04.storage.report")
            .task {
                let result: String
                do {
                    result = try await Task.detached { try await run() }.value
                } catch let failure as StorageError {
                    result = "DEV04 storage error \(failure)"
                } catch {
                    result = "DEV04 storage error"
                }
                report = result
                print(result)
            }
    }

    private nonisolated func run() async throws -> String {
        let manager = FileManager.default
        let support = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                      appropriateFor: nil, create: true)
        let root = support.appendingPathComponent("DEV04-Fixture-" + id.value, isDirectory: true)
        if phase == .seed {
            try manager.createDirectory(at: root, withIntermediateDirectories: false)
        }
        let store = try UserStorage(locations: StorageLocations(support: root, caches: root, temporary: root))
        let observation = try StoredObservation(id: id, objectID: nil, objectLabel: nil,
                                               observedAt: Date(timeIntervalSince1970: 0),
                                               timeZone: TimeZone(secondsFromGMT: 0)!, notes: "DEV04 synthetic observation")
        let payload = Data("DEV04 local fixture".utf8)
        if phase == .seed {
            try await store.saveObservation(observation)
            _ = try await store.store(payload, id: id, classification: .preserved, format: .metadata)
        }
        let report = try await store.reconcile()
        let schema = try await store.schemaVersion()
        let saved = try await store.observation(id)
        let bytes = try await store.verifiedBytes(id, maximumBytes: payload.count)
        try await store.validate()
        await store.close()
        let privateRoot = root.appendingPathComponent("StarryObservation", isDirectory: true)
        let recovery = privateRoot.appendingPathComponent("Recovery", isDirectory: true)
        let preserved = privateRoot.appendingPathComponent("Preserved", isDirectory: true)
        let keys: Set<URLResourceKey> = [.isExcludedFromBackupKey]
        let recoveryIsLocal = try recovery.resourceValues(forKeys: keys).isExcludedFromBackup == true
        let preservedIsBackedUp = try preserved.resourceValues(forKeys: keys).isExcludedFromBackup == false
        let published = preserved.appendingPathComponent(id.value + ".payload")
        let fileIsBackedUp = try published.resourceValues(forKeys: keys).isExcludedFromBackup == false
        guard report.quarantined == 0, report.missing == 0, saved == observation, bytes == payload, schema == 3
              else { return "DEV04 storage failed readback" }
        guard recoveryIsLocal, preservedIsBackedUp, fileIsBackedUp
              else { return "DEV04 storage failed backup policy" }
        #if !targetEnvironment(simulator)
        let protection = try manager.attributesOfItem(atPath: recovery.path)[.protectionKey] as? String
        guard protection == FileProtectionType.completeUntilFirstUserAuthentication.rawValue
              else { return "DEV04 storage failed hardware file protection attribute" }
        #endif
        if phase == .read { try manager.removeItem(at: root) }
        let capabilities = try SQLiteCapabilities.probe()
        return "DEV04 storage \(phase.rawValue) PASS sqlite=\(capabilities.version) fts5=\(capabilities.fts5)"
    }
}
#endif

#if DEBUG
private struct AstronomyDiagnosticView: View {
    @State private var summary = "Calculating DEV05 reference"
    @State private var details: [String] = []
    @State private var detail = "Moon"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Astronomy diagnostic").font(.headline)
                Text(summary).accessibilityIdentifier("dev05.astronomy.report")
                Button(detail == "Moon" ? "Show Sun" : "Show Moon") {
                    detail = detail == "Moon" ? "Sun" : "Moon"
                }
                .accessibilityIdentifier("dev05.astronomy.switch")
                ForEach(details.filter { !$0.hasPrefix(detail == "Moon" ? "Sun " : "Moon ") }, id: \.self) {
                    Text($0).font(.body.monospacedDigit())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .task {
            do {
                let result = try await Task.detached(priority: .userInitiated) { try Self.exercise() }.value
                summary = result.summary
                details = result.details
                print(result.summary)
            } catch {
                summary = "DEV05 astronomy FAIL"
                print(summary)
            }
        }
    }

    private nonisolated static func exercise() throws -> (summary: String, details: [String]) {
        let time = try AstronomyTime.utc(year: 2026, month: 12, day: 12)
        let observer = try ObserverLocation(latitudeDegrees: 35.6895, longitudeDegrees: 139.6917,
                                            ellipsoidalHeightMeters: 40, source: .fixture)
        let bodies = try OfflineAstronomy.solarSystem(at: time, observer: observer, refraction: .standardAtmosphere)
        let sun = bodies.first { $0.body == .sun }
        let moon = bodies.first { $0.body == .moon }
        let sunReference = try HorizonDirection(altitudeDegrees: 20.787193365, azimuthDegrees: 142.046872802)
        let moonReference = try HorizonDirection(altitudeDegrees: -2.808490509, azimuthDegrees: 118.686832646)
        guard bodies.count == 10, let sun, let moon,
              let sunError = sun.airlessHorizon?.separationDegrees(from: sunReference), sunError * 3600 <= 60,
              let moonError = moon.airlessHorizon?.separationDegrees(from: moonReference), moonError * 3600 <= 60
        else { throw AstronomyError.invalidCoordinates }
        let clock = ContinuousClock()
        let track = try StellarObservation(time: time, observer: observer)
        let star = try StellarAstrometry(id: NavigationID("synthetic:benchmark")!, icrs: moon.equatorOfDate,
                                         epochJulianYearTT: 2000, provenance: "Debug synthetic workload")
        let start = clock.now
        var count = 0
        for _ in 0..<5 {
            try track.forEachPosition(in: repeatElement(star, count: 133_000)) { _ in count += 1 }
        }
        let timing = start.duration(to: clock.now).components
        let milliseconds = Double(timing.seconds) * 1000 + Double(timing.attoseconds) / 1e15
        guard count == 665_000 else { throw AstronomyError.invalidCoordinates }
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let summary = "DEV05 astronomy PASS bodies=10 streamed=\(count) ms=\(Int(milliseconds)) peakRSS=\(usage.ru_maxrss)"
        let sunset = try OfflineAstronomy.event(.riseSet(.setting), for: .sun, from: time,
                                                until: time.instant.addingTimeInterval(86_400), observer: observer)
        let sunsetUTC: String
        if case .found(let instant) = sunset { sunsetUTC = ObservationDisplay.utc(instant) } else { sunsetUTC = "unavailable" }
        func displayAngle(_ degrees: Double?) -> String {
            degrees.map { String(format: "%.5f°", $0) } ?? "undefined"
        }
        let details = [
            "Tokyo reference, \(ObservationDisplay.utc(time.instant))",
            "Sun RA \(sun.equatorOfDate.rightAscensionDegrees)° Dec \(sun.equatorOfDate.declinationDegrees)°",
            "Sun az \(displayAngle(sun.airlessHorizon?.azimuthDegrees)) altitude \(displayAngle(sun.airlessHorizon?.altitudeDegrees))",
            "Sun standard apparent altitude \(sun.refractedAltitudeDegrees.map { String($0) } ?? "unavailable")",
            "Moon RA \(moon.equatorOfDate.rightAscensionDegrees)° Dec \(moon.equatorOfDate.declinationDegrees)°",
            "Moon az \(displayAngle(moon.airlessHorizon?.azimuthDegrees)) altitude \(displayAngle(moon.airlessHorizon?.altitudeDegrees))",
            "Moon standard apparent altitude \(moon.refractedAltitudeDegrees.map { String($0) } ?? "unavailable")",
            "Next standard sunset \(sunsetUTC)",
            AstronomyAccuracyMetadata.modelVersion
        ]
        return (summary, details)
    }
}
#endif
