import Foundation
import Testing
@testable import StarryCore

private struct StorageFixture {
    let root: URL
    let locations: StorageLocations
    var support: URL { root.appendingPathComponent("StarryObservation", isDirectory: true) }
    var database: URL { support.appendingPathComponent("UserDatabase/user.sqlite") }

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("starry-tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        locations = StorageLocations(support: root, caches: root, temporary: root)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }

    func seedUser(version: Int) throws {
        _ = try StorageDirectories(locations: locations)
        let db = try SQLiteConnection(path: database.path, mode: .create)
        try db.transaction {
            for step in 1...version { try StorageSchema.apply("user-v\(step)", to: db) }
            try db.execute("INSERT INTO observation VALUES (?, ?, ?, ?, ?, ?, NULL, NULL)",
                           [.text("old"), .text("obsolete:stable"), .text("旧"), .real(0), .text("GMT"), .text("기록")])
        }
    }

    func seedCatalog() throws -> URL {
        let url = root.appendingPathComponent("synthetic.sqlite")
        let db = try SQLiteConnection(path: url.path, mode: .create)
        try db.transaction {
            try StorageSchema.apply("catalog-v1", to: db)
            try db.executeScript("""
                INSERT INTO source VALUES ('s','Synthetic test','fixture','1','test only','Starry fixture');
                INSERT INTO object VALUES ('fx:a','deepSky','s'),('fx:b','deepSky','s'),('fx:m','planet','s');
                INSERT INTO astrometry(object_id,frame,epoch,ra_degrees,dec_degrees,visual_magnitude)
                    VALUES ('fx:a','ICRS','J2000',0,3,4.1),('fx:b','ICRS','J2000',0,5,4.1);
                INSERT INTO moving_model VALUES ('fx:m','synthetic','fixture','ICRS','J2000','TT',0,100,'s');
                INSERT INTO identifier_claim VALUES
                    ('TEST','101','101','fx:a','s','verified','fixture crosswalk'),
                    ('ALT','7','7','fx:a','s','verified','fixture crosswalk'),
                    ('TEST','202','202','fx:a','s','unresolved','collision'),
                    ('TEST','202','202','fx:b','s','unresolved','collision');
                INSERT INTO identifier_resolution VALUES
                    ('TEST','101','resolved','fx:a','s','verified fixture crosswalk'),
                    ('ALT','7','resolved','fx:a','s','verified fixture crosswalk'),
                    ('TEST','202','ambiguous',NULL,NULL,'collision');
                """)
            for locale in LocaleRegistry.standard.entries {
                try db.execute("INSERT INTO locale VALUES (?)", [.text(locale.id)])
            }
            let spellings = [( "ja", "試験"), ("en", "Fíxture"), ("zh-Hans", "样本"),
                             ("zh-Hant", "樣本"), ("ar", "اِخْتِبَار")]
            for (locale, spelling) in spellings {
                try db.execute("""
                    INSERT INTO localized_text VALUES ('fx:a',?,?,'local','Beginner','Expert',?,'REVIEW_PENDING','1','s','fixture')
                    """, [.text(locale), .text(spelling), .text(locale == "ar" ? "DRAFT" : "REVIEWED")])
                for id in ["fx:a", "fx:b"] {
                    let alias = CatalogAlias(objectID: NavigationID(id)!, language: locale, spelling: spelling)
                    try db.execute("INSERT INTO alias VALUES (?,?,?,?,?,?)",
                                   [.text(locale), .text(alias.searchText), .text(id), .text(spelling), .text("s"),
                                    .text(locale == "ar" ? "DRAFT" : "REVIEWED")])
                }
            }
        }
        return url
    }
}

@Suite("SQLite and storage foundations")
struct StorageTests {
    @Test func transactionRollbackAndSafeBindings() throws {
        let db = try SQLiteConnection(path: ":memory:", mode: .create)
        try db.executeScript("""
            CREATE TABLE owner (id INTEGER PRIMARY KEY);
            CREATE TABLE child (id INTEGER PRIMARY KEY, owner_id INTEGER REFERENCES owner(id), value TEXT);
            """)
        let userText = "試験 ☄️ ' ; \u{0000} 끝"
        #expect(throws: StorageError.full) {
            try db.transaction {
                try db.execute("INSERT INTO owner VALUES (?)", [.integer(1)])
                throw StorageError.full
            }
        }
        #expect(try db.scalarInt("SELECT count(*) FROM owner") == 0)
        #expect(throws: StorageError.constraint) {
            try db.execute("INSERT INTO child VALUES (1,1,NULL)")
        }
        try db.transaction {
            try db.execute("INSERT INTO owner VALUES (1)")
            try db.execute("INSERT INTO child VALUES (?,?,?)", [.integer(1), .integer(1), .text(userText)])
            try db.execute("INSERT INTO child VALUES (2,1,NULL)")
        }
        #expect(try db.query("SELECT value FROM child ORDER BY id", map: { $0[0] }) == [.text(userText), .null])
        #expect(throws: StorageError.invalidInput) { try db.execute("INSERT INTO owner VALUES (?)", [.real(.infinity)]) }
        #expect(throws: StorageError.constraint) { try db.execute("INSERT INTO owner VALUES (1)") }
        try db.verify()
        db.close()
        #expect(throws: StorageError.unavailable) { try db.scalarInt("SELECT 1") }
    }

    @Test func contentionAndReadOnlySQLite() throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let path = fixture.root.appendingPathComponent("db").path
        let writer = try SQLiteConnection(path: path, mode: .create)
        try writer.executeScript("CREATE TABLE sample (id INTEGER)")
        let reader = try SQLiteConnection(path: path, mode: .readOnly)
        let other = try SQLiteConnection(path: path, mode: .readWrite, busyMilliseconds: 5)
        try writer.transaction {
            try writer.execute("INSERT INTO sample VALUES (1)")
            #expect(try reader.scalarInt("SELECT count(*) FROM sample") == 0)
            #expect(throws: StorageError.readOnly) { try reader.execute("INSERT INTO sample VALUES (2)") }
            #expect(throws: StorageError.busy) { try other.execute("INSERT INTO sample VALUES (3)") }
        }
        #expect(try reader.scalarInt("SELECT count(*) FROM sample") == 1)
        try other.execute("INSERT INTO sample VALUES (3)")
        #expect(try reader.scalarInt("SELECT count(*) FROM sample") == 2)
    }

    @Test func runningSQLiteQueryCancelsAndReleasesItsStatement() async throws {
        let started = AsyncStream.makeStream(of: Void.self)
        let worker = Task.detached {
            let db = try SQLiteConnection(path: ":memory:", mode: .create)
            do {
                _ = try db.query("""
                    WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<1000000000)
                    SELECT i FROM n
                    """) { row in
                    if row[0].int == 1 { started.continuation.yield(()) }
                    return row[0].int
                }
                return false
            } catch StorageError.cancelled {
                db.close()
                return true
            }
        }
        for await _ in started.stream {
            worker.cancel()
            break
        }
        started.continuation.finish()
        #expect(try await worker.value)
    }

    @Test func concurrentActorWritesAndStableReferences() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let store = try UserStorage(locations: fixture.locations)
        #expect(try await store.schemaVersion() == 3)
        #expect(throws: StorageError.busy) { try UserStorage(locations: fixture.locations) }
        let object = try #require(NavigationID("old:catalog"))
        try await withThrowingTaskGroup(of: Void.self) { group in
            for i in 0..<24 {
                group.addTask {
                    let id = try #require(StorageID("record-\(i)"))
                    let note = try StoredObservation(id: id, objectID: object, objectLabel: "空",
                                                     observedAt: Date(timeIntervalSince1970: Double(i)),
                                                     timeZone: try #require(TimeZone(identifier: "Asia/Tokyo")),
                                                     notes: "🌌 헤일로", location: .init(latitude: 0, longitude: 180))
                    try await store.saveObservation(note)
                    #expect(try await store.observation(id) == note)
                }
            }
            try await group.waitForAll()
        }
        try await store.setFavorite(object, label: "空", at: Date(timeIntervalSince1970: 0))
        #expect(try await store.isFavorite(object))
        try await store.removeFavorite(object)
        #expect(try await !store.isFavorite(object))
        let id = try #require(StorageID("record-1"))
        try await store.deleteObservation(id)
        #expect(try await store.observation(id) == nil)
        try await store.validate()
        await store.close()
        let reopened = try UserStorage(locations: fixture.locations)
        #expect(try await reopened.observation(StorageID("record-2")!)?.objectID == object)
        await reopened.close()
    }

    @Test(arguments: [1, 2]) func migrationPreservesRowsAndVerifiedBackup(version: Int) async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        try fixture.seedUser(version: version)
        let store = try UserStorage(locations: fixture.locations)
        #expect(try await store.schemaVersion() == 3)
        #expect(try await store.observation(StorageID("old")!)?.notes == "기록")
        await store.close()
        let copies = try FileManager.default.contentsOfDirectory(at: fixture.support.appendingPathComponent("UserDatabase/MigrationBackups"),
                                                                 includingPropertiesForKeys: nil)
        let backup = try #require(copies.first(where: { $0.pathExtension == "sqlite" }))
        let snapshot = try SQLiteConnection(path: backup.path, mode: .readOnly)
        try snapshot.verify(full: true)
        #expect(try snapshot.scalarInt("PRAGMA user_version") == Int64(version))
        #expect(try snapshot.scalarInt("SELECT count(*) FROM observation") == 1)
    }

    @Test func fullDuringUpgradeRollsBackEveryVersionAndReopens() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        try fixture.seedUser(version: 1)
        #expect(throws: StorageError.full) {
            try UserStorage(locations: fixture.locations) {
                if $0 == .migration(3) { throw StorageError.full }
            }
        }
        let db = try SQLiteConnection(path: fixture.database.path, mode: .readOnly)
        #expect(try db.scalarInt("PRAGMA user_version") == 1)
        #expect(try db.scalarInt("SELECT count(*) FROM sqlite_schema WHERE name='capture_session'") == 0)
        db.close()
        let store = try UserStorage(locations: fixture.locations)
        #expect(try await store.observation(StorageID("old")!)?.objectID == NavigationID("obsolete:stable"))
        await store.close()
    }

    @Test func cancellationDuringDDLLeavesPreviousVersionIntact() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        try fixture.seedUser(version: 1)
        let cancelled = try await Task.detached {
            do {
                _ = try UserStorage(locations: fixture.locations) {
                    if $0 == .migration(2) { withUnsafeCurrentTask { $0?.cancel() } }
                }
                return false
            } catch StorageError.cancelled { return true }
        }.value
        #expect(cancelled)
        let db = try SQLiteConnection(path: fixture.database.path, mode: .readOnly)
        #expect(try db.scalarInt("PRAGMA user_version") == 1)
        #expect(try db.scalarInt("SELECT count(*) FROM observation") == 1)
    }

    @Test func futureForeignAndDamagedDatabasesAreNotReplaced() throws {
        let future = try StorageFixture()
        let damaged = try StorageFixture()
        let wrong = try StorageFixture()
        defer { future.remove(); damaged.remove(); wrong.remove() }
        try future.seedUser(version: 1)
        let futureDB = try SQLiteConnection(path: future.database.path, mode: .readWrite)
        try futureDB.executeScript("PRAGMA user_version=90")
        futureDB.close()
        #expect(throws: StorageError.futureVersion(90)) { try UserStorage(locations: future.locations) }
        let unchanged = try SQLiteConnection(path: future.database.path, mode: .readOnly)
        #expect(try unchanged.scalarInt("PRAGMA user_version") == 90)
        _ = try StorageDirectories(locations: damaged.locations)
        let bytes = Data("damaged database fixture".utf8)
        try bytes.write(to: damaged.database)
        #expect(throws: StorageError.corrupt) { try UserStorage(locations: damaged.locations) }
        #expect(try Data(contentsOf: damaged.database) == bytes)
        _ = try StorageDirectories(locations: wrong.locations)
        let wrongDB = try SQLiteConnection(path: wrong.database.path, mode: .create)
        try wrongDB.executeScript("CREATE TABLE unrelated (id INTEGER)")
        wrongDB.close()
        #expect(throws: StorageError.wrongDatabase) { try UserStorage(locations: wrong.locations) }
    }

    @Test func catalogIndexesAndCrosswalkAreIndependentOfUserRecords() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let url = try fixture.seedCatalog()
        let catalog = try CatalogDatabase(readOnly: url)
        let id = try #require(NavigationID("fx:a"))
        #expect(try await catalog.object(id)?.rightAscensionDegrees == 0)
        #expect(try await catalog.object(NavigationID("fx:m")!)?.rightAscensionDegrees == nil)
        #expect(try await catalog.identity(CatalogDesignation(namespace: "test", number: "１０１")!) == .resolved(id))
        #expect(try await catalog.identity(CatalogDesignation(namespace: "alt", number: "7")!) == .resolved(id))
        #expect(try await catalog.identity(CatalogDesignation(namespace: "test", number: "202")!) == .ambiguous)
        #expect(try await catalog.identity(CatalogDesignation(namespace: "test", number: "999")!) == .unknown)
        #expect(try await catalog.objects(kind: .deepSky, limit: 1).map(\.id) == [id])
        #expect(try await catalog.objects(kind: .deepSky, after: id).map(\.id.value) == ["fx:b"])
        let coordinates = try await catalog.objects(rightAscension: 0...1, declination: -8...8, limit: 1)
        #expect(coordinates.objects.map(\.id) == [id])
        #expect(try await catalog.objects(rightAscension: 0...1, declination: -8...8, after: coordinates.next)
            .objects.map(\.id.value) == ["fx:b"])
        let magnitude = try await catalog.objects(visualMagnitude: 4...5, limit: 1)
        #expect(try await catalog.objects(visualMagnitude: 4...5, after: magnitude.next).objects.map(\.id.value) == ["fx:b"])
        try await catalog.validate()
        await catalog.close()
    }

    @Test func catalogLocaleFallbackUnicodeHomonymsAndReview() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let catalog = try CatalogDatabase(readOnly: fixture.seedCatalog())
        let id = try #require(NavigationID("fx:a"))
        #expect(try await catalog.text(for: id, locale: "zh-CN")?.commonName == "样本")
        #expect(try await catalog.text(for: id, locale: "zh-TW")?.commonName == "樣本")
        #expect(try await catalog.text(for: id, locale: "unknown")?.locale == "ja")
        #expect(try await catalog.text(for: id, locale: "ar")?.locale == "ja")
        #expect(try await catalog.text(for: id, locale: "en")?.beginner == nil)
        #expect(try await catalog.aliases("اِخْ", locale: "ar").isEmpty)
        let first = try #require(try await catalog.aliases("ＦＩＸ", locale: "en", limit: 1).first)
        #expect(first.alias.objectID == id)
        #expect(try await catalog.aliases("fíx", locale: "en", after: first.cursor).map(\.alias.objectID.value) == ["fx:b"])
        #expect(try await catalog.aliases("樣", locale: "zh-Hant").count == 2)
        await #expect(throws: StorageError.invalidInput) { try await catalog.aliases("a", locale: "no locale") }
        await catalog.close()
    }

    @Test func queryPlansUseSearchIndexes() throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let db = try SQLiteConnection(path: fixture.seedCatalog().path, mode: .readOnly)
        let checks: [(String, [SQLValue], String)] = [
            (CatalogDatabase.identityQuery, [.text("TEST"), .text("101")], "identifier_resolution"),
            (CatalogDatabase.kindQuery, [.text("deepSky"), .text(""), .integer(3)], "object_kind_id"),
            (CatalogDatabase.coordinateQuery, [.real(0), .real(30), .real(-9), .real(9), .real(0), .text(""), .integer(3)], "astrometry_ra_dec"),
            (CatalogDatabase.magnitudeQuery, [.real(0), .real(9), .real(0), .text(""), .integer(3)], "astrometry_magnitude"),
            (CatalogDatabase.aliasQuery, [.text("en"), .text("fix"), .text("fiy"), .text("fix"), .text(""), .text(""), .integer(3)], "PRIMARY KEY")
        ]
        for (sql, args, requiredIndex) in checks {
            let plan = try db.query("EXPLAIN QUERY PLAN " + sql, args, map: { try $0[3].requiredText() })
            #expect(plan.contains { $0.contains("SEARCH") && $0.contains(requiredIndex) }, "\(plan)")
            #expect(!plan.contains { $0.contains("SCAN") || $0.contains("TEMP B-TREE") }, "\(plan)")
        }
        let capabilities = try SQLiteCapabilities.probe()
        #expect(!capabilities.version.isEmpty)
        print("DEV04 SQLite \(capabilities.version) FTS5=\(capabilities.fts5)")
    }
}

