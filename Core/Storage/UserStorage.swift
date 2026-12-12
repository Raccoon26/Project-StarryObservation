import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public struct ObservationLocation: Equatable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init?(latitude: Double, longitude: Double) {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }
}

public struct StoredObservation: Equatable, Sendable {
    public let id: StorageID
    public let objectID: NavigationID?
    public let objectLabel: String?
    public let observedAt: Date
    public let timeZone: TimeZone
    public let notes: String
    public let location: ObservationLocation?

    public init(id: StorageID, objectID: NavigationID?, objectLabel: String?, observedAt: Date,
                timeZone: TimeZone, notes: String, location: ObservationLocation? = nil) throws {
        guard observedAt.timeIntervalSince1970.isFinite, notes.utf8.count <= 65_536,
              (objectLabel?.utf8.count ?? 0) <= 1_024 else { throw StorageError.invalidInput }
        self.id = id
        self.objectID = objectID
        self.objectLabel = objectLabel
        self.observedAt = observedAt
        self.timeZone = timeZone
        self.notes = notes
        self.location = location
    }
}

enum StorageFaultPoint: Equatable, Sendable {
    case migration(Int), beforeStage, afterStage, afterPublish, beforeDelete, afterDelete
}

struct StorageDirectories {
    let support: SafeDirectory
    let database: SafeDirectory
    let backups: SafeDirectory
    let catalog: SafeDirectory
    let captures: SafeDirectory
    let quarantine: SafeDirectory
    let files: [ManagedFileClass: SafeDirectory]

    init(locations: StorageLocations) throws {
        let suffix = "StarryObservation"
        support = try SafeDirectory(trustedBase: locations.support).folder(suffix, create: true)
        database = try support.folder("UserDatabase", create: true)
        backups = try database.folder("MigrationBackups", create: true)
        catalog = try support.folder("Catalog", create: true)
        captures = try support.folder("CaptureSessions", create: true)
        quarantine = try support.folder("Quarantine", create: true)
        let preserved = try support.folder("Preserved", create: true)
        let recovery = try support.folder("Recovery", create: true)
        let cache = try SafeDirectory(trustedBase: locations.caches).folder(suffix, create: true)
            .folder("DerivedFiles", create: true)
        let workspace = try SafeDirectory(trustedBase: locations.temporary).folder(suffix, create: true)
            .folder("Workspace", create: true)
        files = [.preserved: preserved, .recovery: recovery, .cache: cache, .workspace: workspace]
        for folder in [database, backups, catalog, captures, quarantine, preserved, recovery, cache, workspace] {
            let transient = [catalog, captures, recovery, cache, workspace].contains { $0 === folder }
            try Self.applyPolicy(folder.url, excluded: transient)
        }
    }

    static func applyPolicy(_ url: URL, excluded: Bool) throws {
        #if os(iOS)
        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = excluded
        do {
            try url.setResourceValues(values)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                  ofItemAtPath: url.path)
        } catch {
            throw StorageError.io
        }
        #endif
    }

    func dir(_ classification: ManagedFileClass) -> SafeDirectory { files[classification]! }

    func lock() throws -> FileHandle {
        let lock: FileHandle
        do {
            lock = try database.createFile("owner.lock")
        } catch StorageError.collision {
            lock = try database.openRead("owner.lock")
        }
        if flock(lock.fileDescriptor, LOCK_EX | LOCK_NB) != 0 {
            let code = errno
            try? lock.close()
            throw code == EWOULDBLOCK ? StorageError.busy : fileSystemError(code)
        }
        return lock
    }

    func openDatabase(fault: (StorageFaultPoint) throws -> Void) throws -> SQLiteConnection {
        let name = "user.sqlite"
        for sidecar in ["-journal", "-wal", "-shm"] { _ = try database.regularEntry(name + sidecar) }
        if try database.regularEntry(name) == nil {
            let file = try database.createFile(name)
            try file.synchronize()
            try file.close()
            try database.synchronize()
        }
        let url = database.url.appendingPathComponent(name)
        let db = try SQLiteConnection(path: url.path, mode: .readWrite)
        let version = try StorageSchema.version(db, id: StorageSchema.userID, maximum: StorageSchema.userVersion)
        if version > 0, version < StorageSchema.userVersion {
            try db.verify()
            try snapshot(db, originalVersion: version)
        }
        let mode = try db.query("PRAGMA journal_mode=DELETE", map: { $0[0].string }).first
        guard mode == "delete" else { throw StorageError.busy }
        try StorageSchema.migrateUser(db, version: version) { try fault(.migration($0)) }
        try database.synchronize()
        return db
    }

    private func snapshot(_ db: SQLiteConnection, originalVersion: Int) throws {
        let stem = "user-v\(originalVersion)"
        let staging = stem + ".pending"
        let name = stem + ".sqlite"
        try backups.finishInterruptedLink(staging, as: name)
        let hasBackup = try backups.regularEntry(name) != nil
        if hasBackup {
            let previous = try SQLiteConnection(path: backups.url.appendingPathComponent(name).path, mode: .readOnly)
            guard try StorageSchema.version(previous, id: StorageSchema.userID,
                                            maximum: StorageSchema.userVersion) == originalVersion else {
                throw StorageError.recoveryRequired
            }
        }
        // An incomplete snapshot is disposable because the verified source is still live.
        for suffix in ["-journal", "-wal", "-shm"] {
            if try backups.regularEntry(staging + suffix) != nil { throw StorageError.recoveryRequired }
        }
        try backups.removeFile(staging)
        let handle = try backups.createFile(staging)
        try handle.close()
        let snapshot = try SQLiteConnection(path: backups.url.appendingPathComponent(staging).path, mode: .readWrite)
        try db.snapshot(to: snapshot)
        try snapshot.verify(full: true)
        guard try StorageSchema.version(snapshot, id: StorageSchema.userID,
                                        maximum: StorageSchema.userVersion) == originalVersion else {
            throw StorageError.corrupt
        }
        snapshot.close()
        if hasBackup {
            try backups.replaceManagedFile(staging, as: name)
        } else {
            try backups.publish(staging, as: name)
        }
    }
}

