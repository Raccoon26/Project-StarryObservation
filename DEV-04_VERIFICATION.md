# DEV-04 local storage verification

Base `09b1ba21a3e9b0bb2646cfb469a1a93ba3a9fab6`. Work branch `dev/dev-04-local-storage`. Build and benchmark logs stay under `/tmp/starry-dev04`. [PR #5](https://github.com/Raccoon26/Project-StarryObservation/pull/5)

## Architecture and coverage

DEV-04 adds two independent SQLite families, typed APIs and a private filesystem journal. The catalog has normalized object identities, distinct moving-model and fixed astrometry data, sources, provenance and localized reviewed copy. User records, recovery metadata and file accounting survive independent catalog replacement. The app still targets iOS 18.0 and keeps the existing five selectable languages and 33 candidates. The standalone Core still targets iOS 16 and macOS 13.

The defensive regression suite covers bound Unicode values including embedded NUL, foreign keys, rollback, concurrent writes, lock contention, running-query cancellation, future/foreign/corrupt database protection, verified migration snapshots, stage/publish/delete fault recovery, traversal and link validation, unknown and recoverable files, budgets, actual SQLite feature probes and the existing v1 A/B checkpoint regression. The subprocess interruption check verified SQLite hot-journal rollback after an abrupt exit. The same interruption check and all 22 new Swift storage tests passed with network access denied by the macOS process sandbox. An initial macOS failure was reproduced as SQLite NOFOLLOW rejecting the OS-managed `/var` alias. The fixed connection resolves the parent and retains NOFOLLOW for the final DB path. File publication applies the eventual backup policy before recording commit, and referential checks run before cache deletion.

The initial simulator smoke put valid DB data, exact payload bytes and expected recovery backup attributes on disk, but failed the physically assigned data-protection attribute assertion. The Debug proof now asserts the protection class on an iPhone and keeps identical SQLite, file, relaunch and backup-eligibility checks on the simulator. This changes the test's platform boundary. The iOS storage implementation continues to set the same class on both. [Apple device data protection](https://developer.apple.com/documentation/uikit/encrypting-your-app-s-files)

## Synthetic storage performance

Mac Apple M1, macOS 27.0, Python 3.9.6 linked to system SQLite 3.54.0. Each standalone run creates a temporary fixture from the canonical SQL and reports seven hundred queries per family, with warm operating-system caches after data generation. The measured RSS is the whole Python fixture-generation and query process. Times include host contention. These numbers characterize local SQLite and are not real iPhone or full app timings. All records and aliases are synthetic. No benchmark database or private file ships.

| Scenario | Stars + deep sky | Locales | Aliases | Text records | DB bytes | Indexes + alias B-tree bytes | Peak process RSS bytes |
|---|---:|---:|---:|---:|---:|---:|---:|
| Small | 120 + 13 | 33 | 165 | 42 | 208,896 | 94,208 | 13,041,664 |
| Sparse 33 | 120,000 + 13,000 | 33 | 140,934 | 330 | 76,476,416 | 44,154,880 | 74,072,064 |
| Dense 50 | 120,000 + 13,000 | 50 | 655,222 | 700 | 118,075,392 | 85,540,864 | 74,088,448 |

The sparse run covers every object in a base locale and selected objects in additional locales. The dense stress run supplies all 13,000 deep-sky aliases in each of 50 locales and samples stars and long descriptions, avoiding an unsupported assumption of complete multilingual text for every object. Measurements include the source tables, ID claims and resolutions.

| Operation | Small | Sparse 33 | Dense 50 |
|---|---:|---:|---:|
| First read-only connect (ms) | 1.611 | 8.646 | 2.434 |
| Stable ID P50 / P95 (ms) | 0.0343 / 2.0325 | 0.0638 / 0.7841 | 0.0876 / 1.0350 |
| Designation P50 / P95 (ms) | 0.0299 / 1.7068 | 0.3951 / 2.2186 | 0.5078 / 3.1642 |
| Kind page P50 / P95 (ms) | 0.2666 / 10.2118 | 0.2962 / 2.7620 | 0.4025 / 2.2583 |
| Coordinate page P50 / P95 (ms) | 0.1448 / 5.7080 | 1.2498 / 11.8806 | 2.4016 / 9.4354 |
| Magnitude page P50 / P95 (ms) | 0.1776 / 8.2811 | 0.5859 / 5.9264 | 1.0454 / 4.9393 |
| Alias prefix P50 / P95 (ms) | 0.1207 / 6.1900 | 0.2656 / 1.4918 | 0.1584 / 1.6380 |
| Physical / localized bulk transactions (ms) | 224 / 154 | 66,498 / 15,350 | 17,757 / 88,576 |
| 10,000-record migration snapshot / v1→v3 transaction (ms) | 44.817 / 40.211 | 2.249 / 7.194 | 11.405 / 14.115 |

`EXPLAIN QUERY PLAN` used primary or named B-tree indexes for stable ID, designation, classification, RA, magnitude and alias prefix. The coordinate index is ordered by RA and stable ID to match pagination and avoid an intermediate sort. DEV-38 should measure coordinate selectivity, alias index growth, cache behavior, long-run and cold-start latency and memory on target hardware using DATA outputs. The dense alias B-tree is the main size growth in this benchmark.

## Regression and runtime

- macOS passed 38 inherited XCTest cases and 22 new Swift Testing cases. Ubuntu 24.04 GitHub Actions independently passed the same 60 tests. The native SQLite probes reported SQLite 3.54.0 on macOS and 3.45.1 on Ubuntu, with FTS5 available in both. Portable B-tree queries were used throughout. [Linux job](https://github.com/Raccoon26/Project-StarryObservation/actions/runs/48551900951/job/149170831294)
- The unsigned Release built with Xcode 27.2 (27B52) and Swift 6.4.2. Info.plist and Mach-O both reported min OS 18.0. The build passed the disk-space privacy reason and original private-file reasons, design PNG/token/manifest and all twelve H00 references, translation parity and seven audit error cases, Debug storage fixture exclusion and no test databases or checkpoints.
- iPhone 17e on iOS 27.2 (24B8117) passed the 18 inherited navigation, appearance, localization, Camera Probe fallback and monetization cases on the first attempt. The separately identified Debug storage check initially failed on the platform-specific attribute. After correcting the assertion, the full final local iPhone 17e run passed 19/19 with zero failures, skips or runtime warnings. iPhone SE (3rd generation) on iOS 27.2 passed the compact banner/tip and RTL Night Red replays, and passed the corrected storage seed and relaunch check with SQLite 3.54.0 and FTS5. The screenshot review confirmed space between the last tip, banner and the tab bar, and the existing mirrored Night Red layout. The images and compact XCTest results are local under `/tmp/starry-dev04/compact`; the current full suite result is `/tmp/starry-dev04/latest/final.xcresult`.
- The exact-floor verification ran on standard GitHub `macos-15` ARM, macOS 15.8.3 and Xcode 26.3. It requested Apple's iOS 18.0 runtime with `xcodebuild -downloadPlatform iOS -buildVersion 18.0`, verified build `22A3351`, created and booted an iPhone 16, then ran the Release and complete UI suite with `STARRY_IOS_RUNTIME_VERSION=18.0`. The first final-source attempt installed that build successfully and exposed an Xcode 26.3 Swift generic return-type inference error in the catalog designation decoder. The closure now specifies its enum result explicitly. A second attempt exposed an older actor-isolation diagnostic in recursive storage accounting. The anchored directory has immutable state and now uses checked Sendable conformance, and the counting helper is static. With both compiler fixes, Xcode 26.3 completed Debug and unsigned Release. The exact iOS 18.0 iPhone 16 suite passed 19/19 without failures or skips, including both seed and relaunch. SQLite 3.43.2 reported FTS5 available. The test used commit `ee5206bf88130774431bbbb50a450739fb301230`, with the same app, Core, schemas, tests and verification script as the final PR. The temporary download workflow was removed after this run. No runtime image, cache or screenshots were uploaded. Earlier DEV-02R/03 results remain separate. [Apple runtime instructions](https://developer.apple.com/documentation/xcode/downloading-and-installing-additional-xcode-components) · [Compiler attempt 1](https://github.com/Raccoon26/Project-StarryObservation/actions/runs/48551889732) · [Compiler attempt 2](https://github.com/Raccoon26/Project-StarryObservation/actions/runs/48555857573) · [Exact DEV-04 pass](https://github.com/Raccoon26/Project-StarryObservation/actions/runs/48558997737/job/149195873219)

### Physical iPhone
 The iPhone 13 Pro Max on iOS 27.3 ran the signed Debug fixture using the existing development identity and provisioning profile. Both seed and fresh-process read passed. These runs checked schema v3, exact synthetic observation and payload readback, full DB integrity, checksum, the recovery directory's backup exclusion and file protection, and inclusion of the published preserved file in backup eligibility. SQLite 3.54.0 reported FTS5 available. The read phase removed its isolated fixture only. No personal data, Photos access, storage filling or camera capture formed part of this experiment. The device lock and production capture behaviors retain their assigned tests.

## Release and requirements disposition

DEV-04 acceptance uses the current Foundation Linux and macOS checks and the verified merge of PR #5. Repeated `xcode-27` and `macos-26` jobs were cancelled during runner allocation. The Foundation macOS job uses the standard ARM `macos-15` image that successfully ran the exact-floor job. Its preinstalled Xcode 26.3 and iOS 26.2 simulator run the same Swift, unsigned Release and full UI checks. The iOS 27.2 latest-runtime evidence is the verified local iPhone 17e run and the minimum-runtime evidence is the successful exact ARM job above. No new runtime download is needed for Foundation. [Standard runner image](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-arm64-Readme.md) [Final PR checks](https://github.com/Raccoon26/Project-StarryObservation/pull/5/checks)

All eleven product requirement groups, 62 roadmap stages and H00-01–12 retain their conditions. Follow-up ownership includes DEV-05 for the astronomy engine, DEV-08/DATA-07 for search, DATA-01–08 for production sources and catalogs, DEV-21/22 for RGB/GPU, DEV-23/24/25 and QA-04 for real low-space/capture recovery and interruptions, DEV-35/36 for storage and backup UI, DEV-38 for physical performance, and DEV-15/QA-05 for remaining H00-11 device and integrated release proof.
