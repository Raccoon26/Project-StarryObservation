# Architecture
Status: native SwiftUI foundation adopted in DEV-00R. DEV-02R sets the iPhone app and its UI tests to the user-approved iOS 18.0 minimum. H00-11 tracks actual floor-runtime verification. Keep platform-neutral astronomy, data and image-processing interfaces and fixtures for future Android portability. Develop the native app independently of Flutter-App-Foundation and keep its Dart/Flutter code outside this project. The core remains offline and serverless. Prefer Apple frameworks and audited dependencies.

| Layer | Responsibilities | Candidate technology |
|---|---|---|
| App/UI | routes, state, accessibility, localization, design system | SwiftUI, system controls |
| Domain | catalog models, planning, observation, capture sessions, capabilities, entitlement policy | Swift value types, protocols, structured concurrency |
| Astronomy | time scales, frames, ephemeris, alt/az, rise/set, FOV | pinned Astronomy Engine C, portable Swift transforms and independent references |
| Sensor/AR | location, orientation, calibration, manual fallback, projection | CoreLocation, CoreMotion, AVFoundation |
| Catalog | Read-only versioned catalog, per-locale aliases, verified designations | System SQLite and portable B-tree indexes |
| Imaging | capabilities, capture, bounded pipeline, stacking, solver, editor | AVFoundation, Metal/Accelerate, ImageIO, AVAssetWriter, portable math |
| Storage | App-private files, records, recovery and storage budgets | Actor-owned SQLite and descriptor-based filesystem access |
| Commerce | purchase verification, ad eligibility, ad adapter | StoreKit 2, optional consent-compatible SDK |

## Data and concurrency
Catalog read-only versioned asset; user database migrations transactional, backup before destructive migration, rollback test. Stable IDs and localized tables separate; no duplicate scientific facts. Coordinate units/time scales documented at interface; UTC plus explicit zone/location; leap seconds/UT1 approximation limits documented; no timezone from longitude alone. Actor-owned session state, cancellation propagation, bounded queue, no unbounded task creation, no blocking UI; instrument memory/disk/thermal and frame latency. Only capture actor owns active session, lifecycle interrupts explicit. App routes own no camera hardware directly. Separate actual frame metadata and predicted sky models. Rendering never substitutes fictional sky into real AR feed.

Capture flow: capability discovery → explicit compatible configuration → preflight → acquire → calibrate/quality → register → accumulate tiles/precision → checkpoint → finalize → optional solve/edit/export → record. Each transition idempotent, fail-safe, testable. Use app-private unique session directory; transient scratch excluded from backups, protected checkpoint generations A/B with version/dimensions/config/accepted count/checksum and atomic manifest pointer; fsync/atomic replace as platform supports, verify before retiring previous; recover old valid on partial writes. Use free-space headroom accounting for checkpoint + output peak. On cancellation stop acquisition and drain/abort safely; do not delete recoverable work. No per-frame Photos writes; optional original retention explicitly budgeted. Record provenance, real output dimensions and errors. Default no separate duplicate library export; use chosen destination and reference where feasible. Backup archive path traversal, checksums, schema validation, staging and atomic restore; no implicit destructive overwrite.

DEV-04 implements the independent [catalog and user database](DATABASE_ARCHITECTURE.md), [migration policy](DATA_MIGRATION_POLICY.md) and [private file journal](FILE_STORAGE_ARCHITECTURE.md). It preserves the portable monochrome checkpoint encoding and records the session's actual output dimensions and observed generation. Store clients use explicit asynchronous opens. App preferences, routing and advertising remain outside storage ownership. The Debug fixture is isolated from user data.

## Boundaries and offline
Network adapter is optional, never dependency of astronomy/capture/catalog/planner/records. No network calls for core; ad/StoreKit/store updates and explicitly optional data downloads isolated. Ad policy evaluated before SDK access; protected route entry cancels/pauses requests where supported, no SDK that cannot honor constraint. No ad in night, offline or owner/unknown state. No tracking by default; no secrets, exact location/observing data not shared with SDK. Verified entitlement cached locally with integrity protections; no purchase server; reconcile signed StoreKit transactions when available. StoreKit state machine unknown/eligible/owned/pending/revoked; fail closed for ads while unresolved.

## Build and data boundaries
Proposed directories App/, Core/, Features/, Resources/, Tests/, scripts/, design/ and docs as needed; DEV-00 records actual decision. Reference images excluded from app targets. Data generation reproducible offline artifacts with license manifest and hashes; no runtime scraped assets. Pin dependencies, review redistribution, no paid API. Use small portable fixture tests on CI and macOS/iOS where available; never claim simulator validates hardware. No cloud cost or company resource. Android port later reuses schemas, catalog, computation and tests, not SwiftUI/StoreKit directly.

## DEV-00 implementation boundary

The checked-in `StarryObservation.xcodeproj` builds an iPhone-first SwiftUI shell. App and UI test deployment settings inherit iOS 18.0 from the project in Debug and Release. `Package.swift` exposes one local `StarryCore` target, organized by responsibility. It retains its independent iOS 16 and macOS 13 declarations because its platform-neutral interfaces have no new app-level API dependency. This declaration is separate from the app's supported OS and its validation. The app owns UIKit, SwiftUI, AVFoundation, StoreKit and PhotoKit integrations. Portable model, math and pipeline code use Swift values and Foundation where appropriate.

