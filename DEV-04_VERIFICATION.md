# DEV-04 local storage verification

Base `09b1ba21a3e9b0bb2646cfb469a1a93ba3a9fab6`. Work branch `dev/dev-04-local-storage`. Build and benchmark logs stay under `/tmp/starry-dev04`. [PR #5](https://github.com/Raccoon26/Project-StarryObservation/pull/5)

## Architecture and coverage

DEV-04 adds two independent SQLite families, typed APIs and a private filesystem journal. The catalog has normalized object identities, distinct moving-model and fixed astrometry data, sources, provenance and localized reviewed copy. User records, recovery metadata and file accounting survive independent catalog replacement. The app still targets iOS 18.0 and keeps the existing five selectable languages and 33 candidates. The standalone Core still targets iOS 16 and macOS 13.

The defensive regression suite covers bound Unicode values including embedded NUL, foreign keys, rollback, concurrent writes, lock contention, running-query cancellation, future/foreign/corrupt database protection, verified migration snapshots, stage/publish/delete fault recovery, traversal and link validation, unknown and recoverable files, budgets, actual SQLite feature probes and the existing v1 A/B checkpoint regression. The subprocess interruption check verified SQLite hot-journal rollback after an abrupt exit. The same interruption check also passed with network access denied by the macOS process sandbox. An initial macOS failure was reproduced as SQLite NOFOLLOW rejecting the OS-managed `/var` alias. The fixed connection resolves the parent and retains NOFOLLOW for the final DB path. File publication applies the eventual backup policy before recording commit, and referential checks run before cache deletion.

## Synthetic storage performance

Mac Apple M1, macOS 27.0, Python 3.9.6 linked to system SQLite 3.54.0. Each standalone run creates a temporary fixture from the canonical SQL and reports seven hundred queries per family, with warm operating-system caches after data generation. The measured RSS is the whole Python fixture-generation and query process. Times include host contention. These numbers characterize local SQLite and are not real iPhone or full app timings. All records and aliases are synthetic. No benchmark database or private file ships.

| Scenario | Stars + deep sky | Locales | Aliases | Text records | DB bytes | Indexes + alias B-tree bytes | Peak process RSS bytes |
|---|---:|---:|---:|---:|---:|---:|---:|
| Small | 120 + 13 | 33 | 165 | 42 | 208,896 | 94,208 | 15,319,040 |
| Sparse 33 | 120,000 + 13,000 | 33 | 140,934 | 330 | 76,476,416 | 44,154,880 | 73,924,608 |
| Dense 50 | 120,000 + 13,000 | 50 | 655,222 | 700 | 118,075,392 | 85,540,864 | 74,072,064 |

The sparse run covers every object in a base locale and selected objects in additional locales. The dense stress run supplies all 13,000 deep-sky aliases in each of 50 locales and samples stars and long descriptions, avoiding an unsupported assumption of complete multilingual text for every object. Measurements include the source tables, ID claims and resolutions.

| Operation | Small | Sparse 33 | Dense 50 |
|---|---:|---:|---:|
| First read-only connect (ms) | 0.230 | 4.437 | 3.049 |
| Stable ID P50 / P95 (ms) | 0.0183 / 0.6926 | 0.0790 / 1.3166 | 0.0324 / 0.1694 |
| Designation P50 / P95 (ms) | 0.0170 / 0.4524 | 0.5381 / 4.0683 | 0.0371 / 0.2043 |
| Kind page P50 / P95 (ms) | 0.1848 / 2.0705 | 0.4084 / 3.1831 | 0.1529 / 0.5281 |
| Coordinate page P50 / P95 (ms) | 0.0732 / 1.6226 | 2.1881 / 20.0903 | 0.6392 / 1.8548 |
| Magnitude page P50 / P95 (ms) | 0.1084 / 2.1972 | 0.8598 / 6.7930 | 0.2941 / 1.1003 |
| Alias prefix P50 / P95 (ms) | 0.0676 / 1.7613 | 0.2520 / 2.2494 | 0.0563 / 0.2753 |
| Physical / localized bulk transactions (ms) | 26 / 11 | 26,078 / 13,941 | 19,256 / 18,506 |
| 10,000-record migration snapshot / v1→v3 transaction (ms) | 50.696 / 20.488 | 3.570 / 12.831 | 1.551 / 6.523 |

`EXPLAIN QUERY PLAN` used primary or named B-tree indexes for stable ID, designation, classification, RA, magnitude and alias prefix. The coordinate index is ordered by RA and stable ID to match pagination and avoid an intermediate sort. DEV-38 should measure coordinate selectivity, alias index growth, cache behavior, long-run and cold-start latency and memory on target hardware using DATA outputs. The dense alias B-tree is the main size growth in this benchmark.

## Runtime and GitHub disposition

The current macOS toolchain is Xcode 27.2 (27B52) and Swift 6.4.2. DEV-04 uses a new exact-floor runtime execution on the standard ARM runner. The historical DEV-02R and DEV-03 runs remain separate. The physical smoke uses only app-private synthetic data and the existing identity and provisioning profile. Current-head simulator, physical and GitHub results are tracked here when verified.

All eleven product requirement groups, 62 roadmap stages and H00-01–12 retain their conditions. Follow-up ownership includes DEV-05 for the astronomy engine, DEV-08/DATA-07 for search, DATA-01–08 for production sources and catalogs, DEV-21/22 for RGB/GPU, DEV-23/24/25 and QA-04 for real low-space/capture recovery and interruptions, DEV-35/36 for storage and backup UI, DEV-38 for physical performance, and DEV-15/QA-05 for remaining H00-11 device and integrated release proof.
