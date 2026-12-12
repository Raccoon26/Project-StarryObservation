# Development roadmap — 62 stages
6 DESIGN + 40 DEV (00–39) + 8 DATA + 5 QA + 3 RELEASE = 62. Documentation setup is a prerequisite, not counted. Sequential IDs are tracking units; DATA work can run before dependent DEV stages; no stage complete with unmet dependencies. Initial schedule estimates are not commitments. iOS first; Android future.

| Stage | Scope | Completion gate |
|---|---|---|
| DESIGN-01 | Style/home | References uploaded; implementation/visual QA pending |
| DESIGN-02 | Sky/search/guidance/encyclopedia/planner | References uploaded; implementation/visual QA pending |
| DESIGN-03 | Camera/preflight/long capture/processing | References uploaded; implementation/visual QA pending |
| DESIGN-04 | Settings/localization/accessibility | References uploaded; implementation/visual QA pending |
| DESIGN-05 | High-resolution references | References uploaded; implementation/visual QA pending |
| DESIGN-06 | Monetization/Rev.1 no overlap | References uploaded; implementation/visual QA pending |
| DEV-00 | Foundation and feasibility | Native shell, feasibility prototypes, available-device evidence, documented follow-on gates, local/CI regression and PR review (DEV-00R) |
| DEV-01 | Design tokens and native components | Token/UI comparison |
| DEV-02 | Navigation and state | Five tabs, safe restoration and H00-11 iOS 18.0 shell verification (DEV-02R) |
| DEV-03 | Localization infrastructure | Offline switch, RTL and fallback |
| DEV-04 | Local DB and files | Migration and private paths |
| DEV-05 | Astronomy computation | Independent ephemeris comparison |
| DEV-06 | Sensors and calibration | Calibration and manual fallback |
| DEV-07 | Sky renderer | Correct projection and filters |
| DEV-08 | Search and favorites | Alias/ID search and dedup |
| DEV-09 | Direction guidance | Accuracy and reached vs visible |
| DEV-10 | Time and location | Timezone/DST/manual location |
| DEV-11 | Live AR | Real feed, calculated overlay, denial fallback |
| DEV-12 | Recommendations / encyclopedia / equipment advice | Verified data and beginner/expert views |
| DEV-13 | Calendar / plans / local alerts | Offline plans/reminders |
| DEV-14 | Equipment FOV | FOV units and solar warning |
| DEV-15 | Camera capabilities | Actual per-device capability matrix |
| DEV-16 | Maximum native resolution / RAW | Selected/actual dimensions, no downsample |
| DEV-17 | Official silent capture | Official support only, explicit fallback |
| DEV-18 | Beginner / expert presets | Supported controls/presets |
| DEV-19 | Preflight / test / level | Measured vs unknown checks |
| DEV-20 | Unlimited capture lifecycle | Lifecycle/interruption safe stop |
| DEV-21 | Linear incremental accumulation | Precision and bounded queue |
| DEV-22 | Tiled processing | Tile parity and memory |
| DEV-23 | Bounded storage | Disk budget/no Photos intermediates |
| DEV-24 | Checkpoint recovery | A/B corruption recovery |
| DEV-25 | Pause / resume / extend / lock | Compatible continuation and lock |
| DEV-26 | Capture modes | Mode-specific real output |
| DEV-27 | Star alignment | Registration accuracy and rejection |
| DEV-28 | Noise / hot pixels / blur / distortion | Synthetic/real artifact tests |
| DEV-29 | Sky-ground separation | Mask/provenance and crop disclosure |
| DEV-30 | Offline plate solving | Known WCS, confidence, detected vs expected |
| DEV-31 | Meteor / time-lapse | Candidate labels and explicit budgets |
| DEV-32 | External import stacking | Originals untouched, cancel |
| DEV-33 | Nondestructive edit / export | Dimensions, provenance, format validation |
| DEV-34 | Records / statistics / learning | Actual records and export |
| DEV-35 | Storage / export management | Safe cleanup/protected work |
| DEV-36 | Backup / restore | Corrupt archive and rollback |
| DEV-37 | Red / glove / accessibility | Contrast/gloves/VoiceOver/red |
| DEV-38 | Performance and power | Measured resource/thermal profiles |
| DEV-39 | Ads / StoreKit / privacy / integration | All monetization and regression gates |
| DATA-01 | License/schema | Licensed source, schema/coverage checks, reproducible manifest and validation |
| DATA-02 | Stars | Licensed source, schema/coverage checks, reproducible manifest and validation |
| DATA-03 | Constellations/solar system | Licensed source, schema/coverage checks, reproducible manifest and validation |
| DATA-04 | Messier/NGC/IC | Licensed source, schema/coverage checks, reproducible manifest and validation |
| DATA-05 | Events/orbits | Licensed source, schema/coverage checks, reproducible manifest and validation |
| DATA-06 | Scientific descriptions/images/glossary | Licensed source, schema/coverage checks, reproducible manifest and validation |
| DATA-07 | Localization/aliases | Licensed source, schema/coverage checks, reproducible manifest and validation |
| DATA-08 | Solver index/final audit | Licensed source, schema/coverage checks, reproducible manifest and validation |
| QA-01 | Visual/accessibility | TEST_PLAN evidence and no unresolved release blockers in scope |
| QA-02 | Astronomy/offline | TEST_PLAN evidence and no unresolved release blockers in scope |
| QA-03 | Camera resolution/silence/quality | TEST_PLAN evidence and no unresolved release blockers in scope |
| QA-04 | Long capture/recovery | TEST_PLAN evidence and no unresolved release blockers in scope |
| QA-05 | Full audit/regression/commerce | TEST_PLAN evidence and no unresolved release blockers in scope |
| RELEASE-01 | TestFlight | RELEASE_CHECKLIST applicable gates; user approval before submission |
| RELEASE-02 | Listings/privacy/IAP/global availability | RELEASE_CHECKLIST applicable gates; user approval before submission |
| RELEASE-03 | Submit/release | RELEASE_CHECKLIST applicable gates; user approval before submission |

