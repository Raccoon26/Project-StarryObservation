# DEV-08 verification

Baseline `212066f9b8df5e6de5257ac7b5cf4437c142370e`. Work branch `dev/dev-08-search-favorites`. Overall product integration remains **PARTIAL** while reviewed operating catalogs, crosswalks and localized aliases are pending. The separate software acceptance follows S08-01 and the branch checks. The DATA-01 source audit remains in [Draft PR #8](https://github.com/Raccoon26/Project-StarryObservation/pull/8).

| Area | Evidence |
|---|---|
| Solar System | Ten real engine-driven bodies. All five installed languages share stable Solar System IDs. Simplified and Traditional Chinese spellings are searchable independently. Display-language changes preserve the result ID. |
| Catalog | Review-aware exact ID, aliases, deterministic rank, keyset paging, stale-cursor rejection, explicit ambiguity and absence. Tested with synthetic SQLite data. Verified production catalog required for real crosswalks and catalog counts. |
| Favorites | Atomic toggle, pending UI, committed-state readback, restoration after restart and locale change. v3 observations and unresolved favorites survive. Synthetic lock, rollback and cancellation tests preserve the inherited DEV-04 storage coverage. |
| Sky | Focused renderer uses the same observer, time and geometric calculations. The UI distinguishes missing observer and catalog. Sun warning, protected routes, no automatic permissions or camera actuation. Model and callback data do not establish field performance. |
| UI | Screenshots show standard Search, focused Saturn with fixed preview observer/time, Korean favorites after restart, Night Red RTL with maximum text, solar warning and Power Saving. Uses existing controls and tokens with no mock or unlicensed photos. The simulator RTL toggle is a layout fixture. Native IME editing is preserved by leaving entry text unchanged. Language-specific IME/VoiceOver use on device stays with QA-01/05. |
| Data and privacy | No production dataset, real user DB or benchmark artifacts in the change. No remote lookup or query logging. The Release guard excludes the new test arguments and isolated fixture path. |

Reproduce Foundation with `sh scripts/check-foundation.sh`. Latest and exact-floor UI and Release use `sh scripts/check-ios.sh`. The hosted floor checks ARM iOS **18.0 (22A3351)** specifically and then executes the full inherited and new UI suite. Review the branch's [exact-floor workflow](https://github.com/Raccoon26/Project-StarryObservation/actions/workflows/dev08-floor.yml) and [Foundation workflow](https://github.com/Raccoon26/Project-StarryObservation/actions/workflows/foundation.yml). iOS simulator SQLite capability is also emitted by the existing isolated DEV-04 storage test. No physical iPhone discovery, signing or performance test took place. [Search measurements](SEARCH_BENCHMARK.md)

## Local verification

Apple Silicon macOS 27.0 with Xcode 27.2. Foundation passed 104 Swift cases (38 XCTest and 66 Swift Testing), seven localization audit cases, design PNG/tokens, twelve H00 gate references, SQLite interruption recovery, and the pinned Astronomy Engine notice/reference checks. Seven search/storage tests also passed in a process sandbox with all networking denied. The unsigned app declares iOS 18.0 in Info.plist and Mach-O, with five locales and no external catalog or fixtures. Three focused iPhone 17e UI cases passed on iOS 27.2. The compact iPhone SE at RTL, maximum text and glove sizing exposed a test-order issue. A lazy result row only enters the accessibility hierarchy after scrolling, so the scenario now scrolls before checking the same result, tap target and solar warning.

## Requirements audit

| ID | DEV-08 coverage and inherited verification |
|---|---|
| R01 | Native SwiftUI, five independent tabs, search state and edit protections. Design/RTL/size and feature-region checks retained. |
| R02 | Search-to-map, verified geometric context, manual-location fallback and Sun caution. S06-01 and S07-01–03 remain assigned. DEV-09 direction remains pending. |
| R03 | Stable IDs, scientific provenance, ranked and ambiguous results. Licensed sources, production completeness and crosswalk QA remain S08-02. |
| R04 | User SQLite v3 and protected files preserved. Favorites persist and retain missing references. Existing observations and checkpoint tests run. |
| R05 | No new camera access. Existing camera tests and real mode/output/audio obligations retained. |
| R06 | No capture lifecycle or duration policy changes. Long-session and recovery follow-ups retained. |
| R07 | No stack, RAW or storage fidelity changes. Existing synthetic processing and checkpoint gates remain. |
| R08 | No plate-solving index or source adoption. Licensing and accuracy gates remain with DATA-08 and the solver stages. |
| R09 | 33 candidate and five installed locales. Localization audit passes for app UI, while scientific and language review stay assigned. |
| R10 | Protected search, favorites, object and safety views. The three eligible roots and fail-closed rule are retained. No paid gates or SDK integration introduced. |
| R11 | Release target remains iOS 18.0. MIT license/pin and retention checks run. Actual catalogs and hardware results remain gated. |

The 62-stage roadmap, H00-01–12, S06-01 and S07-01–03 remain tracked. The follow-up stage boundaries stay intact. [Requirements](REQUIREMENTS_MATRIX.md#dev-08-search-traceability)
