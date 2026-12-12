import Foundation

public enum RootTab: String, CaseIterable, Codable, Identifiable, Sendable {
    case home, sky, capture, encyclopedia, records

    public var id: Self { self }
}

/// A source-issued ID, independent of locale and free of filenames or display text.
public struct NavigationID: Hashable, Sendable {
    public let value: String

    public init?(_ value: String) {
        guard (1...96).contains(value.utf8.count),
              value.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                  (97...122).contains($0) || $0 == 45 || $0 == 46 || $0 == 58 || $0 == 95 }) else { return nil }
        self.value = value
    }
}

public enum RouteReference: Hashable, Sendable {
    case object(NavigationID), record(NavigationID), result(NavigationID), plan(NavigationID), checkpoint(NavigationID)
}

public enum RouteKind: String, CaseIterable, Sendable {
    case recommendations, planner, tips, recentRecords, settings
    case skySearch, skyObject, guidance, ar, skyTime, skyLocation, fieldOfView
    case cameraControls, preflight, captureSettings, proCamera, longCapture, powerCapture, result, editResult, importStack
    case catalogCategories, catalogSearch, catalogObject, relatedObjects, favorites, equipmentGuide
    case recordDetail, statistics, calendar, recoverableWork, editRecord, imagePreview
    case language, display, accessibility, capturePreferences, observationAlerts, equipment, storage, backup
    case removeAds, restorePurchase, privacy, help, about
    case onboarding, permissionCamera, permissionLocation, permissionPhotos, permissionNotifications, safety

    public var tab: RootTab {
        switch self {
        case .skySearch, .skyObject, .guidance, .ar, .skyTime, .skyLocation, .fieldOfView: .sky
        case .cameraControls, .preflight, .captureSettings, .proCamera, .longCapture, .powerCapture, .result, .editResult, .importStack: .capture
        case .catalogCategories, .catalogSearch, .catalogObject, .relatedObjects, .favorites, .equipmentGuide: .encyclopedia
        case .recordDetail, .statistics, .calendar, .recoverableWork, .editRecord, .imagePreview: .records
        default: .home
        }
    }

    public var hidesDock: Bool {
        switch self {
        case .ar, .cameraControls, .proCamera, .longCapture, .powerCapture, .imagePreview, .onboarding, .safety: true
        default: false
        }
    }

    /// These destinations have a production view that can be reached without a side effect.
    public var availableInShell: Bool {
        switch self {
        case .settings, .language, .planner, .tips, .skySearch, .skyObject, .catalogSearch, .catalogObject, .favorites: true
        default: false
        }
    }

    var settingsChild: Bool {
        switch self {
        case .language, .display, .accessibility, .capturePreferences, .observationAlerts, .equipment,
             .storage, .backup, .removeAds, .restorePurchase, .privacy, .help, .about: true
        default: false
        }
    }
}

public struct ObservationRoute: Hashable, Sendable {
    public let kind: RouteKind
    public let reference: RouteReference?

    public init?(_ kind: RouteKind, reference: RouteReference? = nil) {
        let valid = switch (kind, reference) {
        case (.skyObject, .object), (.guidance, .object), (.catalogObject, .object), (.relatedObjects, .object),
             (.recordDetail, .record), (.editRecord, .record), (.imagePreview, .record), (.imagePreview, .result),
             (.result, .result), (.editResult, .result), (.recoverableWork, .checkpoint): true
        case (.skyObject, _), (.guidance, _), (.catalogObject, _), (.relatedObjects, _),
             (.recordDetail, _), (.editRecord, _), (.imagePreview, _),
             (.result, _), (.editResult, _), (.recoverableWork, _): false
        case (.preflight, .object), (.captureSettings, .object), (.planner, .plan): true
        case (_, nil): true
        default: false
        }
        guard valid else { return nil }
        self.kind = kind
        self.reference = reference
    }

    var form: PresentationForm? {
        switch kind {
        case .planner, .tips, .permissionCamera, .permissionLocation, .permissionPhotos, .permissionNotifications: .sheet
        case .onboarding, .cameraControls, .imagePreview, .safety: .fullScreen
        default: nil
        }
    }

    /// Launch restoration is opt-in per route. Modal or reference-bearing routes are excluded.
    var canRestore: Bool { (kind == .settings || kind == .language) && reference == nil }

    func mayPresent(from tab: RootTab) -> Bool {
        switch (kind, tab) {
        case (.planner, .sky), (.planner, .encyclopedia), (.permissionCamera, .sky), (.permissionCamera, .capture),
             (.permissionLocation, .sky), (.permissionPhotos, .records), (.permissionPhotos, .capture),
             (.imagePreview, .capture), (.safety, _): true
        default: form != nil && kind.tab == tab
        }
    }

    func mayPush(after parent: Self?) -> Bool {
        if kind.settingsChild { return parent?.kind == .settings }
        if parent?.kind == .settings { return false }
        return form == nil
    }
}

public enum PresentationForm: String, Sendable { case sheet, fullScreen }

public struct NavigationPresentation: Hashable, Identifiable, Sendable {
    public let route: ObservationRoute
    public let form: PresentationForm

    public var id: ObservationRoute { route }

    init?(route: ObservationRoute) {
        guard let form = route.form else { return nil }
        self.route = route
        self.form = form
    }
}

public struct NavigationScreen: Hashable, Sendable {
    public let tab: RootTab
    public let route: ObservationRoute?

    public init(tab: RootTab, route: ObservationRoute? = nil) {
        self.tab = tab
        self.route = route
    }

    var anchors: Set<String> {
        switch (tab, route?.kind) {
        case (.home, nil): ["home.header", "home.recommendation", "home.shortcuts", "home.records", "home.tips"]
        case (.home, .settings):
            ["settings.header", "settings.language", "settings.display", "settings.gloves",
             "locale.ja", "locale.ko", "locale.en", "locale.zh-Hans", "locale.zh-Hant",
             "theme.standard", "theme.nightRed", "theme.powerSaving"]
        default: []
        }
    }

    var restorationKey: String? {
        if route == nil { return tab.rawValue }
        if route?.canRestore == true && route?.kind.tab == tab { return "home." + (route?.kind.rawValue ?? "settings") }
        return nil
    }
}

/// Editable context is owned by the active session. The disk checkpoint opts in only to known UI anchors.
public struct NavigationScreenState: Equatable, Sendable {
    public enum Sort: String, CaseIterable, Sendable { case defaultOrder, name, date }

    public var selectedObject: NavigationID?
    public private(set) var query = ""
    public private(set) var filters: Set<NavigationID> = []
    public var sort: Sort = .defaultOrder
    public var day: Date?
    public var scrollAnchor: String?
    public var expanded = false
    public private(set) var draft = ""
    public private(set) var mapOptions: Set<NavigationID> = []

    public init() {}

    public mutating func setQuery(_ value: String) { query = String(value.unicodeScalars.prefix(256)) }
    public mutating func setDraft(_ value: String) { draft = String(value.unicodeScalars.prefix(1024)) }
    public mutating func setFilters(_ value: Set<NavigationID>) {
        filters = Set(value.sorted { $0.value < $1.value }.prefix(16))
    }
    public mutating func setMapOptions(_ value: Set<NavigationID>) {
        mapOptions = Set(value.sorted { $0.value < $1.value }.prefix(16))
    }
}
