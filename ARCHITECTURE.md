# Architecture
Status: proposed baseline; DEV-00 validates OS minimum, Xcode/Swift versions, device capabilities, dependencies and target compatibility before freezing. No backend. SwiftUI iOS shell; portable pure algorithms with stable interfaces. Prefer native frameworks and small audited dependencies; do not lock third-party SDK until license/privacy/platform checks.

| Layer | Responsibilities | Candidate technology |
|---|---|---|
| App/UI | routes, state, accessibility, localization, design system | SwiftUI, system controls |
| Domain | catalog models, planning, observation, capture sessions, capabilities, entitlement policy | Swift value types, protocols, structured concurrency |
| Astronomy | time scales, frames, ephemeris, alt/az, rise/set, FOV | audited Astronomy Engine C or equivalent; reference comparison |
| Sensor/AR | location, orientation, calibration, manual fallback, projection | CoreLocation, CoreMotion, AVFoundation |
| Catalog | readonly versioned catalog, alias index, user data separate | SQLite with indexed query/FTS where supported |
| Imaging | capabilities, capture, bounded pipeline, stacking, solver, editor | AVFoundation, Metal/Accelerate, ImageIO, AVAssetWriter, portable math |
| Storage | private workspace, checkpoints, records, export/backup | FileManager, SQLite, Photos/PhotoKit, system picker |
| Commerce | purchase verification, ad eligibility, ad adapter | StoreKit 2, optional consent-compatible SDK |

## Data and concurrency
Catalog read-only versioned asset; user database migrations transactional, backup before destructive migration, rollback test. Stable IDs and localized tables separate; no duplicate scientific facts. Coordinate units/time scales documented at interface; UTC plus explicit zone/location; leap seconds/UT1 approximation limits documented; no timezone from longitude alone. Actor-owned session state, cancellation propagation, bounded queue, no unbounded task creation, no blocking UI; instrument memory/disk/thermal and frame latency. Only capture actor owns active session, lifecycle interrupts explicit. App routes own no camera hardware directly. Separate actual frame metadata and predicted sky models. Rendering never substitutes fictional sky into real AR feed.

Capture flow: capability discovery → explicit compatible configuration → preflight → acquire → calibrate/quality → register → accumulate tiles/precision → checkpoint → finalize → optional solve/edit/export → record. Each transition idempotent, fail-safe, testable. Use app-private unique session directory; transient scratch excluded from backups, protected checkpoint generations A/B with version/dimensions/config/accepted count/checksum and atomic manifest pointer; fsync/atomic replace as platform supports, verify before retiring previous; recover old valid on partial writes. Use free-space headroom accounting for checkpoint + output peak. On cancellation stop acquisition and drain/abort safely; do not delete recoverable work. No per-frame Photos writes; optional original retention explicitly budgeted. Record provenance, real output dimensions and errors. Default no separate duplicate library export; use chosen destination and reference where feasible. Backup archive path traversal, checksums, schema validation, staging and atomic restore; no implicit destructive overwrite.

## Boundaries and offline
Network adapter is optional, never dependency of astronomy/capture/catalog/planner/records. No network calls for core; ad/StoreKit/store updates and explicitly optional data downloads isolated. Ad policy evaluated before SDK access; protected route entry cancels/pauses requests where supported, no SDK that cannot honor constraint. No ad in night, offline or owner/unknown state. No tracking by default; no secrets, exact location/observing data not shared with SDK. Verified entitlement cached locally with integrity protections; no purchase server; reconcile signed StoreKit transactions when available. StoreKit state machine unknown/eligible/owned/pending/revoked; fail closed for ads while unresolved.

## Build and data boundaries
Proposed directories App/, Core/, Features/, Resources/, Tests/, scripts/, design/ and docs as needed; DEV-00 records actual decision. Reference images excluded from app targets. Data generation reproducible offline artifacts with license manifest and hashes; no runtime scraped assets. Pin dependencies, review redistribution, no paid API. Use small portable fixture tests on CI and macOS/iOS where available; never claim simulator validates hardware. No cloud cost or company resource. Android port later reuses schemas, catalog, computation and tests, not SwiftUI/StoreKit directly.
