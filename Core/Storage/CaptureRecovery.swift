import Foundation

public struct CaptureStorageSession: Equatable, Sendable {
    public enum State: String, Sendable { case active, recoverable, saved, needsAttention }

    public let id: StorageID
    public let settingsFingerprint: String
    public let selected: ImageDimensions
    public let output: ImageDimensions?
    public let mode: String
    public let lens: String
    public let format: String
    public let elapsedSeconds: Double
    public let exposureSeconds: Double
    public let checkpointVersion: Int
    public let state: State

    public init(id: StorageID, settingsFingerprint: String, selected: ImageDimensions,
                output: ImageDimensions?, mode: String, lens: String, format: String,
                elapsedSeconds: Double = 0, exposureSeconds: Double = 0, checkpointVersion: Int = 1,
                state: State = .active) throws {
        guard [settingsFingerprint, mode, lens, format].allSatisfy({
            (1...256).contains($0.utf8.count) && !$0.unicodeScalars.contains { $0.value < 32 }
        }), elapsedSeconds.isFinite, exposureSeconds.isFinite, elapsedSeconds >= 0, exposureSeconds >= 0,
            checkpointVersion > 0 else { throw StorageError.invalidInput }
        self.id = id
        self.settingsFingerprint = settingsFingerprint
        self.selected = selected
        self.output = output
        self.mode = mode
        self.lens = lens
        self.format = format
        self.elapsedSeconds = elapsedSeconds
        self.exposureSeconds = exposureSeconds
        self.checkpointVersion = checkpointVersion
        self.state = state
    }
}

public struct CaptureCheckpointReference: Equatable, Sendable {
    public enum Generation: String, Sendable { case a, b }
    public let generation: Generation
    public let frameCount: UInt64
    public let createdAt: Date
}

public struct RecoveredCapture: Sendable {
    public let stack: LinearStack
    public let generation: CaptureCheckpointReference.Generation
    public let recordedCheckpoint: CaptureCheckpointReference?
    public var metadataMatchesCheckpoint: Bool {
        recordedCheckpoint?.frameCount == stack.acceptedFrames && recordedCheckpoint?.generation == generation
    }
}

extension UserStorage {
    public func createCaptureSession(_ session: CaptureStorageSession) throws {
        try database.execute("""
            INSERT INTO capture_session VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, NULL, 0, ?)
            """, [.text(session.id.value), .text(session.settingsFingerprint),
                  .integer(Int64(session.selected.width)), .integer(Int64(session.selected.height)),
                  session.output.map { .integer(Int64($0.width)) } ?? .null,
                  session.output.map { .integer(Int64($0.height)) } ?? .null,
                  .text(session.mode), .text(session.lens), .text(session.format),
                  .real(session.elapsedSeconds), .real(session.exposureSeconds),
                  .integer(Int64(session.checkpointVersion)), .text(session.state.rawValue)])
    }

    public func captureSession(_ id: StorageID) throws -> CaptureStorageSession? {
        try database.query("""
            SELECT settings_fingerprint,selected_width,selected_height,output_width,output_height,
                   mode,lens,format,elapsed_seconds,exposure_seconds,checkpoint_version,state
            FROM capture_session WHERE id=?
            """, [.text(id.value)]) { row in
            let selected = try Self.dimensions(row[1], row[2], optional: false)
            let output = try Self.dimensions(row[3], row[4], optional: true)
            guard let selected, let elapsed = row[8].number, let exposure = row[9].number,
                  let version = row[10].int.flatMap(Int.init(exactly:)),
                  let state = row[11].string.flatMap(CaptureStorageSession.State.init(rawValue:)) else {
                throw StorageError.corrupt
            }
            return try CaptureStorageSession(id: id, settingsFingerprint: row[0].requiredText(), selected: selected,
                                             output: output, mode: row[5].requiredText(), lens: row[6].requiredText(),
                                             format: row[7].requiredText(), elapsedSeconds: elapsed,
                                             exposureSeconds: exposure, checkpointVersion: version, state: state)
        }.first
    }

    public func setCaptureOutput(_ dimensions: ImageDimensions, for id: StorageID, fingerprint: String) throws {
        guard let session = try captureSession(id), session.settingsFingerprint == fingerprint,
              session.state == .active, session.output == nil || session.output == dimensions else {
            throw StorageError.invalidInput
        }
        try database.execute("UPDATE capture_session SET output_width=?,output_height=? WHERE id=?",
                             [.integer(Int64(dimensions.width)), .integer(Int64(dimensions.height)), .text(id.value)])
    }

