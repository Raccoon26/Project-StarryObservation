import Foundation

enum StorageSchema {
    static let catalogID: Int64 = 1_398_031_171
    static let userID: Int64 = 1_398_031_189
    static let catalogVersion = 1
    static let userVersion = 3

    static func apply(_ name: String, to db: SQLiteConnection) throws {
        guard let url = Bundle.module.url(forResource: name, withExtension: "sql", subdirectory: "SQL") else {
            throw StorageError.unavailable
        }
        try db.executeScript(String(contentsOf: url, encoding: .utf8))
    }

    static func version(_ db: SQLiteConnection, id: Int64, maximum: Int) throws -> Int {
        let actualID = try db.scalarInt("PRAGMA application_id")
        let version = try db.scalarInt("PRAGMA user_version")
        if actualID == 0, version == 0,
           try db.scalarInt("SELECT count(*) FROM sqlite_schema") == 0 { return 0 }
        guard actualID == id, version > 0 else { throw StorageError.wrongDatabase }
        guard version <= maximum else { throw StorageError.futureVersion(Int(version)) }
        return Int(version)
    }

    /// Called while the private storage owner has exclusive application-level write access.
    static func migrateUser(_ db: SQLiteConnection, version: Int, fault: (Int) throws -> Void = { _ in }) throws {
        guard version < userVersion else { return }
        try db.transaction {
            for next in (version + 1)...userVersion {
                try apply("user-v\(next)", to: db)
                try fault(next)
            }
            try db.verify()
        }
    }
}
