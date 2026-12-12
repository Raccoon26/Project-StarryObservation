import Foundation

public enum CelestialCategory: String, CaseIterable, Hashable, Sendable {
    case all, solarSystem, star, constellation, galaxy, nebula, cluster, deepSky
    case meteorShower, comet, minorPlanet, artificialSatellite, naturalSatellite, phenomenon

    var catalogKind: CatalogObjectKind? {
        switch self {
        case .star: .star
        case .constellation: .constellation
        case .deepSky: .deepSky
        case .meteorShower: .meteorShower
        case .comet: .comet
        case .minorPlanet: .minorPlanet
        case .artificialSatellite: .artificialSatellite
        case .naturalSatellite: .naturalSatellite
        case .phenomenon: .phenomenon
        default: nil
        }
    }

    var searchesCatalog: Bool { self == .all || catalogKind != nil }
    var includesSolarSystem: Bool { self == .all || self == .solarSystem }

    init(kind: CatalogObjectKind) {
        self = Self(rawValue: kind.rawValue) ?? .solarSystem
    }
}

public enum CelestialMatch: Int, Comparable, Sendable {
    case identifier, officialName, alias, prefix, substring, browse

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum CelestialSearchError: Error, Equatable, Sendable {
    case invalidQuery, invalidPage, invalidCursor, invalidCatalog
}

/// Parsing produces a lookup key. Only CatalogIdentity may resolve a cross-catalog claim.
public extension CatalogDesignation {
    static func parseSearch(_ text: String) -> Self? {
        guard text.utf8.count <= 256,
              !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        let folded = text.folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let expression = #/^(messier|ngc|hip|hd|hr|gj|ic|m) *([0-9]+)([.][0-9]+)?([a-z]?(?:[ /-][a-z0-9]+)*)$/#
        guard let match = folded.trimmingCharacters(in: .whitespaces).wholeMatch(of: expression) else { return nil }
        let stripped = match.2.drop(while: { $0 == "0" })
        guard match.3 == nil || match.1 == "gj" else { return nil }
        let number = (stripped.isEmpty ? "0" : String(stripped)) + (match.3 ?? "") + match.4
        return Self(namespace: match.1 == "messier" ? "M" : String(match.1), number: number)
    }

    var displayName: String { namespace + (namespace == "M" ? "" : " ") + normalized.uppercased() }
}

public struct CelestialQuery: Equatable, Sendable {
    public let text: String
    public let locale: String
    public let category: CelestialCategory
    public let magnitude: ClosedRange<Double>?
    public let allowsSubstring: Bool

    public init(_ text: String, locale: String, category: CelestialCategory = .all,
                magnitude: ClosedRange<Double>? = nil, allowsSubstring: Bool = true) throws {
        guard text.utf8.count <= 256, !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              let canonical = LocaleRegistry.standard.canonicalID(locale),
              magnitude.map({ $0.lowerBound.isFinite && $0.upperBound.isFinite }) != false else {
            throw CelestialSearchError.invalidQuery
        }
        self.text = text.trimmingCharacters(in: .whitespaces)
        self.locale = canonical
        self.category = category
        self.magnitude = magnitude
        self.allowsSubstring = allowsSubstring
    }
}

public struct CelestialHit: Identifiable, Equatable, Sendable {
    public let id: NavigationID
    public let name: String
    public let designation: String?
    public let category: CelestialCategory
    public let match: CelestialMatch
    public let body: SolarSystemBody?
    public let magnitude: Double?

    public init(id: NavigationID, name: String, designation: String? = nil, category: CelestialCategory,
                match: CelestialMatch, body: SolarSystemBody? = nil, magnitude: Double? = nil) {
        self.id = id
        self.name = name
        self.designation = designation
        self.category = category
        self.match = match
        self.body = body
        self.magnitude = magnitude
    }

