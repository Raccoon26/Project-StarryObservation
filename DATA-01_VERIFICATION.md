# DATA-01 verification

**PARTIAL**. The data audit and developer tooling are available for review. Commercial grants for the required stellar fields and the production rights and topology contract for the 88 constellations are open. DATA-02 formal entry depends on closing DATA-01. [Source audit](DATA_SOURCE_AUDIT.md) · [Release gates](REQUIREMENTS_MATRIX.md#data-01-traceability)

## Baseline and evidence

The working branch is `data/data-01-source-audit`, based on the verified DEV-06 merge `2c53096548fe8404cf1ee85b8a9e9e82a6337b5d`. Evidence was collected on Apple Silicon macOS 27.0 with Xcode 27.2 and Swift 6.4.2. The [aggregate receipt](data/DATA-01_INVENTORY.json) contains exact raw sizes, SHA-256, scope, row counts and engineering diagnostics. No operational database or original source datasets are kept in the repository.

| Test or observation | Evidence |
|---|---|
| Registry | 30 source scopes. 21 review pending, five reference only, four blocked and zero approved for production. |
| Selected raw catalogs | HYG 4.4 gzip verified against the exact upstream Git LFS pointer. Exact OpenNGC v20260501 main and addendum verified against pinned release files. A separate official addendum HTTPS re-fetch reproduced its receipt. The offline audit reproduced all selected raw counts and diagnostics. |
| Boundary candidates | Official IAU list shows 88 designations and 89 TXT links. Four archived IAU TXT samples returned HTTP 502. CDS VI/49 B1875, J2000 and adjacency files and VI/42 Roman membership were downloaded via the CDS mirror. Hashes, numeric bounds and label counts are in the receipt. Rights and topology remain open. |
| Offline tooling | 16 synthetic tests with network denied by the macOS sandbox. Malformed source, digest, Unicode, RA, epoch, provenance, ambiguity, approval, reproducibility, read-only SQLite and corrupted output cases. Acquisition failures use mock network responses. |
| User data | The synthetic test leaves an existing user v3 database byte-for-byte identical and rejects reuse of an output path. The importer accesses only a separate developer output directory. Swift production user files and schemas are unchanged. |
| Platform regression | Local Foundation passed 38 XCTest and 52 Swift Testing cases, seven localization audit cases, the design and tokens audit, 12 hardware/release gate references, Astronomy Engine pin and MIT notice, and the synthetic storage interruption/stack checks. |
| Unsigned Release | Passed with iOS 18.0 in Info.plist and Mach-O. No catalog DB, checkpoints, reference design PNGs or Debug fixtures in the bundle. Five installed locales and the Astronomy Engine notice passed the bundle audit. |
| UI and hosted checks | Foundation retains its entire 22-case UI suite and both Linux and macOS jobs. Candidate run results are recorded on the DATA-01 pull request. |

Reproduction commands and source-workspace rules live in [DATA_IMPORT_ARCHITECTURE.md](DATA_IMPORT_ARCHITECTURE.md). The older exact iOS 18.0 evidence belongs to DEV-06. DATA-01 changes developer tooling, CI invocation and documentation. App sources, startup and data-loading paths, project build settings and existing tests are unchanged, so a separate exact iOS 18.0 run is outside this candidate's regression coverage. No physical iPhone check was performed. [DEV-06 evidence](DEV-06_VERIFICATION.md)

## Requirements review

| ID | DATA-01 audit and remaining acceptance |
|---|---|
| R01 | Navigation, assets and native design preserved. Existing UI and design regression retained. |
| R02 | Offline calculation and direction math preserved. Future renderer requires a licensed, topology-verified catalog. S06-01 remains pending in DEV-09 and QA-02. |
| R03 | Measured raw capacity, exact citations, field permissions and stable object IDs entered. Actual DATA-02–08 imports, counts and publication reviews remain open. |
| R04 | User schema v3 unchanged. Synthetic regression verifies independent catalog publication leaves the user SQLite bytes intact. |
| R05 | No camera changes. Native format, real output and audio acceptance remain with the current owners. |
| R06 | No session duration or lifecycle changes. Actual long-capture and recovery tests retain their gates. |
| R07 | Stack and checkpoint regression retained. No production RGB, tiling, Photos or storage behavior change. |
| R08 | Solver licenses and exact index input lineage remain DATA-08 gates. Existing science tests retained. |
| R09 | Same 33 candidate locales and five installed locales. Translation, scientific audit, credits and alias normalization remain assigned. |
| R10 | Monetization and privacy unchanged. Candidate data rights assessed for the existing ad-supported app. |
| R11 | Reviewed release policy requires source grants, manifest integrity, tested store delivery conditions and all platform QA. Existing CI and release criteria retained. |

All 62 roadmap rows, H00-01–12 and S06-01 remain tracked. DATA-02–08, DEV-07, integrated catalog validation and final release acceptance retain their assigned scope. [Roadmap](DEVELOPMENT_ROADMAP.md) · [Traceability](REQUIREMENTS_MATRIX.md)