@Suite("Private files and recovery")
struct StorageFileTests {
    @Test func pathPolicyRejectsTraversalSymlinkAndHardLink() throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let parent = try SafeDirectory(trustedBase: fixture.root)
        for name in ["../outside", "/outside", ".", "..", "a/b", "a\\b", "a\u{0000}", String(repeating: "a", count: 180)] {
            #expect(StorageID(name) == nil)
            #expect(throws: StorageError.invalidInput) { try parent.folder(name, create: true) }
        }
        let outside = fixture.root.appendingPathComponent("outside")
        try Data([77]).write(to: outside)
        let manager = FileManager.default
        try manager.createSymbolicLink(at: fixture.root.appendingPathComponent("linked"), withDestinationURL: outside)
        #expect(throws: StorageError.unsafeEntry) { try parent.openRead("linked") }
        #expect(throws: StorageError.unsafeEntry) { try parent.removeFile("linked") }
        try manager.linkItem(at: outside, to: fixture.root.appendingPathComponent("hardlink"))
        #expect(throws: StorageError.unsafeEntry) { try parent.openRead("hardlink") }
        #expect(try Data(contentsOf: outside) == Data([77]))
        try manager.createSymbolicLink(at: fixture.root.appendingPathComponent("StarryObservation"),
                                      withDestinationURL: fixture.root)
        #expect(throws: StorageError.unsafeEntry) { try UserStorage(locations: fixture.locations) }
    }

    @Test func publishDoesNotOverwriteUnexpectedDestination() throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let dir = try SafeDirectory(trustedBase: fixture.root)
        let staging = try dir.createFile("incoming")
        try staging.write(contentsOf: Data([1]))
        try staging.synchronize()
        try staging.close()
        let target = fixture.root.appendingPathComponent("owned")
        try Data([9]).write(to: target)
        #expect(throws: StorageError.collision) { try dir.publish("incoming", as: "owned") }
        #expect(try Data(contentsOf: target) == Data([9]))
        #expect(try dir.size("incoming")?.logical == 1)
    }

    @Test func anUnknownFileIsCountedAndPreserved() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let store = try UserStorage(locations: fixture.locations)
        let unknown = fixture.support.appendingPathComponent("Preserved/unindexed.payload")
        try Data([42]).write(to: unknown)
        let report = try await store.reconcile()
        #expect(report.unregistered == 1)
        #expect(try Data(contentsOf: unknown) == Data([42]))
        await #expect(throws: StorageError.collision) {
            try await store.store(Data([7]), id: StorageID("unindexed")!, classification: .preserved, format: .metadata)
        }
        await store.close()
    }

    @Test(arguments: [StorageFaultPoint.afterStage, .afterPublish])
    func relaunchReconcilesStagedAndPublishedFiles(point: StorageFaultPoint) async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let id = try #require(StorageID("recover-test"))
        let original = Data([3, 4, 5, 6])
        let broken = try UserStorage(locations: fixture.locations) {
            if $0 == point { throw StorageError.full }
        }
        await #expect(throws: StorageError.full) {
            try await broken.store(original, id: id, classification: .preserved, format: .raw)
        }
        #expect(try await broken.file(id)?.state == .pending)
        await broken.close()

        let reopened = try UserStorage(locations: fixture.locations)
        let report = try await reopened.reconcile()
        #expect(report.recoverable + report.committed == 1)
        #expect(try await reopened.verifiedBytes(id, maximumBytes: 8) == original)
        #expect(try await reopened.reconcile().unregistered == 0)
        #expect(try await reopened.store(original, id: id, classification: .preserved, format: .raw).state == .committed)
        await #expect(throws: StorageError.collision) {
            try await reopened.store(Data([0, 4, 5, 6]), id: id, classification: .preserved, format: .raw)
        }
        await reopened.close()
    }

    @Test func failedStagingAndMissingFilesCanRetry() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let id = StorageID("pending")!
        let failed = try UserStorage(locations: fixture.locations) {
            if $0 == .beforeStage { throw StorageError.full }
        }
        await #expect(throws: StorageError.full) {
            try await failed.store(Data([44]), id: id, classification: .workspace, format: .workspace)
        }
        await failed.close()
        let reopened = try UserStorage(locations: fixture.locations)
        #expect(try await reopened.reconcile().missing == 1)
        #expect(try await reopened.file(id)?.state == .missing)
        let stored = try await reopened.store(Data([44]), id: id, classification: .workspace, format: .workspace)
        #expect(stored.state == .committed)
        let path = fixture.support.appendingPathComponent("Workspace/pending.payload")
        try FileManager.default.removeItem(at: path)
        #expect(try await reopened.reconcile().missing == 1)
        await reopened.close()
    }

    @Test func corruptedMetadataAndPayloadStayInQuarantine() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let id = StorageID("broken")!
        let store = try UserStorage(locations: fixture.locations)
        _ = try await store.store(Data([10]), id: id, classification: .preserved, format: .metadata)
        let file = fixture.support.appendingPathComponent("Preserved/broken.payload")
        try Data([20]).write(to: file)
        await #expect(throws: StorageError.corrupt) { try await store.verifyFile(id) }
        try Data([20, 20]).write(to: file)
        #expect(try await store.reconcile().quarantined == 1)
        #expect(try await store.file(id)?.state == .quarantined)
        #expect(try Data(contentsOf: file) == Data([20, 20]))
        await store.close()

        let injected = try SQLiteConnection(path: fixture.database.path, mode: .readWrite)
        try injected.execute("UPDATE file_record SET format='unknown' WHERE id='broken'")
        injected.close()
        let reopened = try UserStorage(locations: fixture.locations)
        await #expect(throws: StorageError.corrupt) { try await reopened.file(id) }
        #expect(try Data(contentsOf: file) == Data([20, 20]))
        await reopened.close()
    }

    @Test(arguments: [StorageFaultPoint.beforeDelete, .afterDelete])
    func cacheDeletionRetriesAndProtectsUserFiles(point: StorageFaultPoint) async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let store = try UserStorage(locations: fixture.locations) {
            if $0 == point { throw StorageError.io }
        }
        let cache = StorageID("thumb")!
        let protected = StorageID("original")!
        _ = try await store.store(Data([9]), id: cache, classification: .cache, format: .thumbnail)
        _ = try await store.store(Data([2]), id: protected, classification: .preserved, format: .raw)
        await #expect(throws: StorageError.invalidInput) { try await store.evictCache(protected) }
        await #expect(throws: StorageError.io) { try await store.evictCache(cache) }
        #expect(try await store.file(cache)?.state == .deleteRequested)
        await store.close()
        let reopened = try UserStorage(locations: fixture.locations)
        #expect(try await reopened.reconcile().removedCaches == 1)
        #expect(try await reopened.file(cache) == nil)
        #expect(try await reopened.verifiedBytes(protected, maximumBytes: 8) == Data([2]))
        await reopened.close()
    }

    @Test func fileStreamUsagePolicyAndBudget() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let inputURL = fixture.root.appendingPathComponent("stream")
        let body = Data(repeating: 129, count: 512 * 1_024 + 7)
        try body.write(to: inputURL)
        let input = try FileHandle(forReadingFrom: inputURL)
        let store = try UserStorage(locations: fixture.locations)
        let id = StorageID("streamed")!
        let record = try await store.store(input: input, id: id, classification: .preserved, format: .raw)
        #expect(record.logicalBytes == body.count)
        #expect(try await store.usage().classes[.preserved]?.logical == Int64(body.count))
        #expect(try await store.usage().availableBytes > 0)
        #expect(try await store.verifiedBytes(id, maximumBytes: body.count) == body)
        await #expect(throws: StorageError.invalidInput) { try await store.verifiedBytes(id, maximumBytes: 1) }
        #expect(ManagedFileClass.allCases.filter(\.includedInBackup) == [.preserved])
        #expect(ManagedFileClass.allCases.filter(\.allowsCacheEviction) == [.cache])
        let size = ImageDimensions(width: 12_000, height: 8_000)!
        let budget = try StorageBudget(dimensions: size, channels: 3, bytesPerChannel: 2,
                                       simultaneousStagingFiles: 1, additionalHeadroomBytes: 10)
        #expect(budget.estimatedOutputBytes == 576_000_000)
        #expect(budget.requiredAdditionalBytes == 1_152_000_010)
        #expect(!budget.fits(availableBytes: budget.requiredAdditionalBytes - 1))
        #expect(throws: StorageError.overflow) {
            try StorageBudget(dimensions: ImageDimensions(width: Int.max, height: 1)!, channels: 2,
                              bytesPerChannel: 2, simultaneousStagingFiles: 1)
        }
        try input.close()
        await store.close()
    }

    @Test func sessionSeparationAndLastGoodCheckpointAfterCorruption() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let dims = ImageDimensions(width: 2, height: 1)!
        let id = StorageID("capture-session")!
        let otherID = StorageID("second-session")!
        let store = try UserStorage(locations: fixture.locations)
        let timestamp = Date(timeIntervalSince1970: 1)
        for item in [id, otherID] {
            let session = try CaptureStorageSession(id: item, settingsFingerprint: "test-options", selected: dims,
                                                    output: dims, mode: "synthetic", lens: "test", format: "test")
            try await store.createCaptureSession(session)
        }
        var stack = LinearStack(dimensions: dims)
        try stack.acceptAligned([0.2, 0.9], tilePixels: 1)
        try await store.saveCheckpoint(stack, for: id, fingerprint: "test-options", elapsedSeconds: 1,
                                       exposureSeconds: 0.1, at: timestamp)
        try stack.acceptAligned([0.4, 0.4], tilePixels: 1)
        try await store.saveCheckpoint(stack, for: id, fingerprint: "test-options", elapsedSeconds: 2,
                                       exposureSeconds: 0.2, at: timestamp)
        #expect(try await store.recoverCheckpoint(id, fingerprint: "test-options")?.metadataMatchesCheckpoint == true)
        #expect(try await store.recoverCheckpoint(otherID, fingerprint: "test-options") == nil)
        await #expect(throws: StorageError.invalidInput) { try await store.recoverCheckpoint(id, fingerprint: "wrong") }
        let file = fixture.support.appendingPathComponent("CaptureSessions/capture-session/checkpoint-b.stack")
        try Data([9]).write(to: file)
        await store.close()
        let reopened = try UserStorage(locations: fixture.locations)
        let result = try #require(try await reopened.recoverCheckpoint(id, fingerprint: "test-options"))
        #expect(result.stack.acceptedFrames == 1)
        #expect(result.generation == .a)
        #expect(!result.metadataMatchesCheckpoint)
        #expect(try Data(contentsOf: file) == Data([9]))
        #expect(try await reopened.usage().classes[.recovery]?.logical == 57)
        await reopened.close()
    }

    @Test func interruptedCheckpointPublicationRetainsUnrecordedGeneration() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let dims = ImageDimensions(width: 1, height: 1)!
        let id = StorageID("checkpoint")!
        let store = try UserStorage(locations: fixture.locations) {
            if $0 == .afterPublish { throw StorageError.io }
        }
        try await store.createCaptureSession(CaptureStorageSession(id: id, settingsFingerprint: "cfg", selected: dims,
            output: dims, mode: "test", lens: "test", format: "test"))
        var stack = LinearStack(dimensions: dims)
        try stack.acceptAligned([0.5], tilePixels: 1)
        let date = Date(timeIntervalSince1970: 1)
        await #expect(throws: StorageError.io) {
            try await store.saveCheckpoint(stack, for: id, fingerprint: "cfg", elapsedSeconds: 1, exposureSeconds: 1, at: date)
        }
        await store.close()
        let reopened = try UserStorage(locations: fixture.locations)
        #expect(try await reopened.recoverCheckpoint(id, fingerprint: "cfg")?.stack.acceptedFrames == 1)
        #expect(try await reopened.recordedCheckpoint(id) == nil)
        try await reopened.saveCheckpoint(stack, for: id, fingerprint: "cfg", elapsedSeconds: 1, exposureSeconds: 1, at: date)
        #expect(try await reopened.recoverCheckpoint(id, fingerprint: "cfg")?.metadataMatchesCheckpoint == true)
        await reopened.close()
    }
}

