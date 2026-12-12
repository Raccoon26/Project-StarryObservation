# Requirements traceability
Baseline; all implementation evidence pending. R IDs map to PROJECT_SPEC sections; granular requirements within each section must be expanded into test IDs by responsible stage. Never consider a group passed just because one check passed.

| ID | Requirement group | Stages | Required evidence | Status |
|---|---|---|---|---|
| R01 | Design/navigation/accessibility | DEV-01/02/37, QA-01 | five tabs, screenshots, hit targets, no raster UI | PENDING |
| R02 | Offline sky/sensor/AR/search | DEV-04/05–11, DATA-02/03/05, QA-02 | airplane mode, reference ephemeris, real AR, manual fallback | PENDING |
| R03 | Catalog/education/equipment | DEV-04/12/14, DATA-01–07, QA-02 | licensed actual counts, aliases, sources, FOV, solar safety | PENDING |
| R04 | Plans/records/backup | DEV-04/13/34/35/36, QA-05 | local alerts, archive validation, records and rollback | PENDING |
| R05 | Native camera/silent/preflight | DEV-15–19, QA-03 | real native dimensions, supported modes, no OS bypass | PENDING |
| R06 | Unlimited/foreground/lifecycle | DEV-04/20/24/25/38, QA-04 | no arbitrary cap, safe stop and recovery, actual device | PENDING |
| R07 | Bounded precision/storage/export | DEV-04/21–24/32/33/35, QA-03/04 | bounded scratch, no Photos intermediates, atomic checkpoints, true dimensions | PENDING |
| R08 | Modes/processing/solver | DEV-26–33, DATA-08, QA-03/04 | real/synthetic tests, provenance, distinguish expected/detected | PENDING |
| R09 | 33+ locales/accessible/red | DEV-03/37, DATA-06/07, QA-01/05 | verified language coverage, offline/RTL/accessibility | PENDING |
| R10 | Free/banner/¥500/restore/privacy | DEV-39, QA-05, RELEASE-02 | no overlap, no ads in protected routes/owned/unknown, verified IAP | PENDING |
| R11 | Global distribution/quality/CI | DEV-00/38/39, QA-01–05, RELEASE-01–03 | licenses, real-device evidence, privacy, signed archive, PR gates | PENDING |

Every stage append individual acceptance IDs, source requirement, test/fixture/command, result, commit and blocker; cross-check all earlier requests and design notes, including Rev.1. Document contradictions, omitted features and decisions. No requirement may be silently deferred; user approval for scope changes.

## DEV-00 audit

All R01–R11 were checked against PROJECT_SPEC, DEV-00, the roadmap, data, localization, monetization and release guides, design tokens/spec and the DESIGN-01–06 inventory. The baseline table tracks release-level acceptance. The stage-level evidence below records feasibility evidence and outstanding product work. DEV-00R keeps R01–R11 and their product acceptance criteria in force.

