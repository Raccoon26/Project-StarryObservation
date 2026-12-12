import StarryCore
import SwiftUI
import UIKit

struct SkyMapScreen: View {
    @ObservedObject var sensors: DeviceSensorCoordinator
    let language: AppLanguage
    let active: Bool
    var provider: any SkyCatalogProvider = UnavailableSkyCatalog()
    var focusedID: NavigationID?
    var favorites: SearchFavorites?

    @AppStorage("starry.direction.manual") private var manual = ManualOrientation.initial
    @AppStorage("starry.sky.options") private var preferences = SkyPreferences()
    @AppStorage("starry.sky.time") private var savedTime = 0.0
    @ScaledMetric(relativeTo: .caption) private var labelSize = DesignTokens.Typography.caption
    @Environment(\.designTheme) private var theme
    @Environment(\.designColors) private var colors
    @Environment(\.designHitTarget) private var hitTarget
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicType

    @State private var scene = SkyScene.horizonOnly
    @State private var selected: NavigationID?
    @State private var sceneEpoch = 0
    @State private var timeShown = Date()
    @State private var failed = false
    @State private var showsBodies = false
    @State private var drag: ManualOrientation?
    @State private var dragOrigin: ManualOrientation?
    @State private var manualViewportOverride = false
    @State private var zoom = 1.0
    @State private var worker = SkyMapWorker()
    @State private var focusCenter: ManualOrientation?

    private var tracked: DevicePose? {
        guard focusedID == nil, !manualViewportOverride, observer?.latitudeDegrees.magnitude != 90 else { return nil }
        return SkyDirection.trackedPose(sensors.displayedPose, quality: sensors.quality, manual: sensors.manualSelected)
    }

    static func observationLocation(_ sensors: DeviceSensorCoordinator) -> ObserverLocation? {
        #if DEBUG
        if let preview = Self.preview { return preview }
        #endif
        return sensors.manualObserver ?? sensors.deviceSkyObserver
    }

    static func observationTime(_ savedTime: Double) -> Date? {
        #if DEBUG
        if Self.preview != nil, savedTime == 0 {
            return try? AstronomyTime.utc(year: 2025, month: 1, day: 15, hour: 9).instant
        }
        #endif
        guard savedTime.isFinite, savedTime != 0 else { return nil }
        let date = Date(timeIntervalSince1970: savedTime)
        return (AstronomyTime.start..<AstronomyTime.end).contains(date) ? date : nil
    }

    private var observer: ObserverLocation? { Self.observationLocation(sensors) }
    private var fixedTime: Date? { Self.observationTime(savedTime) }