extension StorageFileTests {
    @Test func referencesAndObservationDeletionPreserveFileOwnership() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let store = try UserStorage(locations: fixture.locations)
        let recordID = StorageID("observation")!
        let attachment = StorageID("attachment")!
        let cache = StorageID("cache-file")!
        let observation = try StoredObservation(id: recordID, objectID: nil, objectLabel: nil, observedAt: .now,
                                               timeZone: TimeZone(secondsFromGMT: 0)!, notes: "")
        try await store.saveObservation(observation)
        _ = try await store.store(Data([33]), id: attachment, classification: .preserved, format: .metadata)
        _ = try await store.store(Data([44]), id: cache, classification: .cache, format: .thumbnail)
        try await store.attachPreservedFile(attachment, to: recordID)
        try await store.attachPreservedFile(attachment, to: recordID)
        await #expect(throws: StorageError.invalidInput) { try await store.attachPreservedFile(cache, to: recordID) }
        try await store.deleteObservation(recordID)
        #expect(try await store.verifiedBytes(attachment, maximumBytes: 1) == Data([33]))
        await store.close()

        // A damaged/legacy reference to a cache must block unlink before it reaches the filesystem.
        let injected = try SQLiteConnection(path: fixture.database.path, mode: .readWrite)
        try injected.execute("INSERT INTO result VALUES ('result',NULL,'cache-file',NULL,0,1,1,'private')")
        injected.close()
        let reopened = try UserStorage(locations: fixture.locations)
        await #expect(throws: StorageError.constraint) { try await reopened.evictCache(cache) }
        #expect(try await reopened.verifiedBytes(cache, maximumBytes: 1) == Data([44]))
        await reopened.close()
    }
}