/// One actor owns a writable connection plus the filesystem journal. No critical section suspends.
public actor UserStorage {
    private let directories: StorageDirectories
    private let owner: FileHandle
    let db: SQLiteConnection
    let fault: @Sendable (StorageFaultPoint) throws -> Void
    private var closed = false

    public init(locations: StorageLocations) throws {
        try self.init(locations: locations, fault: { _ in })
    }

    init(locations: StorageLocations, fault: @escaping @Sendable (StorageFaultPoint) throws -> Void) throws {
        let dirs = try StorageDirectories(locations: locations)
        let lock = try dirs.lock()
        do {
            db = try sanitizedFileIO { try dirs.openDatabase(fault: fault) }
        } catch {
            try? lock.close()
            throw error
        }
        directories = dirs
        owner = lock
        self.fault = fault
    }

    /// Resolve platform directories and migrate on a non-main executor. Cancelled callers unwind safely.
    public static func openApplication() async throws -> UserStorage {
        let task = Task.detached { try UserStorage(locations: .application()) }
        return try await withTaskCancellationHandler(operation: { try await task.value }, onCancel: { task.cancel() })
    }

    public func close() {
        guard !closed else { return }
        db.close()
        try? owner.close()
        closed = true
    }

    public func schemaVersion() throws -> Int {
        try StorageSchema.version(db, id: StorageSchema.userID, maximum: StorageSchema.userVersion)
    }

    public func validate() throws { try db.verify(full: true) }

    public func saveObservation(_ value: StoredObservation) throws {
        try db.execute("""
            INSERT INTO observation VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET object_id=excluded.object_id, object_label=excluded.object_label,
                observed_utc=excluded.observed_utc, time_zone=excluded.time_zone, notes=excluded.notes,
                latitude=excluded.latitude, longitude=excluded.longitude
            """, [.text(value.id.value), .optional(value.objectID?.value), .optional(value.objectLabel),
                  .real(value.observedAt.timeIntervalSince1970), .text(value.timeZone.identifier), .text(value.notes),
                  .optional(value.location?.latitude), .optional(value.location?.longitude)])
    }

    public func observation(_ id: StorageID) throws -> StoredObservation? {
        try db.query("SELECT id,object_id,object_label,observed_utc,time_zone,notes,latitude,longitude FROM observation WHERE id=?",
                     [.text(id.value)], map: Self.observationRow).first
    }

    public func deleteObservation(_ id: StorageID) throws {
        try db.execute("DELETE FROM observation WHERE id=?", [.text(id.value)])
    }

    public func setFavorite(_ object: NavigationID, label: String?, at date: Date) throws {
        guard (label?.utf8.count ?? 0) <= 1_024, date.timeIntervalSince1970.isFinite else { throw StorageError.invalidInput }
        try db.execute("""
            INSERT INTO favorite VALUES (?, ?, ?) ON CONFLICT(object_id) DO UPDATE
            SET object_label=excluded.object_label, saved_utc=excluded.saved_utc
            """, [.text(object.value), .optional(label), .real(date.timeIntervalSince1970)])
    }

    public func isFavorite(_ object: NavigationID) throws -> Bool {
        try !db.query("SELECT 1 FROM favorite WHERE object_id=?", [.text(object.value)], map: { _ in true }).isEmpty
    }

    public func removeFavorite(_ object: NavigationID) throws {
        try db.execute("DELETE FROM favorite WHERE object_id=?", [.text(object.value)])
    }

    private static func observationRow(_ row: [SQLValue]) throws -> StoredObservation {
        let object = row[1].string.flatMap(NavigationID.init)
        let location: ObservationLocation?
        if let lat = row[6].number, let lon = row[7].number {
            guard let valid = ObservationLocation(latitude: lat, longitude: lon) else { throw StorageError.corrupt }
            location = valid
        } else {
            guard row[6] == .null, row[7] == .null else { throw StorageError.corrupt }
            location = nil
        }
        guard row[1] == .null || object != nil,
              let timestamp = row[3].number, let zone = TimeZone(identifier: try row[4].requiredText()) else {
            throw StorageError.corrupt
        }
        return try StoredObservation(id: StorageID(stored: row[0].requiredText()), objectID: object,
                                     objectLabel: row[2].string, observedAt: Date(timeIntervalSince1970: timestamp),
                                     timeZone: zone, notes: row[5].requiredText(), location: location)
    }

    func requireOpen() throws {
        guard !closed else { throw StorageError.unavailable }
    }

    // Extensions coordinate DB and private filesystem operations within the same actor turn.
    var database: SQLiteConnection { db }
    var storageDirectories: StorageDirectories { directories }
}
