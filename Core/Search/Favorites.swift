import Foundation

public struct FavoriteRecord: Equatable, Identifiable, Sendable {
    public let id: NavigationID
    public let label: String?
    public let savedAt: Date
}

public struct FavoritesPage: Sendable {
    public let records: [FavoriteRecord]
    public let next: NavigationID?
}

extension UserStorage {
    /// Reads and commits one toggle on the storage actor without a suspension between the two.
    @discardableResult
    public func toggleFavorite(_ id: NavigationID, label: String?, at time: Date) throws -> Bool {
        try db.transaction {
            if try isFavorite(id) {
                try removeFavorite(id)
                return false
            }
            try setFavorite(id, label: label, at: time)
            return true
        }
    }

    /// Immutable object-ID order lets older favorites survive catalog or language changes.
    public func favorites(after: NavigationID? = nil, limit: Int = 24) throws -> FavoritesPage {
        guard (1...100).contains(limit) else { throw StorageError.invalidInput }
        let rows = try db.query("""
            SELECT object_id,object_label,saved_utc FROM favorite
            WHERE object_id>? ORDER BY object_id LIMIT ?
            """, [.text(after?.value ?? ""), .integer(Int64(limit + 1))]) { row -> FavoriteRecord in
            guard let id = row[0].string.flatMap(NavigationID.init), let time = row[2].number, time.isFinite,
                  row[1] == .null || row[1].string != nil else { throw StorageError.corrupt }
            return FavoriteRecord(id: id, label: row[1].string, savedAt: Date(timeIntervalSince1970: time))
        }
        return FavoritesPage(records: Array(rows.prefix(limit)), next: rows.count > limit ? rows[limit - 1].id : nil)
    }

    public func favoriteIDs(in ids: [NavigationID]) throws -> Set<NavigationID> {
        guard ids.count <= 100 else { throw StorageError.invalidInput }
        guard !ids.isEmpty else { return [] }
        let parameters = Array(repeating: "?", count: ids.count).joined(separator: ",")
        let matches = try db.query("SELECT object_id FROM favorite WHERE object_id IN (\(parameters))",
                                   ids.map { .text($0.value) }) { row in
            guard let id = row[0].string.flatMap(NavigationID.init) else { throw StorageError.corrupt }
            return id
        }
        return Set(matches)
    }
}