extension StorageTests {
    @Test func searchReviewedAliasesAndClaimsWithStablePages() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let url = try fixture.seedCatalog()
        let writer = try SQLiteConnection(path: url.path, mode: .readWrite)
        try writer.executeScript("""
            INSERT INTO identifier_claim VALUES
              ('M','31','M31','fx:a','s','verified','synthetic crosswalk'),
              ('NGC','224','NGC 224','fx:a','s','verified','synthetic crosswalk'),
              ('IC','22a','IC 22A','fx:a','s','unresolved','synthetic collision'),
              ('IC','22a','IC 22A','fx:b','s','unresolved','synthetic collision');
            INSERT INTO identifier_resolution VALUES
              ('M','31','resolved','fx:a','s','synthetic crosswalk'),
              ('NGC','224','resolved','fx:a','s','synthetic crosswalk'),
              ('IC','22a','ambiguous',NULL,NULL,'synthetic collision');
            INSERT INTO alias VALUES ('en','fixture extended','fx:a','Fixture Extended','s','REVIEWED'),
              ('en','a fixture','fx:a','A Fixture','s','REVIEWED');
            """)
        writer.close()
        let db = try await CatalogDatabase.open(readOnly: url)
        let p = try SQLiteCelestialSearch(database: db, manifest: searchManifest("original"))
        #expect(throws: CelestialSearchError.invalidCatalog) { try CelestialSearchEngine(licensed: p) }
        let engine = CelestialSearchEngine(fixture: p)