    public func recordedCheckpoint(_ id: StorageID) throws -> CaptureCheckpointReference? {
        try database.query("SELECT generation,frame_count,checkpoint_utc FROM capture_session WHERE id=?",
                           [.text(id.value)]) { row -> CaptureCheckpointReference? in
            guard row[0] != .null else { return nil }
            guard let generation = row[0].string.flatMap(CaptureCheckpointReference.Generation.init(rawValue:)),
                  let count = row[1].int.flatMap(UInt64.init(exactly:)), count > 0, let timestamp = row[2].number else {
                throw StorageError.corrupt
            }
            return CaptureCheckpointReference(generation: generation, frameCount: count,
                                              createdAt: Date(timeIntervalSince1970: timestamp))
        }.first ?? nil
    }

    /// Publishes the existing CPU monochrome v1 checkpoint, then records its observed generation in SQLite.
    public func saveCheckpoint(_ stack: LinearStack, for id: StorageID, fingerprint: String,
                               elapsedSeconds: Double, exposureSeconds: Double, at date: Date) throws {
        try sanitizedFileIO {
            guard let session = try captureSession(id) else { throw StorageError.missing }
            guard session.state == .active || session.state == .recoverable,
                  session.settingsFingerprint == fingerprint,
                  elapsedSeconds.isFinite, exposureSeconds.isFinite, date.timeIntervalSince1970.isFinite,
                  elapsedSeconds >= session.elapsedSeconds, exposureSeconds >= session.exposureSeconds,
                  stack.dimensions == session.output, let frames = Int64(exactly: stack.acceptedFrames) else {
                throw StorageError.invalidInput
            }
            let (store, folder) = try checkpointStore(session, create: true)
            let generation: CaptureCheckpointReference.Generation
            do {
                generation = try store.saveGeneration(stack)
            } catch CheckpointError.staleGeneration {
                // A prior call may have published and been interrupted before the metadata update.
                guard let existing = try store.restoreGeneration(), existing.stack.acceptedFrames == stack.acceptedFrames,
                      existing.stack.sums == stack.sums else { throw StorageError.recoveryRequired }
                generation = existing.slot
            } catch is CheckpointError {
                throw StorageError.recoveryRequired
            }
            try folder.synchronize()
            try fault(.afterPublish)
            try database.transaction {
                try database.execute("""
                    UPDATE capture_session SET elapsed_seconds=?, exposure_seconds=?, checkpoint_utc=?,
                        generation=?, frame_count=?, state='recoverable' WHERE id=?
                    """, [.real(elapsedSeconds), .real(exposureSeconds), .real(date.timeIntervalSince1970),
                          .text(generation.rawValue), .integer(frames), .text(id.value)])
                try database.execute("""
                    INSERT INTO recovery_job(session_id,state,updated_utc) VALUES (?,'recoverable',?)
                    ON CONFLICT(session_id) DO UPDATE SET state=excluded.state,updated_utc=excluded.updated_utc
                    """, [.text(id.value), .real(date.timeIntervalSince1970)])
            }
        }
    }

    public func recoverCheckpoint(_ id: StorageID, fingerprint: String) throws -> RecoveredCapture? {
        guard let session = try captureSession(id), session.settingsFingerprint == fingerprint else {
            throw StorageError.invalidInput
        }
        return try sanitizedFileIO {
            do {
                let (store, _) = try checkpointStore(session, create: false)
                guard let checkpoint = try store.restoreGeneration() else { return nil }
                return RecoveredCapture(stack: checkpoint.stack, generation: checkpoint.slot,
                                        recordedCheckpoint: try recordedCheckpoint(id))
            } catch StorageError.missing {
                guard try recordedCheckpoint(id) == nil else { throw StorageError.recoveryRequired }
                return nil
            } catch is CheckpointError {
                throw StorageError.recoveryRequired
            }
        }
    }

    private func checkpointStore(_ session: CaptureStorageSession,
                                 create: Bool) throws -> (CheckpointStore, SafeDirectory) {
        guard session.checkpointVersion == 1 else { throw StorageError.futureVersion(session.checkpointVersion) }
        guard let dimensions = session.output else { throw StorageError.invalidInput }
        let folder = try storageDirectories.captures.folder(session.id.value, create: create)
        for file in ["checkpoint-a.stack", "checkpoint-b.stack", "checkpoint.pending"] {
            _ = try folder.regularEntry(file)
        }
        return (try CheckpointStore(directory: folder.url, dimensions: dimensions), folder)
    }

    private static func dimensions(_ width: SQLValue, _ height: SQLValue,
                                   optional: Bool) throws -> ImageDimensions? {
        if optional, width == .null, height == .null { return nil }
        guard let w = width.int.flatMap(Int.init(exactly:)), let h = height.int.flatMap(Int.init(exactly:)),
              let result = ImageDimensions(width: w, height: h) else { throw StorageError.corrupt }
        return result
    }
}
