import Foundation

/// Read-only adapter for catalog files whose digest and rights were checked before activation.
public struct SQLiteCelestialSearch: CelestialSearchProvider {
    private let database: CatalogDatabase
    public let availability: SearchAvailability
    public let categories: Set<CelestialCategory>

    public init(database: CatalogDatabase, manifest: CatalogManifest) throws {
        let revision = try CatalogRevision(manifest)
        self.database = database
        availability = manifest.review == .synthetic ? .synthetic(revision) : .licensed(revision)
        categories = Set(manifest.objectCounts.compactMap { kind, count in
            guard count > 0, let catalogKind = CatalogObjectKind(rawValue: kind) else { return nil }
            let category = CelestialCategory(kind: catalogKind)
            return category.searchesCatalog && category != .all ? category : nil
        })
    }

    public func search(_ query: CelestialQuery, after: CelestialOrder?, limit: Int) async throws -> CatalogSearchBatch {
        try await database.search(query, after: after, limit: limit)
    }

    public func object(_ id: NavigationID, locale: String) async throws -> CelestialHit? {
        try await database.searchObject(id, locale: locale)
    }
}

extension CatalogDatabase {
    func search(_ query: CelestialQuery, after: CelestialOrder?, limit: Int) throws -> CatalogSearchBatch {
        guard (1...101).contains(limit) else { throw CelestialSearchError.invalidPage }
        let designation = CatalogDesignation.parseSearch(query.text)
        let identity = try designation.map(self.identity) ?? .unknown
        let direct = NavigationID(query.text)
        let candidates: [Candidate]
        if query.text.isEmpty {
            candidates = try catalogCandidates(sql: "", parameters: [], query: query, after: after, limit: limit)
        } else {
            let locales = try db.query("SELECT id FROM locale ORDER BY id", map: { try $0[0].requiredText() })
                .filter { registry.canonicalID($0) == $0 }
            let keys = locales.compactMap { locale -> SearchAliasKey? in
                let text = LocaleSearch.normalized(query.text, language: locale)
                return text.isEmpty ? nil : SearchAliasKey(locale: locale, value: text)
            }
            let preferred = try searchNamed(keys, query: query, after: after, limit: limit,
                                            direct: direct, designation: designation, identity: identity)
            if query.allowsSubstring, designation == nil, identity == .unknown,
               direct?.value.contains(":") != true, preferred.count < limit,
               keys.contains(where: { $0.value.count >= 2 }) {
                candidates = preferred + (try searchNamed(keys, query: query, after: after,
                                      limit: limit - preferred.count, direct: direct, designation: designation,
                                      identity: identity, substringOnly: true))
            } else {
                candidates = preferred
            }
        }
        let hits = try candidates.map { candidate in
            try Task.checkCancellation()
            let shownID = candidate.match == .identifier ? designation?.displayName : nil
            return try searchHit(candidate, locale: query.locale, designation: shownID)
        }
        return CatalogSearchBatch(hits: hits, identity: identity)
    }

    func searchObject(_ id: NavigationID, locale: String) throws -> CelestialHit? {
        guard let object = try object(id) else { return nil }
        return try searchHit(Candidate(id: id, kind: object.kind, match: .browse, magnitude: object.visualMagnitude),
                             locale: locale, designation: nil)
    }

    private struct Candidate {
        let id: NavigationID
        let kind: CatalogObjectKind
        let match: CelestialMatch
        let magnitude: Double?
    }

    private struct SearchAliasKey {
        let locale: String
        let value: String
    }

    private func searchNamed(_ keys: [SearchAliasKey], query: CelestialQuery, after: CelestialOrder?, limit: Int,
                             direct: NavigationID?, designation: CatalogDesignation?, identity: CatalogIdentity,
                             substringOnly: Bool = false) throws -> [Candidate] {
        var sources = [String]()
        var values = [SQLValue]()
        if let direct {
            sources.append("SELECT id AS object_id,0 AS rank FROM object WHERE id=?")
            values.append(.text(direct.value))
        }
        switch identity {
        case .resolved(let target):
            sources.append("SELECT ? AS object_id,0 AS rank")
            values.append(.text(target.value))
        case .ambiguous:
            if let designation {
                // Separate candidate rows, with ambiguity explicit in the result metadata.
                sources.append("""
                    SELECT object_id,0 AS rank FROM identifier_claim
                    WHERE namespace=? AND normalized=? AND review!='rejected'
                    """)
                values += [.text(designation.namespace), .text(designation.normalized)]
            }
        case .unknown: break
        }
        for key in keys {
            let upper = Self.prefixEnd(key.value)
            sources.append("""
                SELECT a.object_id, CASE
                    WHEN a.search_key != ? THEN 3
                    WHEN a.spelling IN (n.common_name,n.local_name) THEN 1
                    ELSE 2 END AS rank
                FROM alias a LEFT JOIN localized_text n
                    ON n.object_id=a.object_id AND n.locale_id=a.locale_id AND n.translation_review='REVIEWED'
                WHERE a.locale_id=? AND a.search_key>=? \(upper == nil ? "" : "AND a.search_key<?")
                    AND a.review='REVIEWED'
                """)
            values += [.text(key.value), .text(key.locale), .text(key.value)]
            if let upper { values.append(.text(upper)) }
        }
        if substringOnly {
            let fts = try hasTrigramIndex()
            let eligible = keys.filter { $0.value.count >= 2 }
            let indexed = fts ? eligible.filter { $0.value.unicodeScalars.count >= 3 } : []
            let commonTerm = indexed.first?.value
            let usedIndex = commonTerm != nil && indexed.allSatisfy { $0.value == commonTerm }
            if usedIndex, let term = commonTerm {
                // Parameterized FTS literal plus exact containment inside the applicable locales.
                let locales = Array(repeating: "?", count: indexed.count).joined(separator: ",")
                sources.append("""
                    SELECT a.object_id,4 AS rank FROM alias_trigram f
                    JOIN alias a ON (a.locale_id,a.search_key,a.object_id,a.spelling)
                        = (f.locale_id,f.search_key,f.object_id,f.spelling)
                    WHERE alias_trigram MATCH ? AND instr(a.search_key,?)>1 AND a.review='REVIEWED'
                      AND a.locale_id IN (\(locales))
                    """)
                values += [.text(Self.ftsLiteral(term)), .text(term)] + indexed.map { .text($0.locale) }
            }
            for key in eligible where !usedIndex || key.value.unicodeScalars.count < 3 {
                sources.append("""
                    SELECT object_id,4 AS rank FROM alias
                    WHERE locale_id=? AND review='REVIEWED' AND instr(search_key,?)>1
                    """)
                values += [.text(key.locale), .text(key.value)]
            }
        }
        guard !sources.isEmpty else { return [] }
        return try catalogCandidates(sql: sources.joined(separator: " UNION ALL "), parameters: values,
                                     query: query, after: after, limit: limit, substringOnly: substringOnly)
    }

