import Foundation

public enum CatalogObjectKind: String, Sendable {
    case star, deepSky, constellation, sun, moon, planet, naturalSatellite
    case meteorShower, comet, minorPlanet, artificialSatellite, phenomenon
}

public struct StoredCatalogObject: Equatable, Sendable {
    public let id: NavigationID
    public let kind: CatalogObjectKind
    public let rightAscensionDegrees: Double?
    public let declinationDegrees: Double?
    public let coordinateFrame: String?
    public let epoch: String?
    public let visualMagnitude: Double?
    public let sourceID: String
}

public struct CatalogDesignation: Equatable, Sendable {
    public let namespace: String
    public let normalized: String

    public init?(namespace: String, number: String) {
        let name = namespace.uppercased()
        guard (1...24).contains(name.utf8.count),
              name.utf8.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) }),
              (1...128).contains(number.utf8.count), !number.unicodeScalars.contains(where: { $0.value < 32 }) else {
            return nil
        }
        let normalized = LocaleSearch.normalized(number, language: "en")
        guard !normalized.isEmpty else { return nil }
        self.namespace = name
        self.normalized = normalized
    }
}

public enum CatalogIdentity: Equatable, Sendable {
    case resolved(NavigationID), ambiguous, unknown
}

public struct CatalogText: Equatable, Sendable {
    public let locale: String
    public let commonName: String?
    public let localName: String?
    public let beginner: String?
    public let expert: String?
    public let translationReview: TranslationReview
    public let scientificReview: TranslationReview
    public let originalVersion: String
    public let sourceID: String
    public let citation: String?
}

public struct CatalogAliasMatch: Equatable, Sendable {
    public let alias: CatalogAlias
    public let cursor: CatalogAliasCursor
}

public struct CatalogAliasCursor: Equatable, Sendable {
    fileprivate let key: String
    fileprivate let objectID: NavigationID
    fileprivate let spelling: String
}

public struct CatalogRangeCursor: Equatable, Sendable {
    fileprivate let value: Double
    fileprivate let id: NavigationID
}

public struct CatalogRangePage: Equatable, Sendable {
    public let objects: [StoredCatalogObject]
    public let next: CatalogRangeCursor?
}

public struct CatalogManifest: Codable, Equatable, Sendable {
    public struct Source: Codable, Equatable, Sendable {
        public let name: String
        public let origin: String
        public let version: String
        public let license: String
        public let attribution: String
    }

    public enum Review: String, Codable, Sendable { case synthetic, pending, verified }
    public let schemaVersion: Int
    public let dataVersion: String
    public let createdUTC: String
    public let sources: [Source]
    public let fileSHA256: String
    public let generatorVersion: String
    public let objectCounts: [String: Int]
    public let review: Review
    public let scope: String
    public let restrictions: [String]

    /// Checks the declaration. The distribution pipeline separately checks SHA-256 against actual bytes.
    public func validate(production: Bool) throws {
        let validChecksum = fileSHA256.utf8.count == 64 && fileSHA256.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0)
        }
        guard schemaVersion == StorageSchema.catalogVersion, validChecksum,
              !dataVersion.isEmpty, !generatorVersion.isEmpty, !scope.isEmpty,
              ISO8601DateFormatter().date(from: createdUTC) != nil, !sources.isEmpty,
              sources.allSatisfy({ !$0.name.isEmpty && !$0.origin.isEmpty && !$0.version.isEmpty &&
                                    !$0.license.isEmpty && !$0.attribution.isEmpty }),
              objectCounts.allSatisfy({ CatalogObjectKind(rawValue: $0.key) != nil && $0.value >= 0 }),
              !production || (review == .verified && objectCounts.values.contains(where: { $0 > 0 })) else {
            throw StorageError.invalidInput
        }
    }
}

