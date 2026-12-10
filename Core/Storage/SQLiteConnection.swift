import CSQLite
import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public enum StorageError: Error, Equatable, Sendable {
    case unavailable, readOnly, busy, full, corrupt, constraint, cancelled
    case futureVersion(Int), wrongDatabase, invalidInput, unsafeEntry, missing, collision
    case recoveryRequired, io, overflow
}

public enum StorageAvailability: Equatable, Sendable {
    case available, initializing, unavailable, readOnly, recoveryNeeded, corrupt, lowSpace, unsupportedVersion

    public init(error: StorageError) {
        switch error {
        case .readOnly: self = .readOnly
        case .recoveryRequired, .unsafeEntry: self = .recoveryNeeded
        case .corrupt, .wrongDatabase: self = .corrupt
        case .full: self = .lowSpace
        case .futureVersion: self = .unsupportedVersion
        default: self = .unavailable
        }
    }
}

public struct SQLiteCapabilities: Equatable, Sendable {
    public let version: String
    public let fts5: Bool

    public static func probe() throws -> Self {
        let db = try SQLiteConnection(path: ":memory:", mode: .create)
        let fts: Bool
        do {
            try db.executeScript("CREATE VIRTUAL TABLE temp.fts_probe USING fts5(value)")
            fts = true
        } catch StorageError.unavailable {
            fts = false
        }
        return Self(version: String(cString: sqlite3_libversion()), fts5: fts)
    }
}

enum SQLValue: Equatable {
    case null, integer(Int64), real(Double), text(String)

    static func optional(_ value: String?) -> Self { value.map(Self.text) ?? .null }
    static func optional(_ value: Double?) -> Self { value.map(Self.real) ?? .null }

    var string: String? {
        if case .text(let value) = self { return value }
        return nil
    }

    var int: Int64? {
        if case .integer(let value) = self { return value }
        return nil
    }

    var number: Double? {
        if case .real(let value) = self { return value }
        return int.map(Double.init)
    }

    func requiredText() throws -> String {
        guard let string else { throw StorageError.corrupt }
        return string
    }

    func requiredInt() throws -> Int64 {
        guard let int else { throw StorageError.corrupt }
        return int
    }
}

/// Owned by one synchronous executor at a time. Statements and borrowed row values never escape a call.
final class SQLiteConnection {
    enum Mode { case readOnly, readWrite, create }
    private var handle: OpaquePointer?

    init(path: String, mode: Mode, busyMilliseconds: Int32 = 1_000) throws {
        let access = switch mode {
        case .readOnly: SQLITE_OPEN_READONLY
        case .readWrite: SQLITE_OPEN_READWRITE
        case .create: SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
        }
        let openedPath: String
        if path == ":memory:" {
            openedPath = path
        } else {
            // Apple supplies container paths beneath /var, itself an OS-managed symlink.
            // Canonicalize the already trusted parent while keeping NOFOLLOW for the database.
            let url = URL(fileURLWithPath: path)
            guard let parent = realpath(url.deletingLastPathComponent().path, nil) else {
                throw fileSystemError()
            }
            defer { free(parent) }
            openedPath = String(cString: parent) + "/" + url.lastPathComponent
        }
        var db: OpaquePointer?
        let result = sqlite3_open_v2(openedPath, &db, access | SQLITE_OPEN_NOFOLLOW | SQLITE_OPEN_PRIVATECACHE, nil)
        guard result == SQLITE_OK, let db else {
            if let db { sqlite3_close_v2(db) }
            throw Self.error(result)
        }
        handle = db
        do {
            try check(sqlite3_busy_timeout(db, busyMilliseconds))
            // The database stores metadata. Large payloads use managed files.
            sqlite3_limit(db, SQLITE_LIMIT_LENGTH, 4 * 1024 * 1024)
            installProgressHandler(db)
            try executeScript("PRAGMA foreign_keys=ON; PRAGMA trusted_schema=OFF;")
            guard try scalarInt("PRAGMA foreign_keys") == 1 else { throw StorageError.unavailable }
            if mode == .readOnly {
                try executeScript("PRAGMA query_only=ON")
            } else {
                guard sqlite3_db_readonly(db, "main") == 0 else { throw StorageError.readOnly }
                try executeScript("PRAGMA synchronous=FULL")
            }
        } catch {
            close()
            throw error
        }
    }

    deinit { close() }

    func close() {
        if let handle { sqlite3_close_v2(handle) }
        handle = nil
    }

    private func connection() throws -> OpaquePointer {
        guard let handle else { throw StorageError.unavailable }
        return handle
    }

    /// Schema and connection settings only. Dynamic values go through preparation and binding.
    func executeScript(_ sql: String) throws {
        guard !Task.isCancelled else { throw StorageError.cancelled }
        try check(sqlite3_exec(connection(), sql, nil, nil, nil))
    }

    func execute(_ sql: String, _ parameters: [SQLValue] = []) throws {
        try statement(sql, parameters) { statement in
            let result = sqlite3_step(statement)
            guard result == SQLITE_DONE else {
                if result == SQLITE_ROW { throw StorageError.invalidInput }
                throw Self.error(result)
            }
        }
    }

