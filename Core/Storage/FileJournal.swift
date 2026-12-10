import Foundation

public struct FileReconciliation: Equatable, Sendable {
    public fileprivate(set) var committed = 0
    public fileprivate(set) var recoverable = 0
    public fileprivate(set) var missing = 0
    public fileprivate(set) var quarantined = 0
    public fileprivate(set) var removedCaches = 0
    public fileprivate(set) var unregistered = 0
}

extension UserStorage {
    public func file(_ id: StorageID) throws -> ManagedFile? {
        try database.query(Self.fileSelect + " WHERE id=?", [.text(id.value)], map: Self.decodeFile).first
    }

    public func store(_ data: Data, id: StorageID, classification: ManagedFileClass,
                      format: ManagedFileFormat, session: StorageID? = nil) throws -> ManagedFile {
        var expected = FileDigest()
        try expected.update(data)
        return try store(id: id, classification: classification, format: format, session: session, expected: expected) {
            try $0.write(contentsOf: data)
        }
    }

    /// The caller owns a readable, seekable input handle and must not mutate it while this operation runs.
    public func store(input: FileHandle, id: StorageID, classification: ManagedFileClass,
                      format: ManagedFileFormat, session: StorageID? = nil) throws -> ManagedFile {
        try sanitizedFileIO {
            try input.seek(toOffset: 0)
            let expected = try FileDigest.read(input, limit: Int64.max)
            try input.seek(toOffset: 0)
            return try store(id: id, classification: classification, format: format, session: session, expected: expected) {
                output in
                var remaining = expected.size
                while let data = try input.read(upToCount: 128 * 1024), !data.isEmpty {
                    try checkStorageCancellation()
                    guard data.count <= remaining else { throw StorageError.corrupt }
                    try output.write(contentsOf: data)
                    remaining -= Int64(data.count)
                }
                guard remaining == 0 else { throw StorageError.corrupt }
            }
        }
    }