| Acceptance ID | Source and requirement | Stage evidence and result | Next verification |
|---|---|---|---|
| F00-01 | R01 / DESIGN-01–06 / DEV-00 §§2–3. Native Japanese five-tab shell, manifest, icon and editable layout. | PNG/token audit passes, native tabs built. DESIGN_AUDIT lists a draft icon and older art conflicts. See PROJECT_STATUS for UI/visual run. PARTIAL. | DEV-01/02/37, QA-01. Compact/large/RTL, accessibility contrast/touch, final icon and visual signoff. |
| F00-02 | R02 / R03 / DATA_GUIDE / §§7–8. Offline geometry, orientation, time, licensed catalogs, no fake observation. | Analytic horizon geometry tests; candidate and attribution review. 88 constellations and catalog counts are targets. PARTIAL. | DATA-01–07, DEV-05–14, QA-02. Ephemeris/reference data, DST/poles/refraction, events, offline end-to-end, manual fallback, search/education and solar warnings. |
| F00-03 | R04 / UI_SPEC / §§6–8. Local planning, records, notifications, private storage/backup, consent. | Architecture and recovery prototype only. Product workflow NOT_TESTED. | DEV-04/13/34–36 and QA-05. Private lifecycle, safe import/export/restore, migrations and user approval. |
| F00-04 | R05 / DESIGN-03 / §4. Native max per configuration, actual size, silence, exposure and preflight. | Debug camera probe, pure request/delivery tests and nine actual 4032 × 3024 rear-lens captures on iPhone 13 Pro Max. Official suppression unsupported in this environment. PARTIAL, with 24/48MP and acoustic checks open. | DEV-15–19, QA-03. Physical devices including high-resolution and constrained shutter scenarios, long/repeated frames and error cases. |
| F00-05 | R06 / §§4, 6, 13. Unlimited foreground, pause/resume/extend, checkpoint and safe stop. | Portable duration and corruption tests pass. Real lifecycle, low space and endurance remain NOT_TESTED. | DEV-20/24/25/38, QA-04. Fault injection and 1/3/6/12/24h hardware matrix. |
| F00-06 | R07 / §§5–6. Precision/bounded work/disk, no per-frame Photos/JPEG, preservation. | Synthetic unit, queue concurrency, fault and benchmark evidence in PROJECT_STATUS. Portable A/B prototype. PARTIAL. | DEV-21–24/32/33/35, QA-03/04. RGB/RAW calibration, actual memory/thermal/low-space, tiled GPU/disk-backed parity, user preservation and output. |
| F00-07 | R08 / §§5, 8. Image processing, solver, expected vs detected, provenance. | Architecture boundary only and synthetic already-registered input. Actual processing and identification NOT_TESTED. | DEV-26–33, DATA-08 and QA-03/04. Real/negative/unreliable images, solver accuracy and output. |
| F00-08 | R09 / LOCALIZATION_GUIDE / §9. Offline installed localization, 33+ initial, 50+ extensible, RTL/red/gloves. | Five shell resource sets and explicit Japanese fallback, draft translations. PARTIAL, language coverage unverified. | DEV-03/37, DATA-06/07, QA-01/05. Full linguistic/scientific review, RTL, unit/calendar and semantic accessibility. |
| F00-09 | R10 / MONETIZATION / DESIGN-06 Rev.1 / §10. Free/no account, optional ¥500 localized nonconsumable, banner consent and no overlap. | Pixel insertion verified; pure policy checks fail closed. Real SDK/IAP/layout gates NOT_TESTED, no production calls in DEV-00. | DEV-39, QA-05, RELEASE-02. Device and sandbox entitlement, App Store territories/price, route and content overlap tests. |
| F00-10 | R11 / §§11–17. Reproducible project, low-cost CI, privacy, no reference assets, quality and global release. | Swift package/Xcode project/CI manifest and privacy baseline. See PROJECT_STATUS for PR, build and device limitations. PARTIAL. | DEV-38/39, QA-01–05, RELEASE-01–03. Device/OS minimum, profiling, license pins, listing/privacy and account/region release requirements. |

Other audit findings: `00_HQ_REFRESH_NOTES.md` overstates dimensions if applied to the current 863×1822 files. Old UI_SPEC references to the low-resolution icon/planner have been corrected. A dark or red token can pass body contrast while accent/border pairings fail control requirements. Banner eligibility must include actual protected activity even on an allowlisted parent. DEV-00R supersedes the prior DEV-00 completion boundary. The product hardware checks below retain mandatory acceptance criteria and named owners. No later acceptance ID, rollout stage or release requirement was removed.

## DEV-00R follow-on gates