    public var order: CelestialOrder { CelestialOrder(match: match, id: id) }
}

public struct CelestialOrder: Comparable, Sendable {
    public let match: CelestialMatch
    public let id: NavigationID

    public init(match: CelestialMatch, id: NavigationID) { self.match = match; self.id = id }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.match, lhs.id.value) < (rhs.match, rhs.id.value)
    }
}

public struct CatalogRevision: Hashable, Sendable {
    public let version: String
    public let sha256: String

    /// The catalog distribution layer supplies an independently verified digest.
    public init(_ manifest: CatalogManifest) throws {
        try manifest.validate(production: manifest.review != .synthetic)
        version = manifest.dataVersion
        sha256 = manifest.fileSHA256
    }
}

public enum SearchAvailability: Equatable, Sendable {
    case unavailable, licensed(CatalogRevision), synthetic(CatalogRevision)
}

public struct CatalogSearchBatch: Sendable {
    public let hits: [CelestialHit]
    public let identity: CatalogIdentity

    public init(hits: [CelestialHit], identity: CatalogIdentity) {
        self.hits = hits
        self.identity = identity
    }
}

public protocol CelestialSearchProvider: Sendable {
    var availability: SearchAvailability { get }
    var categories: Set<CelestialCategory> { get }
    func search(_ query: CelestialQuery, after: CelestialOrder?, limit: Int) async throws -> CatalogSearchBatch
    func object(_ id: NavigationID, locale: String) async throws -> CelestialHit?
}

public struct SearchCursor: Sendable, Equatable {
    fileprivate let query: CelestialQuery
    fileprivate let availability: SearchAvailability
    fileprivate let order: CelestialOrder
}

public struct CelestialPage: Sendable {
    public let hits: [CelestialHit]
    public let next: SearchCursor?
    public let catalogAvailable: Bool
    public let identity: CatalogIdentity
}

public struct CelestialSearchEngine: Sendable {
    private let provider: (any CelestialSearchProvider)?

    public init() { provider = nil }

    public init(licensed provider: any CelestialSearchProvider) throws {
        guard case .licensed = provider.availability else { throw CelestialSearchError.invalidCatalog }
        self.provider = provider
    }

    // Only package tests and tooling can use synthetic providers.
    init(fixture provider: any CelestialSearchProvider) { self.provider = provider }

    public func search(_ query: CelestialQuery, after cursor: SearchCursor? = nil,
                       limit: Int = 24) async throws -> CelestialPage {
        guard (1...100).contains(limit) else { throw CelestialSearchError.invalidPage }
        let availability = provider?.availability ?? .unavailable
        if let cursor, cursor.query != query || cursor.availability != availability {
            throw CelestialSearchError.invalidCursor
        }
        try Task.checkCancellation()
        let catalogAvailable = provider.map { !($0.categories.isEmpty) &&
            (query.category == .all || $0.categories.contains(query.category)) } ?? false
        let external: CatalogSearchBatch
        if let provider, catalogAvailable {
            external = try await provider.search(query, after: cursor?.order, limit: limit + 1)
        } else {
            external = CatalogSearchBatch(hits: [], identity: .unknown)
        }
        var matches = [NavigationID: CelestialHit]()
        for hit in Self.solarHits(query) + external.hits.filter({ Self.validExternalID($0.id, in: availability) }) {
            if let cursor, hit.order <= cursor.order { continue }
            if let existing = matches[hit.id], existing.order <= hit.order { continue }
            matches[hit.id] = hit
        }
        let ordered = matches.values.sorted { $0.order < $1.order }
        let page = Array(ordered.prefix(limit))
        try Task.checkCancellation()
        return CelestialPage(hits: page, next: ordered.count > limit ? page.last.map {
            SearchCursor(query: query, availability: availability, order: $0.order)
        } : nil, catalogAvailable: catalogAvailable, identity: external.identity)
    }

