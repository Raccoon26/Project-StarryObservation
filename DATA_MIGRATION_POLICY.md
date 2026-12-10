# Data migration and failure recovery

The catalog and user DB have different application IDs and schema versions. The catalog advances through a verified replacement release. It never runs migrations on the bundled artifact. User DB upgrades apply every intervening, immutable SQL migration in one IMMEDIATE transaction with foreign keys enabled and FULL synchronous rollback-journal commits. Verify schema identity before a write. Future-version or foreign databases remain intact. First install creates the private database without replacing an existing filesystem entry.

## Existing user databases

1. Lock the app-owned database and validate the existing version. Run `quick_check(1)` and `foreign_key_check` before migrating. An ordinary open of the current version avoids the large integrity scan.
2. Create a private sibling snapshot through SQLite's Online Backup API. Verify its identity and version, `integrity_check(1)` and `foreign_key_check`. Publish the verified backup and sync its directory before starting migration. Keep one verified backup per source schema version. A retry can atomically replace a previously validated backup with a fresh snapshot while the live source is verified and exclusively owned. Interrupted staging cannot replace the verified backup.
3. Apply the missing version scripts and verify `quick_check(1)` and foreign keys before commit. Error, full disk, cancellation and abrupt termination leave the previous committed user schema recoverable. SQLite rolls back with the database's own journal. No initializer deletes or rebuilds a corrupt live store.
4. Report a typed unavailable, read-only, low-space, corrupt, recovery-needed or unsupported-version state. Close the connection and preserve the live DB, journal and verified backups. Operational recovery decisions remain explicit.

## Restore principles and verification

For a diagnosed failure, stop writes and preserve the original DB plus its sidecars. Verify a candidate backup in a separate read-only staging location and compare identity, schema, integrity and essential records before migration. Obtain user approval for any replacement. A future restore must retain the original as a rollback generation, coordinate both DB and referenced files, and verify reopen before retiring anything. DEV-36 owns the user-facing, versioned, previewable archive and restore workflow. The DEV-04 snapshot is a schema-migration safeguard inside the app sandbox.

Test existing v1 and v2, v1→v3, a cancelled upgrade, injected disk-full failure, an abruptly exited SQLite writer with a hot journal, future schema, unrelated DB, corrupted bytes and reopening the original. The dedicated interruption test does not run abnormal workloads against a user's device. [Test plan](TEST_PLAN.md) · [Stage evidence](DEV-04_VERIFICATION.md)