    private func catalogCandidates(sql: String, parameters: [SQLValue], query: CelestialQuery,
                                   after: CelestialOrder?, limit: Int, substringOnly: Bool = false) throws -> [Candidate] {
        let kind = query.category.catalogKind
        var clauses = ["o.id NOT GLOB 'solar:*'"]
        var bindings = parameters
        if let kind {
            clauses.append("o.kind=?")
            bindings.append(.text(kind.rawValue))
        } else {
            clauses.append("o.kind NOT IN ('sun','moon','planet')")
        }
        if let magnitude = query.magnitude {
            clauses.append("a.visual_magnitude BETWEEN ? AND ?")
            bindings += [.real(magnitude.lowerBound), .real(magnitude.upperBound)]
        }
        let browse = sql.isEmpty
        if let after {
            if browse {
                clauses.append("o.id>?")
                bindings.append(.text(after.id.value))
            } else {
                clauses.append("(r.rank,o.id) > (?,?)")
                bindings += [.integer(Int64(after.match.rawValue)), .text(after.id.value)]
            }
        }
        if substringOnly { clauses.append("r.rank=4") }
        bindings.append(.integer(Int64(limit)))
        let source = browse
            ? "SELECT o.id,o.kind,a.visual_magnitude,5 FROM object o"
            : """
              WITH hits AS (\(sql)), ranked AS (SELECT object_id, min(rank) AS rank FROM hits GROUP BY object_id)
              SELECT o.id,o.kind,a.visual_magnitude,r.rank FROM ranked r JOIN object o ON o.id=r.object_id
              """
        let order = browse ? "o.id" : "r.rank,o.id"
        return try db.query("""
            \(source) LEFT JOIN astrometry a ON a.object_id=o.id
            WHERE \(clauses.joined(separator: " AND "))
            ORDER BY \(order) LIMIT ?
            """, bindings) { row in
            guard let id = row[0].string.flatMap(NavigationID.init),
                  let kind = row[1].string.flatMap(CatalogObjectKind.init(rawValue:)),
                  let value = row[3].int, let rank = CelestialMatch(rawValue: Int(value)),
                  row[2].number?.isFinite != false else { throw StorageError.corrupt }
            return Candidate(id: id, kind: kind, match: rank, magnitude: row[2].number)
        }
    }

    private func hasTrigramIndex() throws -> Bool {
        if let cachedSearchTrigram { return cachedSearchTrigram }
        let hasTable = try !db.query("""
            SELECT 1 FROM sqlite_schema WHERE type='table' AND name='alias_trigram'
            """, map: { _ in true }).isEmpty
        let usable = hasTable ? try SQLiteCapabilities.probe().fts5 : false
        cachedSearchTrigram = usable
        return usable
    }

    private static func ftsLiteral(_ term: String) -> String {
        "\"" + term.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private func searchHit(_ item: Candidate, locale: String, designation: String?) throws -> CelestialHit {
        let labels = try text(for: item.id, locale: locale)
        let resolved = try designation ?? db.query("""
            SELECT r.namespace,r.normalized FROM identifier_resolution r
            JOIN identifier_claim c USING(namespace,normalized,object_id,source_id)
            WHERE r.object_id=? AND r.status='resolved' AND c.review='verified'
            ORDER BY r.namespace,r.normalized LIMIT 1
            """, [.text(item.id.value)], map: { row -> String in
                guard let value = try CatalogDesignation(namespace: row[0].requiredText(), number: row[1].requiredText()) else {
                    throw StorageError.corrupt
                }
                return value.displayName
            }).first
        return CelestialHit(id: item.id, name: labels?.commonName ?? labels?.localName ?? resolved ?? item.id.value,
                            designation: resolved, category: CelestialCategory(kind: item.kind),
                            match: item.match, magnitude: item.magnitude)
    }
}
