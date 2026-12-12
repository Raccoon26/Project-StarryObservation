# Offline database architecture

DEV-04 uses the platform SQLite library through the SwiftPM `CSQLite` system module. iOS and macOS use the SDK and the OS library. Ubuntu CI uses the system header and library from `libsqlite3-dev`. This gives Core the same binding, transaction and backup API without an ORM, vendored database, server or runtime download. The app still targets iOS 18.0. Standalone Core still declares iOS 16 and macOS 13. The SQL and data units are reusable from another platform.

| Store | Ownership | Versioning | Contents |
|---|---|---|---|
| Catalog | Read-only `CatalogDatabase` actor. Read directly from a verified bundle or versioned file. | Catalog application ID and schema version 1. Release manifests track the separate data version. | Scientific objects and sources, crosswalk decisions, localized content and aliases. |
| User | `UserStorage` actor with an exclusive advisory owner lock for its app-private area. | User application ID and schema version 3. Ordered migrations run independently of the catalog. | Observations, favorites, plans, equipment, capture metadata and private file references. |

The iOS shell still owns navigation and preferences. Storage clients open the user store with `openApplication()` and the catalog with `open(readOnly:)` off the main executor. Actor operations hold a single owner across each critical section. There is no suspension between database and file operations that form a storage transition. A future startup or foreground storage owner should reconcile the file journal before presenting recovery information. Production screens that depend on the database retain their assigned stages. The Debug-only device check uses fresh, isolated test roots.

Prepared statements bind typed values and finalize within their call. Connections are closed explicitly or at deinitialization. Foreign keys are enabled and verified. The busy timeout is one second on app connections. A SQLite progress handler checks Swift cancellation during large statements. A pending interruption is handled before commit, and rollback itself runs to completion. Errors expose a bounded enum and never include the SQL, paths, notes or coordinates. Views can map it to `StorageAvailability`.

The user database uses a rollback journal in DELETE mode and FULL synchronous commits. One serial writer, small user writes and no shared live writes from the app shell favor this configuration. SQLite's Online Backup API captures a consistent backup including committed WAL contents if an older input uses WAL, before changing journal mode. No file-only database copy is used. [SQLite backup API](https://sqlite.org/backup.html) · [SQLite journal and synchronous pragmas](https://sqlite.org/pragma.html#pragma_journal_mode)

The catalog uses bounded keyset pages backed by B-tree indexes. Locale-specific binary prefix ranges use the derived `CatalogAlias` search key and the original spelling is preserved. A designation can return a resolution, ambiguity or no match. FTS5 is probed on the actual SQLite library through a temporary in-memory table. The catalog works through B-tree indexes in environments with or without FTS5. Tokenization, ranking and multilingual search quality belong to DEV-08 and DATA-07. CJK, Thai and combining-mark behavior need language-specific tests there. [SQLite FTS5](https://sqlite.org/fts5.html)

## Catalog activation contract

DATA-01–08 must deliver a stand-alone, cleanly closed SQLite file with `journal_mode=DELETE`, accompanied by an independently trusted manifest. The manifest records schema and data versions, generation time, pinned source versions, redistribution licenses, attribution, SHA-256, generator version, counts, review and scope. The distribution verifier must compare SHA-256 against bytes, compare declared counts with the database, validate schema, review, license and integrity, and reject unknown versions or WAL sidecars before activation. Manifest metadata validation is implemented in Core. The synthetic benchmark produces a checksum and a deliberately ineligible synthetic manifest. A delivered file and its manifest must derive from a trusted build or distribution channel.

A future update path can stage a verified immutable version alongside the currently active file and atomically publish a small active-version pointer after validating the new reader. Pin the selected version for each connection and retain the previous version while readers use it or until rollback is no longer needed. The bundled catalog can be read in place. User observations retain their stable object IDs and optional recorded labels across catalog changes. No production catalog, download job or activation UI ships with DEV-04.

See [schema](DATABASE_SCHEMA.md), [migration policy](DATA_MIGRATION_POLICY.md) and [verification](DEV-04_VERIFICATION.md).

The DEV-05 catalog adapter reads the v1 astrometry tables, source versions and field provenance without changing the user schema. It distinguishes unsupported frames, incomplete measurements and orbital model validity. [Astronomical coordinate and catalog convention](ASTRONOMY_COORDINATE_SYSTEMS.md)

## Developer catalog validation

[DATA-01's offline tools](DATA_IMPORT_ARCHITECTURE.md) build catalog v1 from reviewed normalized input and verify the exact Swift-owned DDL, foreign keys and file and semantic digests. Catalog, user DB and source versions evolve independently. A trusted manifest digest and reviewed licensing are required before future activation. Failed validation preserves the previous catalog and user database. Catalog activation remains a separate product task.