        let q = try CelestialQuery("Ｆｉ́ｘｔｕｒｅ", locale: "ja")
        let first = try await engine.search(q, limit: 1)
        #expect(first.hits.map(\.id.value) == ["fx:a"])
        #expect(first.hits.first?.match == .officialName)
        #expect(first.hits.first?.name == "試験")
        let cursor = try #require(first.next)
        let second = try await engine.search(q, after: cursor, limit: 1)
        #expect(second.hits.map(\.id.value) == ["fx:b"])
        #expect(second.hits.first?.match == .alias)
        #expect(second.next == nil)

        let substring = try await engine.search(CelestialQuery("xtu", locale: "en"))
        #expect(substring.hits.map(\.id.value) == ["fx:a", "fx:b"])
        #expect(substring.hits.allSatisfy { $0.match == .substring })
        let prefix = try await engine.search(CelestialQuery("fix", locale: "en"))
        #expect(prefix.hits.map(\.id.value) == ["fx:a", "fx:b"])
        #expect(prefix.hits.allSatisfy { $0.match == .prefix })

        for text in ["M31", "Messier 31", "ＮＧＣ ０２２４", "fx:a"] {
            let exact = try await engine.search(CelestialQuery(text, locale: "en"))
            #expect(exact.hits.map(\.id.value) == ["fx:a"])
            #expect(exact.hits.first?.match == .identifier)
        }
        let ambiguous = try await engine.search(CelestialQuery("IC 022A", locale: "en"))
        #expect(ambiguous.identity == .ambiguous)
        #expect(ambiguous.hits.map(\.id.value) == ["fx:a", "fx:b"])
        #expect(try await engine.search(CelestialQuery("NGC 224A", locale: "en")).identity == .unknown)
        #expect(try await engine.search(CelestialQuery("اِخْتِبَار", locale: "ar")).hits.isEmpty)
        #expect(try await engine.search(CelestialQuery("name ' % _ ; --", locale: "en")).hits.isEmpty)