    private var currentPreferences: SkyPreferences {
        var shown = preferences.zoomed(by: zoom)
        if focusedID != nil {
            shown.categories.insert(.solarSystem)
            shown.belowHorizon = true
        }
        return shown
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            if let focusedID, let body = SolarSystemBody(navigationID: focusedID) {
                if body == .sun {
                    DesignCard {
                        DesignStatePanel(status: .warning, title: language.text(.searchSunWarning))
                            .accessibilityIdentifier("search.sunWarning")
                    }
                }
                if let favorites {
                    FavoriteControl(id: focusedID, name: language.text(body.message),
                                    language: language, favorites: favorites)
                }
                if let selectedObject { details(selectedObject) }
            }
            if focusedID == nil, scene.catalog.availability == .unavailable {
                DesignCard {
                    DesignStatePanel(status: .unavailable, title: language.text(.skyCatalogUnavailable))
                        .accessibilityIdentifier("shell.status")
                }
            }
            toolbar
            GeometryReader { geometry in
                let pose = tracked ?? (drag ?? focusCenter ?? manual).pose
                let viewport = SkyViewport(width: geometry.size.width, height: geometry.size.height,
                                           fieldOfView: currentPreferences.fieldOfView,
                                           kind: preferences.projection, pose: pose,
                                           screen: tracked == nil ? .portrait : sensors.screen)
                SkyMapSurface(scene: scene, epoch: sceneEpoch, viewport: viewport, options: currentPreferences,
                              selected: selected, titles: titles, labelSize: labelSize, select: select)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
                    .overlay {
                        RoundedRectangle(cornerRadius: DesignTokens.Radius.card)
                            .strokeBorder(colors.border).allowsHitTesting(false)
                    }
                    .contentShape(Rectangle())
                    .gesture(panning(width: geometry.size.width, height: geometry.size.height))
                    .simultaneousGesture(zooming)
            }
            .frame(height: dynamicType.isAccessibilitySize ? 244 : 326)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(language.text(.sky))
            .accessibilityValue(angle(currentPreferences.fieldOfView))
            .accessibilityIdentifier("sky.map")
            controls
            if focusedID == nil, let object = selectedObject { details(object) }
            displayOptions
            if !scene.bodies.isEmpty { bodyPicker }
            DirectionControls(sensors: sensors, language: language, sun: scene.bodies.first { $0.body == .sun }?.direction)
        }
        .task(id: ActiveSkyContext(active: active, observer: observer, fixedTime: fixedTime, powerSaving: theme == .powerSaving)) {
            await updateScene(ActiveSkyContext(active: active, observer: observer, fixedTime: fixedTime,
                                               powerSaving: theme == .powerSaving))
        }
    }

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                HStack { timeLabel; Spacer(minLength: 8); if focusedID == nil { modeButton } }
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    timeLabel
                    if focusedID == nil { modeButton }
                }
            }
            Text(language.text(referenceKey))
                .designFont(.secondary)
                .foregroundStyle(colors.textSecondary)
                .accessibilityIdentifier("sky.reference")
            if scene.time == nil || scene.usesPolarMeridian || failed {
                Text(failed ? language.text(.skyTimeUnavailable)
                     : scene.usesPolarMeridian ? language.text(.skyPolarMeridian) : language.text(.skyLocationRequired))
                    .designFont(.secondary)
                    .foregroundStyle(colors.textSecondary)
                    .accessibilityIdentifier("sky.context")
            } else if let observer {
                Text((observer.source == .device ? language.text(.skyDeviceObserver) : language.text(.skyManualObserver)))
                    .designFont(.secondary)
                    .foregroundStyle(colors.textSecondary)
            }
            #if DEBUG
            if Self.preview != nil {
                Text(verbatim: "DEV07 preview • fixed observer • geometric positions")
                    .designFont(.caption)
                    .accessibilityIdentifier("sky.preview")
            }
            #endif
        }
    }

    private var modeButton: some View {
        Button(sensors.manualSelected || manualViewportOverride
               ? language.text(.directionAutomatic) : language.text(.directionManual)) {
            if manualViewportOverride {
                manualViewportOverride = false
            } else if sensors.manualSelected {
                sensors.chooseManual(false)
            } else {
                takeManualControl()
            }
        }
        .buttonStyle(DesignActionStyle(kind: .chip))
        .accessibilityIdentifier("direction.mode")
    }

    private var referenceKey: MessageKey {
        switch tracked?.reference {
        case .trueNorth: return .directionTrueNorth
        case .manuallyAligned: return .directionAligned
        default: break
        }
        guard !manualViewportOverride, !sensors.manualSelected else { return .directionManual }
        return switch sensors.displayedPose?.reference {
        case .magneticNorth: .skyMagneticFallback
        case .relative: .skyRelativeFallback
        default: .directionManual
        }
    }

    private var timeLabel: some View {
        Text(timeShown, format: .dateTime.month(.abbreviated).day().hour().minute().locale(locale))
            .designFont(.secondary)
            .foregroundStyle(colors.textSecondary)
            .accessibilityIdentifier("sky.time")
    }

    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DesignTokens.Spacing.sm) { fieldOfView; Spacer(minLength: 4); zoomButtons }
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) { fieldOfView; zoomButtons }
        }
    }

    private var fieldOfView: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(language.text(.skyFOV)).designFont(.caption)
            Text(angle(currentPreferences.fieldOfView))
                .designFont(.metric)
                .accessibilityIdentifier("sky.fov")
        }
        .accessibilityElement(children: .contain)
    }

    private var zoomButtons: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            iconButton("minus", language.text(.skyZoomOut), id: "sky.zoomOut") { preferences = preferences.zoomed(by: 0.8) }
            iconButton("plus", language.text(.skyZoomIn), id: "sky.zoomIn") { preferences = preferences.zoomed(by: 1.25) }
            iconButton("arrow.counterclockwise", language.text(.directionReset), id: "sky.reset") {
                takeManualControl()
                if focusedID != nil { focusCenter = .initial }
                else { manual = .initial }
                preferences.fieldOfView = SkyPreferences().fieldOfView
                selected = nil
            }
        }
    }

    private func iconButton(_ icon: String, _ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .accessibilityLabel(title)
                .frame(minHeight: max(0, hitTarget - 16))
        }
        .buttonStyle(DesignActionStyle(kind: .chip))
        .accessibilityIdentifier(id)
    }

    private var displayOptions: some View {
        DesignCard {
            DisclosureGroup(language.text(.skyOptions)) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    Picker(language.text(.skyProjection), selection: $preferences.projection) {
                        Text(language.text(.skyWide)).tag(SkyProjectionKind.stereographic)
                        Text(language.text(.skyPerspective)).tag(SkyProjectionKind.perspective)
                    }
                    .accessibilityIdentifier("sky.projection")
                    Toggle(language.text(.skyBelow), isOn: $preferences.belowHorizon)
                        .accessibilityIdentifier("sky.below")
                    Toggle(language.text(.skyGrid), isOn: $preferences.grid)
                    Toggle(language.text(.skyLabels), isOn: $preferences.labels)
                    ForEach(SkyCategory.allCases, id: \.self) { category in
                        Toggle(categoryTitle(category), isOn: Binding(
                            get: { preferences.categories.contains(category) },
                            set: { enabled in
                                if enabled { preferences.categories.insert(category) }
                                else { preferences.categories.remove(category) }
                            }))
                    }
                    Stepper(value: $preferences.magnitudeLimit, in: -2...12, step: 0.5) {
                        VStack(alignment: .leading) {
                            Text(language.text(.skyMagnitude))
                            Text(preferences.magnitudeLimit.formatted(.number.locale(locale)))
                        }
                    }
                    DatePicker(language.text(.skyTime), selection: Binding(
                        get: { fixedTime ?? min(max(timeShown, AstronomyTime.start), AstronomyTime.end - 1) },
                        set: { savedTime = $0.timeIntervalSince1970 }),
                        in: AstronomyTime.start...(AstronomyTime.end - 1))
                    Button(language.text(.skyNow)) { savedTime = 0 }
                        .buttonStyle(DesignActionStyle())
                }
                .padding(.vertical, DesignTokens.Spacing.sm)
            }
            .designFont(.body)
        }
    }

    private var bodyPicker: some View {
        DesignCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Button {
                    showsBodies.toggle()
                } label: {
                    Label(language.text(.skyBodies), systemImage: showsBodies ? "chevron.down" : "chevron.forward")
                }
                .buttonStyle(DesignActionStyle(kind: .chip))
                .accessibilityAddTraits(showsBodies ? .isSelected : [])
                .accessibilityIdentifier("sky.bodies")
                if showsBodies {
                    bodyChoices
                }
            }
        }
    }

    private var bodyChoices: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            ForEach(scene.bodies.filter {
                preferences.categories.contains(.solarSystem) &&
                    (preferences.belowHorizon || $0.direction.altitudeDegrees >= 0)
            }, id: \.id) { object in
                Button(objectTitle(object)) {
                    select(object)
                    if let azimuth = object.direction.azimuthDegrees ?? (abs(object.direction.altitudeDegrees) == 90
                                                                            ? manual.azimuthDegrees : nil),
                       let center = try? ManualOrientation(azimuthDegrees: azimuth, altitudeDegrees: object.direction.altitudeDegrees) {
                        takeManualControl()
                        manual = center
                    }
                }
                .buttonStyle(DesignActionStyle())
                .accessibilityIdentifier("sky.body." + object.id.value)
            }
        }
        .padding(.vertical, DesignTokens.Spacing.sm)
    }

    private var selectedObject: SkyObject? {
        guard let selected, let object = scene.object(withID: selected),
              currentPreferences.categories.contains(object.category),
              currentPreferences.belowHorizon || object.direction.altitudeDegrees >= 0
        else { return nil }
        return object
    }

    private func details(_ object: SkyObject) -> some View {
        DesignCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                DesignSectionHeader(title: objectTitle(object), symbol: "scope")
                    .accessibilityIdentifier("sky.selection")
                Text(language.text(.skyCalculated)).designFont(.secondary)
                if let body = object.body, body != .sun,
                   let sun = scene.bodies.first(where: { $0.body == .sun }),
                   let separation = object.direction.separationDegrees(from: sun.direction), separation <= 15 {
                    DesignStatePanel(status: .warning, title: language.text(.searchSolarReview))
                        .accessibilityIdentifier("search.solarReview")
                }
                if focusedID == nil, let favorites {
                    FavoriteControl(id: object.id, name: objectTitle(object), language: language, favorites: favorites)
                }
                if object.body == .sun && focusedID == nil {
                    DesignStatePanel(status: .warning, title: language.text(.directionSunWarning))
                        .accessibilityIdentifier("sky.solarSafety")
                }
                LabeledContent(language.text(.directionAzimuth),
                               value: object.direction.azimuthDegrees.map(angle) ?? language.text(.directionUndefined))
                LabeledContent(language.text(.directionAltitude), value: angle(object.direction.altitudeDegrees))
                Text(object.direction.altitudeDegrees >= 0 ? language.text(.skyAboveStatus) : language.text(.skyBelowStatus))
                    .designFont(.secondary)
            }
        }
    }

    private func select(_ object: SkyObject?) { selected = object?.id }

    private func angle(_ number: Double) -> String {
        number.formatted(.number.locale(locale).precision(.fractionLength(0...1))) + "°"
    }

    private func takeManualControl() {
        guard focusedID == nil else { return }
        if observer?.source == .device && !sensors.manualSelected {
            manualViewportOverride = true
        } else if !sensors.manualSelected {
            sensors.chooseManual(true)
        }
    }

    private func panning(width: Double, height: Double) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                let inset = 8.0
                let start = value.startLocation
                guard width > 2 * inset, height > 2 * inset,
                      (inset...(width - inset)).contains(start.x),
                      (inset...(height - inset)).contains(start.y) else { return }
                if dragOrigin == nil {
                    let pointing = tracked?.pointing
                    let origin = focusCenter ?? manual
                    dragOrigin = (try? ManualOrientation(azimuthDegrees: pointing?.azimuthDegrees ?? origin.azimuthDegrees,
                                                         altitudeDegrees: pointing?.altitudeDegrees ?? origin.altitudeDegrees)) ?? origin
                }
                let degreesPerPoint = currentPreferences.fieldOfView / min(width, height)
                drag = try? (dragOrigin ?? manual).moving(azimuth: -Double(value.translation.width) * degreesPerPoint,
                                          altitude: Double(value.translation.height) * degreesPerPoint)
                takeManualControl()
            }
            .onEnded { _ in
                if let drag {
                    if focusedID != nil { focusCenter = drag }
                    else { manual = drag }
                }
                drag = nil
                dragOrigin = nil
            }
    }

    private var zooming: some Gesture {
        MagnifyGesture()
            .onChanged { value in zoom = Double(value.magnification) }
            .onEnded { value in preferences = preferences.zoomed(by: Double(value.magnification)); zoom = 1 }
    }

    private func updateScene(_ context: ActiveSkyContext) async {
        if context.active {
            scene = .horizonOnly
            sceneEpoch += 1
            failed = false
        }
        guard context.active else { return }
        repeat {
            let date = context.fixedTime ?? Date()
            timeShown = date
            if let observer = context.observer, observer.measuredAt.map({ (-1...300).contains(Date().timeIntervalSince($0)) }) ?? true {
                do {
                    let time = try AstronomyTime(date)
                    let newScene = try await worker.scene(at: time, observer: observer, provider: provider)
                    try Task.checkCancellation()
                    scene = newScene
                    if let focusedID, let target = newScene.object(withID: focusedID), selected == nil {
                        selected = focusedID
                        let azimuth = target.direction.azimuthDegrees ?? manual.azimuthDegrees
                        focusCenter = try? ManualOrientation(azimuthDegrees: azimuth,
                                                            altitudeDegrees: target.direction.altitudeDegrees)
                    }
                    failed = false
                } catch {
                    guard !Task.isCancelled else { return }
                    scene = .horizonOnly
                    failed = true
                }
            } else {
                scene = .horizonOnly
            }
            sceneEpoch += 1
            if context.fixedTime != nil && context.observer?.source != .device { return }
            try? await Task.sleep(for: .seconds(context.powerSaving ? 60 : 30))
        } while !Task.isCancelled
    }

    private var titles: [String: String] {
        var names = ["north": language.text(.skyNorth), "east": language.text(.skyEast),
                     "south": language.text(.skySouth), "west": language.text(.skyWest),
                     "zenith": language.text(.skyZenith), "nadir": language.text(.skyNadir)]
        for body in scene.bodies { names[body.id.value] = objectTitle(body) }
        return names
    }

    private func objectTitle(_ object: SkyObject) -> String {
        guard let body = object.body else { return object.label ?? object.id.value }
        return language.text(body.message)
    }

    private func categoryTitle(_ category: SkyCategory) -> String {
        switch category {
        case .solarSystem: language.text(.skyBodies)
        case .star: language.text(.skyStars)
        case .constellation: language.text(.skyConstellations)
        case .deepSky: language.text(.skyDeepSky)
        }
    }

    #if DEBUG
    private static let preview: ObserverLocation? = ProcessInfo.processInfo.arguments.contains("--dev07-sky-preview")
        ? try? ObserverLocation(latitudeDegrees: 35, longitudeDegrees: 140, source: .fixture)
        : nil
    #endif
}