## Dependencies and execution
DATA-01 before imports, DATA-02/03 before production sky renderer, DATA-04/06/07 before full catalog/locale acceptance, DATA-05 before event predictions, DATA-08 before solver QA. DEV-15/16/17 real capability proof before marketing or long capture release. DEV-21/22/23/24 storage/precision/recovery before endurance QA. DEV-39 before QA-05. QA-01–05 before release; do not release unverified functionality. Every stage audit all previous requirements, regressions, docs, screenshots and GitHub workflow per AGENTS.
Stage sequencing can be adjusted for dependencies; record reason without dropping IDs. Future Apple Watch, Android, 50+ locales, institutional partnerships, citizen science outside initial scope unless user approves.

## DEV-00R hardware and release ownership

DEV-00R reconciles the DEV-00 gate under the existing foundation branch and PR. DEV-01 depends on passing this foundation gate and merging its PR. The [canonical evidence table](REQUIREMENTS_MATRIX.md#dev-00r-follow-on-gates) and [test procedures](TEST_PLAN.md#dev-00r-follow-on-test-procedures) apply at the following required stages:

- DEV-15/16 and QA-03 own **H00-01**. DEV-17 and QA-03 own **H00-02**. DEV-18/20 own **H00-03**.
- DEV-21 owns **H00-04**, DEV-22 **H00-05**, DEV-23 **H00-06**, DEV-24 **H00-07**, and DEV-20/24/25 **H00-08**.
- DEV-38 owns **H00-09**. QA-04 owns **H00-10**.
- DEV-02/15 and QA-05 own **H00-11**. DEV-02R verifies the shell on iOS 18.0, DEV-15 verifies camera capabilities on compatible physical hardware at the floor, and QA-05 verifies the integrated product and release configuration. DEV-01, QA-01 and RELEASE-01 own **H00-12**.

A gate owned by multiple stages needs evidence appropriate to each stage. The QA and release owners validate the integrated product and approval status. These assignments preserve the original 62 stages and final quality criteria.

## Data source gates

- DATA-01 remains partial while essential stellar and constellation rights or schema gates are open. DATA-02 may enter formally after licensed fixed-star inputs are evidenced and DATA-01 closes.
- DATA-03 owns lawful boundary artifacts, topology and revision plus Sun/Moon/planet validation. DATA-04 owns rights, completeness and audited identity for Messier/NGC/IC.
- DATA-05 owns per-product event and orbit rights, validity windows and stale behavior. DATA-06 owns scientific copy, credits and image rights. DATA-07 owns reviewed locale search aliases and reproducible Swift normalizations. DATA-08 owns solver input provenance, redistribution and quality.
- DEV-07 and QA-02 retain scientifically tested offline catalog dependencies. QA-05 and RELEASE-02/03 verify exact licensed assets, App Store delivery conditions and the distributable manifest. [Data gates](REQUIREMENTS_MATRIX.md#data-01-traceability)