        let changed = try SQLiteCelestialSearch(database: db, manifest: searchManifest("changed"))
        await #expect(throws: CelestialSearchError.invalidCursor) {
            try await CelestialSearchEngine(fixture: changed).search(q, after: cursor)
        }
        await #expect(throws: CelestialSearchError.invalidCursor) {
            try await engine.search(CelestialQuery("fixture", locale: "en"), after: cursor)
        }
        #expect(try await engine.search(CelestialQuery("", locale: "ja", category: .deepSky,
                                                      magnitude: 4...5)).hits.count == 2)
        #expect(try await engine.search(CelestialQuery("", locale: "ja", category: .deepSky,
                                                      magnitude: 2...3)).hits.isEmpty)
        #expect(!(try await engine.search(CelestialQuery("", locale: "ja", category: .galaxy))).catalogAvailable)
        try await db.validate()
    }

    @Test func favoriteIdentitySurvivesReopenCatalogAndConcurrentToggles() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        try fixture.seedUser(version: 3)
        let storage = try UserStorage(locations: fixture.locations)
        let sun = SolarSystemBody.sun.navigationID
        let legacy = try #require(NavigationID("missing:legacy"))
        try await storage.setFavorite(legacy, label: "Prior saved name", at: .distantPast)
        try await storage.setFavorite(sun, label: "太陽", at: .distantPast)
        try await storage.setFavorite(sun, label: "태양", at: .distantPast)
        #expect(try await storage.favoriteIDs(in: [sun, legacy]) == [sun, legacy])
        let page = try await storage.favorites(limit: 1)
        #expect(page.records.map(\.id) == [legacy])
        #expect(page.next == legacy)
        #expect(try await storage.favorites(after: page.next).records.map(\.id) == [sun])
        let toggles = try await withThrowingTaskGroup(of: Bool.self) { group in
            for _ in 0..<8 { group.addTask { try await storage.toggleFavorite(sun, label: "Sun", at: .distantPast) } }
            return try await group.reduce(into: [Bool]()) { $0.append($1) }
        }
        #expect(toggles.filter { $0 }.count == 4)
        await #expect(throws: StorageError.invalidInput) {
            try await storage.toggleFavorite(NavigationID("missing:invalid")!, label: String(repeating: "x", count: 1025),
                                             at: .distantPast)
        }
        await storage.close()
        await #expect(throws: StorageError.unavailable) { try await storage.toggleFavorite(sun, label: nil, at: .distantPast) }

        let reopened = try UserStorage(locations: fixture.locations)
        #expect(try await reopened.isFavorite(sun))
        let saved = try await reopened.favorites()
        #expect(saved.records.first?.label == "Prior saved name")
        #expect(try await CelestialSearchEngine().object(legacy, locale: "en") == nil)
        #expect(try await CelestialSearchEngine().object(sun, locale: "ko")?.id == sun)
        #expect(try await reopened.observation(StorageID("old")!)?.notes == "기록")
        #expect(try await reopened.schemaVersion() == 3)
        try await reopened.removeFavorite(sun)
        #expect(!(try await reopened.isFavorite(sun)))
        try await reopened.validate()
        await reopened.close()
    }

    private func searchManifest(_ revision: String) -> CatalogManifest {
        CatalogManifest(schemaVersion: CatalogDatabase.schemaVersion, dataVersion: revision,
                        createdUTC: "2026-12-13T00:00:00Z",
                        sources: [.init(name: "Fixture", origin: "test", version: "1", license: "test", attribution: "test")],
                        fileSHA256: String(repeating: "0", count: 64), generatorVersion: "test",
                        objectCounts: ["deepSky": 2], review: .synthetic, scope: "Only synthetic candidates", restrictions: [])
    }
}