private struct ActiveSkyContext: Equatable {
    let active: Bool
    let observer: ObserverLocation?
    let fixedTime: Date?
    let powerSaving: Bool
}

private actor SkyMapWorker {
    func scene(at time: AstronomyTime, observer: ObserverLocation, provider: any SkyCatalogProvider) async throws -> SkyScene {
        let snapshot = try? await provider.snapshot(at: time, observer: observer)
        try Task.checkCancellation()
        let catalog = snapshot?.availability == .synthetic ? nil : snapshot
        return try SkyScene(time: time, observer: observer, catalog: catalog ?? .unavailable)
    }

    func project(scene: SkyScene, request: SkyFrameRequest, sizes: [String: SkyPoint]) throws -> SkyFrame? {
        guard let viewport = request.viewport else { return nil }
        return try SkyRenderer.frame(scene: scene, viewport: viewport, options: request.options, titles: request.titles,
                                     labelSizes: sizes, selected: request.selected, defaultLabelSize: request.labelSize)
    }
}

private struct SkyFrameRequest: Equatable {
    let epoch: Int
    let viewport: SkyViewport?
    let options: SkyPreferences
    let selected: NavigationID?
    let titles: [String: String]
    let labelSize: CGFloat
}

private struct SkyMapSurface: View {
    let scene: SkyScene
    let epoch: Int
    let viewport: SkyViewport?
    let options: SkyPreferences
    let selected: NavigationID?
    let titles: [String: String]
    let labelSize: CGFloat
    let select: (SkyObject?) -> Void