    func query<T>(_ sql: String, _ parameters: [SQLValue] = [],
                  map: ([SQLValue]) throws -> T) throws -> [T] {
        try statement(sql, parameters) { statement in
            var result: [T] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_DONE: return result
                case SQLITE_ROW:
                    let row = try (0..<sqlite3_column_count(statement)).map { try Self.value(statement, $0) }
                    result.append(try map(row))
                case let code: throw Self.error(code)
                }
            }
        }
    }

    func scalarInt(_ sql: String) throws -> Int64 {
        guard let value = try query(sql, map: { try $0[0].requiredInt() }).first else {
            throw StorageError.corrupt
        }
        return value
    }

    func transaction<T>(_ operation: () throws -> T) throws -> T {
        try executeScript("BEGIN IMMEDIATE")
        do {
            let result = try operation()
            try executeScript("COMMIT")
            return result
        } catch {
            // Cancellation or a failed COMMIT must not leave an open transaction.
            let db = try connection()
            if sqlite3_get_autocommit(db) == 0 {
                sqlite3_progress_handler(db, 0, nil, nil)
                if sqlite3_exec(db, "ROLLBACK", nil, nil, nil) != SQLITE_OK {
                    close()
                    throw StorageError.recoveryRequired
                }
                installProgressHandler(db)
            }
            throw error
        }
    }

    func verify(full: Bool = false) throws {
        let sql = full ? "PRAGMA integrity_check(1)" : "PRAGMA quick_check(1)"
        guard try query(sql, map: { $0[0].string }) == ["ok"],
              try query("SELECT 1 FROM pragma_foreign_key_check LIMIT 1", map: { _ in true }).isEmpty else {
            throw StorageError.corrupt
        }
    }

    func snapshot(to destination: SQLiteConnection) throws {
        let target = try destination.connection()
        guard let backup = try sqlite3_backup_init(target, "main", connection(), "main") else {
            throw Self.error(sqlite3_errcode(target))
        }
        let result: Int32
        var step: Int32
        repeat {
            step = Task.isCancelled ? SQLITE_INTERRUPT : sqlite3_backup_step(backup, 128)
        } while step == SQLITE_OK
        result = sqlite3_backup_finish(backup)
        guard step == SQLITE_DONE else { throw Self.error(step) }
        try check(result)
    }

    private func statement<T>(_ sql: String, _ parameters: [SQLValue], body: (OpaquePointer) throws -> T) throws -> T {
        guard !Task.isCancelled else { throw StorageError.cancelled }
        var statement: OpaquePointer?
        let result = sqlite3_prepare_v2(try connection(), sql, -1, &statement, nil)
        defer { sqlite3_finalize(statement) }
        try check(result)
        guard let statement, sqlite3_bind_parameter_count(statement) == parameters.count else {
            throw StorageError.invalidInput
        }
        for (offset, value) in parameters.enumerated() {
            try bind(value, to: statement, at: Int32(offset + 1))
        }
        return try body(statement)
    }

    private func bind(_ value: SQLValue, to statement: OpaquePointer, at column: Int32) throws {
        switch value {
        case .null: try check(sqlite3_bind_null(statement, column))
        case .integer(let integer): try check(sqlite3_bind_int64(statement, column, integer))
        case .real(let number):
            guard number.isFinite else { throw StorageError.invalidInput }
            try check(sqlite3_bind_double(statement, column, number))
        case .text(let text):
            guard let count = Int32(exactly: text.utf8.count) else { throw StorageError.invalidInput }
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            try text.withCString { try check(sqlite3_bind_text(statement, column, $0, count, transient)) }
        }
    }

    private static func value(_ statement: OpaquePointer, _ index: Int32) throws -> SQLValue {
        switch sqlite3_column_type(statement, index) {
        case SQLITE_NULL: return .null
        case SQLITE_INTEGER: return .integer(sqlite3_column_int64(statement, index))
        case SQLITE_FLOAT:
            let number = sqlite3_column_double(statement, index)
            guard number.isFinite else { throw StorageError.corrupt }
            return .real(number)
        case SQLITE_TEXT:
            let count = Int(sqlite3_column_bytes(statement, index))
            guard let bytes = sqlite3_column_text(statement, index),
                  let text = String(bytes: UnsafeBufferPointer(start: bytes, count: count), encoding: .utf8) else {
                throw StorageError.corrupt
            }
            return .text(text)
        default: throw StorageError.corrupt
        }
    }

    private func installProgressHandler(_ db: OpaquePointer) {
        sqlite3_progress_handler(db, 1_000, { _ in Task.isCancelled ? 1 : 0 }, nil)
    }

    private func check(_ result: Int32) throws {
        guard result == SQLITE_OK else { throw Self.error(result) }
    }

    static func error(_ code: Int32) -> StorageError {
        switch code & 0xff {
        case SQLITE_READONLY, SQLITE_PERM, SQLITE_AUTH: .readOnly
        case SQLITE_BUSY, SQLITE_LOCKED: .busy
        case SQLITE_FULL: .full
        case SQLITE_CORRUPT, SQLITE_NOTADB: .corrupt
        case SQLITE_CONSTRAINT: .constraint
        case SQLITE_INTERRUPT: .cancelled
        case SQLITE_IOERR: .io
        default: .unavailable
        }
    }
}