extension StorageTests {
    @Test func searchTrigramMatchesPortableQueryAndKeepsIndexes() async throws {
        let fixture = try StorageFixture()
        defer { fixture.remove() }
        let file = try fixture.seedCatalog()
        let portable = try await CatalogDatabase.open(readOnly: file)
        let query = try CelestialQuery("xtu", locale: "en")
        let expected = try await portable.search(query, after: nil, limit: 12)
        #expect(expected.hits.count == 2)
        await portable.close()
        let builder = try SQLiteConnection(path: file.path, mode: .readWrite)
        let prefix = try builder.query("EXPLAIN QUERY PLAN " + CatalogDatabase.aliasQuery,
                                      [.text("en"), .text("fix"), .text("fiy"), .text("fix"), .text(""),
                                       .text(""), .integer(20)]) { try $0[3].requiredText() }
        #expect(prefix.contains { $0.contains("PRIMARY KEY") && $0.contains("search_key") })
        let supported = try SQLiteCapabilities.probe().fts5
        if supported {
            try builder.executeScript("""
                CREATE VIRTUAL TABLE alias_trigram USING fts5(search_key, locale_id UNINDEXED,
                    object_id UNINDEXED, spelling UNINDEXED, tokenize='trigram');
                INSERT INTO alias_trigram SELECT search_key,locale_id,object_id,spelling
                    FROM alias WHERE review='REVIEWED';
                """)
        }
        builder.close()
        let reopened = try await CatalogDatabase.open(readOnly: file)
        #expect(try await reopened.search(query, after: nil, limit: 12).hits == expected.hits)
        #expect(await reopened.cachedSearchTrigram == supported)
        let literal = try await reopened.search(CelestialQuery("xtu\" - test", locale: "en"), after: nil, limit: 12)
        #expect(literal.hits.isEmpty)
    }
}