The user approved DEV-00R as the foundation and feasibility completion review. Each row is a mandatory product gate. Record an independent PASS and evidence under every applicable owner before that stage can close. PENDING means the gate remains open. See [test procedures](TEST_PLAN.md#dev-00r-follow-on-test-procedures) and [roadmap ownership](DEVELOPMENT_ROADMAP.md#dev-00r-hardware-and-release-ownership).

| Gate | Requirements | Required owners | Evidence required | Product status |
|---|---|---|---|---|
| H00-01 | R05, R11 | DEV-15, DEV-16, QA-03 | 24MP and 48MP capable physical models. Record supported lenses and format combinations, requested/resolved/encoded dimensions, negative combinations and disclosures. | PENDING |
| H00-02 | R05, R11 | DEV-17, QA-03 | Physical capture on officially eligible and ineligible environments. Record runtime API result, request policy and independent acoustic observation. | PENDING |
| H00-03 | R05, R06 | DEV-18, DEV-20 | Compare custom exposure against resolved metadata across feasible ranges and record measured sustained capture cadence and unsupported configurations. | PENDING |
| H00-04 | R07, R08 | DEV-21 | Real registered RGB/RAW frames, linear channel-level reference comparison, bit-depth and clipping checks, provenance and preservation. | PENDING |
| H00-05 | R07, R08 | DEV-22 | GPU/CPU and tiled/untiled parity including edge tiles. Measure peak RAM/VRAM and sustained throughput on target devices. | PENDING |
| H00-06 | R06, R07 | DEV-23 | Physical free-space headroom and low/full-disk fault injection. Verify safe stopping, bounded staging and preservation of prior results. | PENDING |
| H00-07 | R06, R07 | DEV-24 | Real capture checkpoints. Test process termination, interrupted publication and corruption with last-good restore and no unsafe cleanup. | PENDING |
| H00-08 | R06 | DEV-20, DEV-24, DEV-25 | Exercise interruptions and foreground transitions, pause and compatible resume, protected controls and final safe stop on device. | PENDING |
| H00-09 | R05, R06, R11 | DEV-38 | Physical power and thermal/pressure profiles across representative modes. Verify warnings and safe behavior at thermal limits. | PENDING |
| H00-10 | R06, R07, R11 | QA-04 | Safe 1/3/6/12/24-hour runs with device, mode, interruptions, thermal/battery, disk and recovery evidence. | PENDING |
| H00-11 | R01, R05, R09, R11 | DEV-02, DEV-15, QA-05 | DEV-02R runs launch, independent navigation, restoration, language fallback, accessible layout and camera-unavailable handling on exactly iOS 18.0. DEV-15 verifies camera discovery and supported configurations on compatible physical hardware at the floor. QA-05 verifies integrated runtime compatibility and release settings. DEV-02R passed its simulator scope. See [stage evidence](DEV-02R_VERIFICATION.md#h00-11-runtime-verification). | PENDING |
| H00-12 | R01, R11 | DEV-01, QA-01, RELEASE-01 | Obtain user approval of the production icon, verify visual fidelity and asset-catalog variants, and inspect the signed archive before release. | PENDING |

## DEV-01 design-system traceability

| Acceptance | Requirements | DEV-01 evidence and downstream boundary |
|---|---|---|
| F01-01 | R01, R09 | Generated token equality, active contrast, shared components, dark/red/black theme foundations, scalable text and touch semantics. Full right/left reachability, spoken VoiceOver and release accessibility remain DEV-37/QA-01. |
| F01-02 | R01, R02, R03, R04 | Home and settings fidelity, five-tab presentation, honest empty content and reusable observing roles. Independent routing/restoration stays DEV-02. Sky, catalog, planner and records stay in existing functional stages. |
| F01-03 | R05, R06, R07, R08 | Capture, progress, storage and image presentation fixtures. Existing camera and processing baseline regressions preserved. H00-01–H00-10 and the product imaging gates are still required. |
| F01-04 | R09 | Five existing offline locales, wrapped long/RTL fixture, selection and persistence checks. Full translations, linguistic review and release RTL/accessibility stay DEV-03/DATA-07/DEV-37. |
| F01-05 | R10 | Banner sibling geometry, policy and last-content interaction checks. SDK, consent, StoreKit and purchase parity remain DEV-39/QA-05. |
| F01-06 | R11 | Design/asset audit, no Release fixture or reference images, simulator and CI. H00-11 minimum runtime and H00-12 production icon approval remain mandatory. |

[DEV-01 verification](DEV-01_VERIFICATION.md) records screenshots, executions, limitations and PR acceptance. The existing product requirement statuses and all twelve DEV-00R gates remain open where unverified.

## DEV-02 navigation traceability

| Acceptance | Requirements | DEV-02 evidence and downstream boundary |
|---|---|---|
| F02-01 | R01, R09 | Separate paths for five tabs, typed state, localized labels, same-tab policy, semantic scroll, RTL and accessible back. DEV-03/37 retain their complete language and accessibility gates. |
| F02-02 | R02, R03, R04, R08 | Typed owner and stable object, plan, record and result references. Sample transitions prove the interface. Functional map, catalog, planner, records and editor remain with their roadmap owners. |
| F02-03 | R05, R06, R07 | Protected navigation waits for session-owner acknowledgement. Capture and storage regressions retain DEV-00 results. H00-01–H00-10 remain open. |
| F02-04 | R09, R10 | Scope of safe restoration and cancellation. Banner policy uses the visible route, modal and work state. DEV-39 owns the SDK and purchase tests. |
| F02-05 | R11 | Latest iOS UI, no Release fixtures, real-device UI and requirement audit. DEV-02R tracks exact iOS 18.0 H00-11 evidence separately. H00-12 production icon remains pending. |

See [DEV-02 verification](DEV-02_VERIFICATION.md).

## DEV-03 localization traceability

| Evidence | Requirements | Stage coverage and downstream owners |
|---|---|---|
| F03-01 | R01, R09 | Native searchable language settings, independent navigation and restoration, RTL and Dynamic Type with actual shell test fixtures. DEV-37 and QA-01 retain product accessibility and VoiceOver checks. |
| F03-02 | R02–R04, R07–R09 | Display-only quantities and time/coordinate formatting, stable object IDs and alias interface. DEV-04/08 and DATA-01–08 retain persistence, licensed data, indexes and scientific proof. |
| F03-03 | R05, R06, R10 | Existing camera, work protection and fail-closed banner policy are covered by regression. DEV-15 through DEV-25, DEV-38/39 and QA-03–05 retain hardware, capture, and StoreKit/ads gates. |
| F03-04 | R09, R11 | Manifest, five installed shell tables and draft coverage, signed-off-language admission rules and CI audit. DATA-06/07 and QA-02/05 retain full linguistic/scientific review. RELEASE-01–03 retain listing and archive verification. |

## DEV-04 storage traceability

| Acceptance ID | Requirements | Evidence and continued ownership |
|---|---|---|
| F04-01 | R02, R03, R09 | Read-only catalog schema, verified crosswalks, bounded B-tree pages, locale separation and fallback. DEV-05–12, DATA-01–07 and QA-02 retain engine, licensed data, search and review. |
| F04-02 | R04, R10, R11 | Separate private user DB, safe position/notes binding, exclusive ownership, migrations and verified snapshots. DEV-13/34–36 and QA-05 retain record/planner/backup UI and integrated acceptance. |
| F04-03 | R05, R06, R07, R08 | Explicit dimensions, file policies, checksum and reconciled publication, measured usage and v1 A/B session recovery. DEV-15–33/35 and QA-03/04 retain actual camera modes, RGB/GPU, disk-full safe stop, capture recovery, lifecycle and final export. |
| F04-04 | R01, R09, R10 | Five tabs, design, navigation, RTL, localization and advertisements remain under the prior app and regression contracts. DEV-37/39 and QA-01/05 retain product accessibility and commerce acceptance. |
| F04-05 | R11 | System SQLite, isolated synthetic data, CI checks and exact-minimum-runtime work tracked in DEV-04 verification. DEV-15 and QA-05 retain H00-11 hardware and integrated release acceptance. H00-01–12 and all 62 stages keep their gates. |

[DEV-04 evidence and limitations](DEV-04_VERIFICATION.md)

## DEV-05 astronomy traceability

| Acceptance ID | Requirements | Evidence and continued ownership |
|---|---|---|
| F05-01 | R02, R03, R04 | Offline solar-system and stellar coordinates, explicit time scales and bounded events. Independent JPL/USNO/ERFA tests and model scope in DEV-05 evidence. DEV-06/07/09–11/13 and QA-02 retain their integrations. |
| F05-02 | R03, R09, R11 | Catalog v1 sciences and different display locales stay independent. DATA-01–08 retain licensed imports, operational orbit freshness and scientific text review. |
| F05-03 | R01, R05–R08, R10 | Sun geometry keeps safety and detection concepts separate. The original navigation, capture, recovery and monetization regressions remain. Production UI, sensor direction, camera, RGB, AR and solver gates remain assigned. |
| F05-04 | R11 | Pinned MIT C sources, test-only public reference numbers, Linux/macOS/current and exact iOS verification. H00-01–12 keep their responsible product owners. |

## DEV-06 direction traceability

| Acceptance | Requirements | Evidence and continued ownership |
|---|---|---|
| F06-01 | R02, R03, R04 | Portable quaternion, manual coordinates, absolute/relative frame distinction, calibration and ephemeris bridge. DEV-07/09–11/13 retain rendering, physical guidance, optical axes and planner work. |
| F06-02 | R01, R05–R09 | Localized native controls, stable physical axes with RTL, lifecycle and permission fallback. Existing navigation, imaging, SQLite and checkpoint regressions remain mandatory. |
| F06-03 | R10, R11 | Protected Sky routes, no background tracking, scoped purpose strings and Release diagnostic exclusion. DEV-39 retains commerce and ad SDK gates. |
| S06-01 | R02, R03, R11 | **PENDING**. DEV-09 and QA-02 verify absolute and relative direction on authorized iPhone hardware with an independent azimuth/inclination reference, interference, drift, latency and power. See [hardware protocol](SENSOR_ACCURACY.md#required-follow-up-s06-01). H00-01–12 keep their existing owners. |

## DEV-07 sky traceability

| Gate | Requirements | Evidence and ownership |
|---|---|---|
| S07-01 | R01/R02/R09/R10 | Native chart, gestures, independent controls, ad suppression, offline localization, accessibility, supported runtimes. [Verification](DEV-07_VERIFICATION.md) |
| S07-02 | R02/R03/R11 | Product integration remains pending for lawfully redistributed stellar, constellation and other operating catalogs. DATA-01–08 retain their gates. [Catalog contract](DATA_INTEGRATION_CONTRACT.md) |
| S07-03 | R02/R11 | CPU frame preparation and simulator evidence are recorded separately from physical 60 FPS, GPU, energy, latency and orientation performance. DEV-09, DEV-38 and QA-02/05 retain physical gates. [Benchmark](SKY_RENDERER_BENCHMARK.md) |

R01–R11, 62 existing stages, H00-01–12 and S06-01 are preserved.

## DEV-08 search traceability

| Gate | Requirements | Evidence and owner |
|---|---|---|
| S08-01 | R01–R04, R09–R11 | Offline Solar System search, bound catalog lookup, stable-ID favorites, route protection, accessible shell and exact-floor workflow. Candidate results in [verification](DEV-08_VERIFICATION.md). |
| S08-02 | R02–R04, R09, R11 | **PENDING**. DATA-01–08 deliver licensed operating catalogs. DATA-04 verifies authoritative crosswalks, identity conflicts and subtypes. DATA-06/07 verify localized names, reviewed alias provenance, search recall and ranking. QA-02 verifies scientific display and retrieval on distributed catalogs. [Data contract](DATA_INTEGRATION_CONTRACT.md) |
| S08-03 | R01, R02, R05, R11 | **PENDING**. DEV-09/12/14 verify real safety and guidance in their scopes. DEV-38 and QA-02/05 profile latency, memory, power and map/search transitions with approved data on hardware. S06-01 and S07-01–03 remain in effect. [Benchmark](SEARCH_BENCHMARK.md) |