    public func object(_ id: NavigationID, locale: String) async throws -> CelestialHit? {
        if let body = SolarSystemBody(navigationID: id) { return Self.solarHit(body, locale: locale, match: .browse) }
        guard let provider, Self.validExternalID(id, in: provider.availability) else { return nil }
        return try await provider.object(id, locale: locale)
    }

    private static func validExternalID(_ id: NavigationID, in availability: SearchAvailability) -> Bool {
        if id.value.hasPrefix("solar:") { return false }
        if case .synthetic = availability { return true }
        return !id.value.hasPrefix("synthetic:") && !id.value.hasPrefix("fx:")
    }

    private static func solarHits(_ query: CelestialQuery) -> [CelestialHit] {
        guard query.category.includesSolarSystem, query.magnitude == nil else { return [] }
        return SolarSystemBody.allCases.compactMap { body in
            let match: CelestialMatch
            if query.text.isEmpty { match = .browse }
            else if query.text == body.navigationID.value { match = .identifier }
            else {
                let matches = names[body, default: [:]].compactMap { locale, spelling -> CelestialMatch? in
                    let alias = CatalogAlias(objectID: body.navigationID, language: locale, spelling: spelling)
                    let key = LocaleSearch.normalized(query.text, language: locale)
                    guard !key.isEmpty else { return nil }
                    if alias.searchText == key { return .officialName }
                    if alias.searchText.hasPrefix(key) { return .prefix }
                    if query.allowsSubstring, key.count >= 2, alias.searchText.contains(key) { return .substring }
                    return nil
                }
                guard let best = matches.min() else { return nil }
                match = best
            }
            return solarHit(body, locale: query.locale, match: match)
        }
    }

    private static func solarHit(_ body: SolarSystemBody, locale: String, match: CelestialMatch) -> CelestialHit {
        let names = names[body, default: [:]]
        let name = LocaleRegistry.standard.fallbackIDs(for: locale).lazy.compactMap { names[$0] }.first
        return CelestialHit(id: body.navigationID, name: name ?? body.rawValue, category: .solarSystem, match: match, body: body)
    }

    private static let names: [SolarSystemBody: [String: String]] = [
        .sun: ["ja": "太陽", "ko": "태양", "en": "Sun", "zh-Hans": "太阳", "zh-Hant": "太陽"],
        .moon: ["ja": "月", "ko": "달", "en": "Moon", "zh-Hans": "月球", "zh-Hant": "月球"],
        .mercury: ["ja": "水星", "ko": "수성", "en": "Mercury", "zh-Hans": "水星", "zh-Hant": "水星"],
        .venus: ["ja": "金星", "ko": "금성", "en": "Venus", "zh-Hans": "金星", "zh-Hant": "金星"],
        .mars: ["ja": "火星", "ko": "화성", "en": "Mars", "zh-Hans": "火星", "zh-Hant": "火星"],
        .jupiter: ["ja": "木星", "ko": "목성", "en": "Jupiter", "zh-Hans": "木星", "zh-Hant": "木星"],
        .saturn: ["ja": "土星", "ko": "토성", "en": "Saturn", "zh-Hans": "土星", "zh-Hant": "土星"],
        .uranus: ["ja": "天王星", "ko": "천왕성", "en": "Uranus", "zh-Hans": "天王星", "zh-Hant": "天王星"],
        .neptune: ["ja": "海王星", "ko": "해왕성", "en": "Neptune", "zh-Hans": "海王星", "zh-Hant": "海王星"],
        .pluto: ["ja": "冥王星", "ko": "명왕성", "en": "Pluto", "zh-Hans": "冥王星", "zh-Hant": "冥王星"]
    ]
}

public extension SolarSystemBody {
    var navigationID: NavigationID { NavigationID("solar:" + rawValue)! }

    init?(navigationID: NavigationID) {
        guard navigationID.value.hasPrefix("solar:") else { return nil }
        self.init(rawValue: String(navigationID.value.dropFirst("solar:".count)))
    }
}