    public func verifiedBytes(_ id: StorageID, maximumBytes: Int) throws -> Data {
        try sanitizedFileIO {
            guard maximumBytes >= 0 else { throw StorageError.invalidInput }
            guard let record = try file(id), record.state == .committed else { throw StorageError.missing }
            guard record.logicalBytes <= maximumBytes else { throw StorageError.invalidInput }
            let handle = try openVerifiedFile(id)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: Int(record.logicalBytes)) ?? Data()
            guard data.count == record.logicalBytes else { throw StorageError.corrupt }
            return data
        }
    }

    /// Returns a read-only, verified descriptor positioned at byte zero. The caller closes it.
    public func openVerifiedFile(_ id: StorageID) throws -> FileHandle {
        try sanitizedFileIO {
            guard let record = try file(id), record.state == .committed else { throw StorageError.missing }
            let dir = storageDirectories.dir(record.classification)
            guard try dir.size(leaf(id))?.logical == record.logicalBytes else { throw StorageError.corrupt }
            let handle = try dir.openRead(leaf(id))
            do {
                let digest = try FileDigest.read(handle, limit: record.logicalBytes)
                guard matches(digest, record) else { throw StorageError.corrupt }
                try handle.seek(toOffset: 0)
                return handle
            } catch {
                try? handle.close()
                throw error
            }
        }
    }

    public func verifyFile(_ id: StorageID) throws {
        let handle = try openVerifiedFile(id)
        try sanitizedFileIO { try handle.close() }
    }

    public func attachPreservedFile(_ id: StorageID, to observation: StorageID) throws {
        guard let record = try file(id), record.classification == .preserved,
              record.state == .committed else { throw StorageError.invalidInput }
        try verifyFile(id)
        try database.execute("INSERT INTO observation_attachment VALUES (?,?) ON CONFLICT DO NOTHING",
                             [.text(observation.value), .text(id.value)])
    }

    public func evictCache(_ id: StorageID) throws {
        guard let record = try file(id), record.classification.allowsCacheEviction,
              [.committed, .missing, .deleteRequested].contains(record.state) else { throw StorageError.invalidInput }
        guard try !isReferenced(id) else { throw StorageError.constraint }
        // Verify that the entry is still the owned file before recording authorization to unlink.
        if record.state != .deleteRequested {
            let dir = storageDirectories.dir(.cache)
            if try dir.size(leaf(id)) != nil, try !valid(leaf(id), in: dir, record: record) {
                try transition(id, to: .quarantined)
                throw StorageError.corrupt
            }
            try transition(id, to: .deleteRequested)
        }
        try finishCacheEviction(record)
    }

    public func reconcile() throws -> FileReconciliation {
        try requireOpen()
        var report = FileReconciliation()
        var cursor = ""
        while true {
            let records = try database.query(Self.fileSelect + " WHERE id>? ORDER BY id LIMIT 128",
                                             [.text(cursor)], map: Self.decodeFile)
            guard !records.isEmpty else { break }
            for record in records {
                try checkStorageCancellation()
                try reconcile(record, report: &report)
                cursor = record.id.value
            }
        }
        for classification in ManagedFileClass.allCases {
            try storageDirectories.dir(classification).scan { name in
                try checkStorageCancellation()
                guard let id = Self.identifier(for: name), try file(id)?.classification == classification else {
                    report.unregistered += 1
                    return
                }
            }
        }
        return report
    }

    public func usage() throws -> StorageUsage {
        try requireOpen()
        let dirs = storageDirectories
        var classes: [ManagedFileClass: StorageUsage.Bytes] = [:]
        for category in ManagedFileClass.allCases {
            classes[category] = try Self.countFiles(in: dirs.dir(category))
        }
        let checkpoints = try Self.countFiles(in: dirs.captures, sessionDirectories: true)
        var recovery = classes[.recovery] ?? .init()
        try recovery.addTotals(checkpoints)
        classes[.recovery] = recovery
        var databaseSize = try Self.countFiles(in: dirs.database)
        try databaseSize.addTotals(Self.countFiles(in: dirs.backups))
        return StorageUsage(availableBytes: try dirs.support.availableBytes(),
                            cacheVolumeAvailableBytes: try dirs.dir(.cache).availableBytes(),
                            workspaceVolumeAvailableBytes: try dirs.dir(.workspace).availableBytes(),
                            classes: classes, userDatabase: databaseSize,
                            catalogCopies: try Self.countFiles(in: dirs.catalog), quarantine: try Self.countFiles(in: dirs.quarantine))
    }

    private func store(id: StorageID, classification: ManagedFileClass, format: ManagedFileFormat,
                       session: StorageID?, expected: FileDigest, write: (FileHandle) throws -> Void) throws -> ManagedFile {
        try sanitizedFileIO {
            let dir = storageDirectories.dir(classification)
            let name = leaf(id)
            let staged = staging(id)
            let record = ManagedFile(id: id, classification: classification, session: session, format: format,
                                     logicalBytes: expected.size, checksum: expected.hex, state: .pending)
            if let existing = try file(id) {
                guard existing.classification == classification, existing.session == session,
                      existing.format == format, matches(expected, existing) else { throw StorageError.collision }
                if existing.state == .committed {
                    guard try valid(name, in: dir, record: existing) else { throw StorageError.corrupt }
                    return existing
                }
                guard existing.state == .pending || existing.state == .recoverable
                    || existing.state == .missing else { throw StorageError.recoveryRequired }
                var report = FileReconciliation()
                try reconcile(existing, report: &report)
                if let recovered = try file(id), recovered.state == .committed { return recovered }
                guard report.quarantined == 0 else { throw StorageError.recoveryRequired }
                try transition(id, to: .pending)
            } else {
                guard try dir.size(name) == nil, try dir.size(staged) == nil else { throw StorageError.collision }
                try database.execute("INSERT INTO file_record VALUES (?, ?, ?, ?, ?, ?, ?)",
                                     [.text(id.value), .text(classification.rawValue), .optional(session?.value),
                                      .text(format.rawValue), .integer(expected.size), .text(expected.hex),
                                      .text(ManagedFile.State.pending.rawValue)])
            }
            try fault(.beforeStage)
            guard try dir.availableBytes() >= expected.size else { throw StorageError.full }
            let fileHandle = try dir.createFile(staged)
            defer { try? fileHandle.close() }
            try payloadPolicy(staged, in: dir, excluded: true)
            try write(fileHandle)
            try fileHandle.synchronize()
            try fileHandle.close()
            try dir.synchronize()
            guard try valid(staged, in: dir, record: record) else { throw StorageError.corrupt }
            try fault(.afterStage)
            try dir.publish(staged, as: name)
            try fault(.afterPublish)
            try finishPublication(record, name: name, in: dir)
            guard let committed = try file(id) else { throw StorageError.recoveryRequired }
            return committed
        }
    }

    private func reconcile(_ record: ManagedFile, report: inout FileReconciliation) throws {
        let id = record.id
        let dir = storageDirectories.dir(record.classification)
        if record.state == .quarantined {
            report.quarantined += 1
            return
        }
        do {
            if record.state == .deleteRequested {
                guard record.classification.allowsCacheEviction,
                      try !isReferenced(id) else { throw StorageError.unsafeEntry }
                try finishCacheEviction(record)
                report.removedCaches += 1
                return
            }
            let name = leaf(id)
            let staged = staging(id)
            if record.state == .pending || record.state == .recoverable || record.state == .missing {
                try dir.finishInterruptedLink(staged, as: name)
            }
            if let size = try dir.size(name) {
                guard size.logical == record.logicalBytes else { throw StorageError.corrupt }
                if record.state != .committed {
                    guard try valid(name, in: dir, record: record) else { throw StorageError.corrupt }
                    try finishPublication(record, name: name, in: dir)
                    report.committed += 1
                }
                return
            }
            if try dir.size(staged) != nil {
                guard try valid(staged, in: dir, record: record) else { throw StorageError.corrupt }
                try transition(id, to: .recoverable)
                try dir.publish(staged, as: name)
                try finishPublication(record, name: name, in: dir)
                report.recoverable += 1
                return
            }
            if record.state != .missing { try transition(id, to: .missing) }
            report.missing += 1
        } catch let error as StorageError where error == .unsafeEntry || error == .corrupt {
            // Leave bytes in place. Operators can inspect or recover them without trusting their metadata.
            try transition(id, to: .quarantined)
            report.quarantined += 1
        }
    }

    private func isReferenced(_ id: StorageID) throws -> Bool {
        let references = try database.query("""
            SELECT EXISTS (SELECT 1 FROM observation_attachment WHERE file_id=?1)
                   OR EXISTS (SELECT 1 FROM result WHERE master_file_id=?1)
                   OR EXISTS (SELECT 1 FROM result WHERE original_file_id=?1)
                   OR EXISTS (SELECT 1 FROM recovery_job WHERE checkpoint_file_id=?1)
            """, [.text(id.value)], map: { try $0[0].requiredInt() })
        return references.first == 1
    }

    private func payloadPolicy(_ name: String, in dir: SafeDirectory, excluded: Bool) throws {
        guard try dir.regularEntry(name) != nil else { throw StorageError.missing }
        try StorageDirectories.applyPolicy(dir.url.appendingPathComponent(name), excluded: excluded)
    }

    private func finishPublication(_ record: ManagedFile, name: String, in dir: SafeDirectory) throws {
        try payloadPolicy(name, in: dir, excluded: !record.classification.includedInBackup)
        try dir.synchronize()
        try transition(record.id, to: .committed)
    }

    private func finishCacheEviction(_ record: ManagedFile) throws {
        let dir = storageDirectories.dir(.cache)
        if try dir.size(leaf(record.id)) != nil {
            guard try valid(leaf(record.id), in: dir, record: record) else { throw StorageError.corrupt }
            try fault(.beforeDelete)
            try dir.removeFile(leaf(record.id))
            try fault(.afterDelete)
        }
        // A failed final DB DELETE can retry after finding that the owned inode is already gone.
        try dir.synchronize()
        try database.execute("DELETE FROM file_record WHERE id=? AND state='deleteRequested'", [.text(record.id.value)])
    }

    private static func countFiles(in dir: SafeDirectory, sessionDirectories: Bool = false) throws -> StorageUsage.Bytes {
        var totals = StorageUsage.Bytes()
        try dir.scan { name in
            try checkStorageCancellation()
            if sessionDirectories, StorageID(name) != nil {
                if let child = try? dir.folder(name) { try totals.addTotals(Self.countFiles(in: child)) }
            } else {
                do {
                    if let size = try dir.size(name) { try totals.add(size) }
                } catch let error as StorageError where error == .unsafeEntry || error == .invalidInput {
                    // Linked paths and unowned directory contents are never traversed.
                }
            }
        }
        return totals
    }

    private func valid(_ name: String, in dir: SafeDirectory, record: ManagedFile) throws -> Bool {
        try sanitizedFileIO {
            guard try dir.size(name)?.logical == record.logicalBytes else { return false }
            let handle = try dir.openRead(name)
            defer { try? handle.close() }
            return try matches(FileDigest.read(handle, limit: record.logicalBytes), record)
        }
    }

    private func matches(_ digest: FileDigest, _ record: ManagedFile) -> Bool {
        digest.size == record.logicalBytes && digest.hex == record.checksum
    }

    private func transition(_ id: StorageID, to state: ManagedFile.State) throws {
        try database.execute("UPDATE file_record SET state=? WHERE id=?", [.text(state.rawValue), .text(id.value)])
    }

    private func leaf(_ id: StorageID) -> String { id.value + ".payload" }
    private func staging(_ id: StorageID) -> String { id.value + ".staging" }

    private static func identifier(for name: String) -> StorageID? {
        for suffix in [".payload", ".staging"] where name.hasSuffix(suffix) {
            return StorageID(String(name.dropLast(suffix.count)))
        }
        return nil
    }

    private static let fileSelect = "SELECT id,storage_class,session_id,format,logical_bytes,checksum,state FROM file_record"

    private static func decodeFile(_ row: [SQLValue]) throws -> ManagedFile {
        let id = try StorageID(stored: row[0].requiredText())
        let session = try row[2].string.map(StorageID.init(stored:))
        guard let classification = ManagedFileClass(rawValue: try row[1].requiredText()),
              let format = ManagedFileFormat(rawValue: try row[3].requiredText()),
              let size = row[4].int, size >= 0,
              let checksum = row[5].string, checksum.utf8.count == 16, UInt64(checksum, radix: 16) != nil,
              let state = ManagedFile.State(rawValue: try row[6].requiredText()) else { throw StorageError.corrupt }
        return ManagedFile(id: id, classification: classification, session: session, format: format,
                           logicalBytes: size, checksum: checksum, state: state)
    }
}

func sanitizedFileIO<T>(_ body: () throws -> T) throws -> T {
    do {
        return try body()
    } catch let error as StorageError {
        throw error
    } catch {
        let error = error as NSError
        if error.domain == NSPOSIXErrorDomain { throw fileSystemError(Int32(clamping: error.code)) }
        if let cause = error.userInfo[NSUnderlyingErrorKey] as? NSError, cause.domain == NSPOSIXErrorDomain {
            throw fileSystemError(Int32(clamping: cause.code))
        }
        if error.domain == NSCocoaErrorDomain, error.code == NSFileWriteOutOfSpaceError { throw StorageError.full }
        throw StorageError.io
    }
}