| Area | Location and dependency |
|---|---|
| App, DesignSystem | `App/StarryObservationApp.swift` supplies five native tabs, a Home settings entry and token-derived colors. Reusable tokens/components and state restoration are DEV-01/02. App → Core. |
| Localization | `App/Localization` loads installed tables once. StarryCore owns the locale registry, deterministic fallback, safe count messages, display formatting and stable alias interface. [DEV-03 localization architecture](LOCALIZATION_ARCHITECTURE.md) links catalog and scientific review work. |
| Astronomy | `Core/Astronomy` holds geometry independent of camera/sensors. DEV-05 implements an offline ephemeris, typed times and frames, and prepared stellar transforms. [Astronomy architecture](ASTRONOMY_ARCHITECTURE.md) |
| Catalog, Observation | DEV-04/08/12–14/34–36. SQLite schemas, stable IDs and local notifications remain independent of UI. Production catalog imports depend on DATA-01–08. |
| SkyMap, Sensors, AR | DEV-06/07/09–11. Shared math/sky domain inputs flow into a native renderer and replaceable device pose/preview adapter. AR does not mutate computed or observed evidence. |
| Camera, CaptureSession | `Core/Camera`, `Core/CaptureSession` hold camera-independent capability facts and duration semantics. `App/CameraProbe.swift` is a Debug-only serial AVFoundation diagnostic. DEV-15–20/25 owns device negotiation, session actor and runtime state machine. |
| ImageProcessing, PlateSolving | `Core/ImageProcessing` holds CPU oracle and bounded intake. Separate image feature and WCS results from catalog intersection. DEV-21–33 owns renderer, registration, algorithm validation and plate solving. |
| Storage, Recovery | `Core/Recovery` prototypes two checksummed generations with direct staging cleanup. DEV-04/23/24/35/36 owns private path/protection, budgets, scanning, quarantine and backup/migration. No app camera writes in DEV-00. |
| Monetization, Privacy | `Core/Monetization` defines entitlement and fail-closed banner policy; app privacy manifest declares app-local language preferences. DEV-39 owns adapters, SDK cancel/initialization lifecycle, signed entitlement reconciliation and data inventory. |
| Tests, Tools | `Tests/Core`, `Tests/UI`, `Tools/SyntheticStack`, `scripts`. No fixture or design PNG in app bundle. |

DEV-39 must model loaded content versus eligibility separately and represent any protected modal/activity in the route snapshot before meaningful SDK access. A route transition invalidates in-flight banner load generations and removes the sibling banner slot and dedicated spacing. Verify SDK networking behavior before adoption. Keeping the feature layer independent of purchasing preserves free feature parity. See DESIGN-06 Rev.1, MONETIZATION and the [privacy manifest reason list](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons).

Android reuse means algorithm specs/fixtures, camera-independent contracts and the versioned SQLite/checkpoint encodings. Reimplement platform adapters where needed and test parity. Shared Swift binaries, identical high-resolution camera behavior and cross-platform purchase ownership are unverified.

## DEV-01 presentation boundary

`App/DesignSystem` contains theme roles, scalable typography, shared controls and the docked layout. The generated Swift constants come from the approved design JSON. Home and settings use the same tokens and components, and the capture diagnostic entry point remains separate. The app's native navigation is a shell for DEV-02's independently managed navigation state. Core is unchanged. The banner container consumes its policy, a measured size and an explicitly matched active route. Only Debug fixtures instantiate the slot in DEV-01.

## DEV-02 navigation boundary

A Foundation-only route model and reducer in `Core/Navigation` own five independent paths, context IDs, presentation policy, safe exit acknowledgements and versioned checkpoint validation. `App/Navigation` handles the selected SwiftUI stack, route render lifecycle, viewport anchors and app-private persistence. Service lifecycle and protected real capture recovery remain with the owning features. See [navigation architecture](NAVIGATION_ARCHITECTURE.md) and [minimum-runtime evidence](DEV-02R_VERIFICATION.md#h00-11-runtime-verification).

DEV-06 adds quaternion-based [device orientation](SENSOR_ARCHITECTURE.md), foreground Core Motion and contextual Core Location. Astronomy and rendering remain separately scheduled. The Sky shell exposes localized manual fallback and an independent observer input while production rendering remains DEV-07.

## DEV-07 sky renderer

The protected Sky root consumes a portable projection and immutable context-scoped catalog snapshot. The app drives SwiftUI Canvas from independent ephemeris, sensor and frame preparation, and inputs use the existing design tokens and direction preferences. SQLite and user storage are unchanged. Production renders the existing ephemeris with a distinct unavailable catalog state. [Renderer](SKY_RENDERER_ARCHITECTURE.md) · [Dataset contract](DATA_INTEGRATION_CONTRACT.md)

## DEV-08 search and favorites

StarryCore separates query input, catalog identity, result ranking, page-scoped geometry and persisted favorites. The SwiftUI shell connects the protected search and result destinations to the same map engine and DEV-04 user database. The current production provider serves the ten live Solar System bodies. [Search design](SEARCH_ARCHITECTURE.md) · [Favorites design](FAVORITES_ARCHITECTURE.md)