/// Opens an immutable-by-policy catalog (e.g. a bundled file). Holding the old actor keeps its version
/// readable while a caller activates a different, already validated file.
public actor CatalogDatabase {
    let db: SQLiteConnection
    let registry: LocaleRegistry
    var cachedSearchTrigram: Bool?
    public static let schemaVersion = StorageSchema.catalogVersion

    public init(readOnly url: URL, registry: LocaleRegistry = .standard) throws {
        guard url.isFileURL else { throw StorageError.invalidInput }
        let connection = try SQLiteConnection(path: url.path, mode: .readOnly)
        guard try StorageSchema.version(connection, id: StorageSchema.catalogID, maximum: Self.schemaVersion)
                == Self.schemaVersion else { throw StorageError.wrongDatabase }
        guard try connection.query("PRAGMA journal_mode", map: { $0[0].string }).first == "delete" else {
            throw StorageError.wrongDatabase
        }
        db = connection
        self.registry = registry
    }

    public static func open(readOnly url: URL, registry: LocaleRegistry = .standard) async throws -> CatalogDatabase {
        let task = Task.detached { try CatalogDatabase(readOnly: url, registry: registry) }
        return try await withTaskCancellationHandler(operation: { try await task.value }, onCancel: { task.cancel() })
    }

    public func close() { db.close() }

    public func validate() throws { try db.verify(full: true) }

    public func object(_ id: NavigationID) throws -> StoredCatalogObject? {
        try db.query(Self.objectFields + " FROM object o LEFT JOIN astrometry a ON a.object_id=o.id WHERE o.id=?",
                     [.text(id.value)], map: Self.objectRow).first
    }

    public func astrometry(_ id: NavigationID) throws -> CatalogAstrometry? {
        let conventions = try db.query("""
            SELECT DISTINCT method FROM field_provenance
            WHERE object_id=? AND field='proper_motion_ra_mas_year' AND method IS NOT NULL
            """, [.text(id.value)], map: { try $0[0].requiredText() })
        return try db.query("""
            SELECT o.kind,a.frame,a.epoch,a.ra_degrees,a.dec_degrees,a.proper_motion_ra_mas_year,
                   a.proper_motion_dec_mas_year,a.parallax_mas,a.distance,a.distance_unit,
                   a.distance_uncertainty,s.id,s.version
            FROM object o JOIN astrometry a ON a.object_id=o.id JOIN source s ON s.id=o.source_id WHERE o.id=?
            """, [.text(id.value)]) { row -> CatalogAstrometry in
            guard let kind = row[0].string.flatMap(CatalogObjectKind.init(rawValue:)) else { throw StorageError.corrupt }
            return CatalogAstrometry(id: id, kind: kind, frame: row[1].string, epoch: row[2].string,
                rightAscensionDegrees: row[3].number, declinationDegrees: row[4].number,
                motionRAMasPerYear: row[5].number, motionDecMasPerYear: row[6].number,
                motionRAConvention: conventions.count == 1 ? conventions[0] : nil, parallaxMas: row[7].number,
                distance: row[8].number, distanceUnit: row[9].string, distanceUncertainty: row[10].number,
                sourceID: try row[11].requiredText(), sourceVersion: try row[12].requiredText())
        }.first
    }

    public func movingModels(_ id: NavigationID) throws -> [CatalogMovingModel] {
        try db.query("""
            SELECT m.model,m.model_reference,m.frame,m.epoch,m.time_scale,m.valid_from_utc,m.valid_until_utc,s.id,s.version
            FROM moving_model m JOIN source s ON s.id=m.source_id WHERE m.object_id=?
            ORDER BY m.model,s.id
            """, [.text(id.value)]) { row -> CatalogMovingModel in
            CatalogMovingModel(id: id, model: try row[0].requiredText(), reference: try row[1].requiredText(),
                frame: row[2].string, epoch: row[3].string, timeScale: row[4].string,
                validFromUTC: row[5].number.map(Date.init(timeIntervalSince1970:)),
                validUntilUTC: row[6].number.map(Date.init(timeIntervalSince1970:)),
                sourceID: try row[7].requiredText(), sourceVersion: try row[8].requiredText())
        }
    }

    public func identity(_ identifier: CatalogDesignation) throws -> CatalogIdentity {
        try db.query(Self.identityQuery, [.text(identifier.namespace), .text(identifier.normalized)]) { row -> CatalogIdentity in
            if row[0].string == "ambiguous" { return .ambiguous }
            guard row[0].string == "resolved", let id = row[1].string.flatMap(NavigationID.init),
                  row[2].string == "verified" else { throw StorageError.corrupt }
            return .resolved(id)
        }.first ?? .unknown
    }

    public func objects(kind: CatalogObjectKind, after: NavigationID? = nil, limit: Int = 50) throws -> [StoredCatalogObject] {
        try checkLimit(limit)
        return try db.query(Self.kindQuery, [.text(kind.rawValue), .text(after?.value ?? ""), .integer(Int64(limit))],
                            map: Self.objectRow)
    }

    /// Bounds are in degrees. Call twice if a requested window crosses 0/360 degrees.
    public func objects(rightAscension: ClosedRange<Double>, declination: ClosedRange<Double>,
                        after: CatalogRangeCursor? = nil, limit: Int = 50) throws -> CatalogRangePage {
        guard (0...360).contains(rightAscension.lowerBound), (0...360).contains(rightAscension.upperBound),
              (-90...90).contains(declination.lowerBound), (-90...90).contains(declination.upperBound) else {
            throw StorageError.invalidInput
        }
        try checkLimit(limit)
        let rows = try db.query(Self.coordinateQuery,
                                [.real(rightAscension.lowerBound), .real(rightAscension.upperBound),
                                 .real(declination.lowerBound), .real(declination.upperBound),
                                 .real(after?.value ?? rightAscension.lowerBound), .text(after?.id.value ?? ""),
                                 .integer(Int64(limit))], map: Self.objectRow)
        let next = rows.last.flatMap { row in
            row.rightAscensionDegrees.map { CatalogRangeCursor(value: $0, id: row.id) }
        }
        return CatalogRangePage(objects: rows, next: rows.count == limit ? next : nil)
    }

    public func objects(visualMagnitude range: ClosedRange<Double>, after: CatalogRangeCursor? = nil,
                        limit: Int = 50) throws -> CatalogRangePage {
        guard range.lowerBound.isFinite, range.upperBound.isFinite else { throw StorageError.invalidInput }
        try checkLimit(limit)
        let rows = try db.query(Self.magnitudeQuery, [.real(range.lowerBound), .real(range.upperBound),
                                                     .real(after?.value ?? range.lowerBound),
                                                     .text(after?.id.value ?? ""), .integer(Int64(limit))],
                                map: Self.objectRow)
        let next = rows.last.flatMap { row in row.visualMagnitude.map { CatalogRangeCursor(value: $0, id: row.id) } }
        return CatalogRangePage(objects: rows, next: rows.count == limit ? next : nil)
    }

    public func text(for object: NavigationID, locale: String) throws -> CatalogText? {
        let id = registry.canonicalID(locale) ?? registry.defaultID
        for candidate in registry.fallbackIDs(for: id) {
            if let result = try db.query("""
                SELECT locale_id,common_name,local_name,beginner,expert,translation_review,scientific_review,
                       original_version,source_id,citation
                FROM localized_text WHERE object_id=? AND locale_id=? AND translation_review='REVIEWED'
                  AND (NULLIF(common_name,'') IS NOT NULL OR NULLIF(local_name,'') IS NOT NULL
                       OR (scientific_review='REVIEWED' AND (NULLIF(beginner,'') IS NOT NULL OR NULLIF(expert,'') IS NOT NULL)))
                """, [.text(object.value), .text(candidate)], map: Self.textRow).first {
                return result
            }
        }
        return nil
    }

    public func aliases(_ prefix: String, locale: String, after: CatalogAliasCursor? = nil,
                        limit: Int = 50) throws -> [CatalogAliasMatch] {
        try checkLimit(limit)
        guard let locale = registry.canonicalID(locale), prefix.utf8.count <= 256,
              !prefix.unicodeScalars.contains(where: { $0.value < 32 }) else { throw StorageError.invalidInput }
        let key = LocaleSearch.normalized(prefix, language: locale)
        guard !key.isEmpty else { return [] }
        var parameters: [SQLValue] = [.text(locale), .text(key)]
        let upper = Self.prefixEnd(key)
        if let upper { parameters.append(.text(upper)) }
        return try db.query(upper == nil ? Self.unboundedAliasQuery : Self.aliasQuery,
                            parameters + [.text(after?.key ?? key), .text(after?.objectID.value ?? ""),
                             .text(after?.spelling ?? ""), .integer(Int64(limit))]) { row in
            guard let id = row[0].string.flatMap(NavigationID.init) else { throw StorageError.corrupt }
            let alias = CatalogAlias(objectID: id, language: locale, spelling: try row[1].requiredText())
            let searchKey = try row[2].requiredText()
            guard alias.searchText == searchKey else { throw StorageError.corrupt }
            return CatalogAliasMatch(alias: alias, cursor: .init(key: searchKey, objectID: id, spelling: alias.spelling))
        }
    }

    static func prefixEnd(_ value: String) -> String? {
        var scalars = Array(value.unicodeScalars)
        while let scalar = scalars.popLast() {
            let next = scalar.value == 0xd7ff ? 0xe000 : scalar.value + 1
            if let following = Unicode.Scalar(next) {
                scalars.append(following)
                return String(String.UnicodeScalarView(scalars))
            }
        }
        return nil
    }

    private func checkLimit(_ limit: Int) throws {
        guard (1...500).contains(limit) else { throw StorageError.invalidInput }
    }

    private static func objectRow(_ row: [SQLValue]) throws -> StoredCatalogObject {
        guard let id = row[0].string.flatMap(NavigationID.init),
              let kind = row[1].string.flatMap(CatalogObjectKind.init(rawValue:)) else { throw StorageError.corrupt }
        return StoredCatalogObject(id: id, kind: kind, rightAscensionDegrees: row[2].number,
                                   declinationDegrees: row[3].number, coordinateFrame: row[4].string,
                                   epoch: row[5].string, visualMagnitude: row[6].number,
                                   sourceID: try row[7].requiredText())
    }

    private static func textRow(_ row: [SQLValue]) throws -> CatalogText {
        guard let translation = row[5].string.flatMap(TranslationReview.init(rawValue:)),
              let science = row[6].string.flatMap(TranslationReview.init(rawValue:)) else { throw StorageError.corrupt }
        return CatalogText(locale: try row[0].requiredText(), commonName: row[1].string, localName: row[2].string,
                           beginner: science == .reviewed ? row[3].string : nil,
                           expert: science == .reviewed ? row[4].string : nil, translationReview: translation,
                           scientificReview: science, originalVersion: try row[7].requiredText(),
                           sourceID: try row[8].requiredText(), citation: row[9].string)
    }

    static let objectFields = """
        SELECT o.id,o.kind,a.ra_degrees,a.dec_degrees,a.frame,a.epoch,a.visual_magnitude,o.source_id
        """
    static let identityQuery = """
        SELECT r.status,r.object_id,c.review FROM identifier_resolution r LEFT JOIN identifier_claim c
        USING(namespace,normalized,object_id,source_id) WHERE r.namespace=? AND r.normalized=?
        """
    static let kindQuery = objectFields + """
         FROM object o LEFT JOIN astrometry a ON a.object_id=o.id
         WHERE o.kind=? AND o.id>? ORDER BY o.id LIMIT ?
        """
    static let coordinateQuery = objectFields + """
         FROM astrometry a JOIN object o ON o.id=a.object_id
         WHERE a.ra_degrees BETWEEN ? AND ? AND a.dec_degrees BETWEEN ? AND ?
         AND (a.ra_degrees, a.object_id) > (?, ?) ORDER BY a.ra_degrees, a.object_id LIMIT ?
        """
    static let magnitudeQuery = objectFields + """
         FROM astrometry a JOIN object o ON o.id=a.object_id
         WHERE a.visual_magnitude BETWEEN ? AND ? AND (a.visual_magnitude, a.object_id) > (?, ?)
         ORDER BY a.visual_magnitude, a.object_id LIMIT ?
        """
    private static let aliasPrefix = "SELECT object_id,spelling,search_key FROM alias WHERE locale_id=? AND search_key>=?"
    private static let aliasOrder = " AND (search_key,object_id,spelling) > (?,?,?) AND review='REVIEWED' ORDER BY search_key,object_id,spelling LIMIT ?"
    static let aliasQuery = aliasPrefix + " AND search_key<?" + aliasOrder
    private static let unboundedAliasQuery = aliasPrefix + aliasOrder
}