    @Environment(\.designHitTarget) private var hitTarget
    @State private var worker = SkyMapWorker()
    @State private var focusCenter: ManualOrientation?
    @State private var frame: SkyFrame?
    @State private var frameEpoch: Int?

    var body: some View {
        let request = SkyFrameRequest(epoch: epoch, viewport: viewport, options: options, selected: selected,
                                      titles: titles, labelSize: labelSize)
        let shown = frameEpoch == epoch ? frame : nil
        SkyCanvas(frame: shown, selected: selected, labelSize: labelSize)
            .contentShape(Rectangle())
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                select(shown?.closest(to: SkyPoint(x: tap.location.x, y: tap.location.y), radius: hitTarget / 2))
            })
            .task(id: request) {
                let font = UIFont.systemFont(ofSize: labelSize, weight: .medium)
                let sizes = Dictionary(uniqueKeysWithValues: Set(titles.values).map { title in
                    let measured = (title as NSString).size(withAttributes: [.font: font])
                    return (title, SkyPoint(x: measured.width + 4, y: measured.height + 2))
                })
                let rendered = try? await worker.project(scene: scene, request: request, sizes: sizes)
                guard !Task.isCancelled else { return }
                frame = rendered
                frameEpoch = epoch
            }
    }
}

extension SolarSystemBody {
    var message: MessageKey {
        switch self {
        case .sun: .skySun
        case .moon: .skyMoon
        case .mercury: .skyMercury
        case .venus: .skyVenus
        case .mars: .skyMars
        case .jupiter: .skyJupiter
        case .saturn: .skySaturn
        case .uranus: .skyUranus
        case .neptune: .skyNeptune
        case .pluto: .skyPluto
        }
    }
}
