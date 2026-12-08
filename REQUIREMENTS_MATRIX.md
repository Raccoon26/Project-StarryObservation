# Requirements traceability
Baseline; all implementation evidence pending. R IDs map to PROJECT_SPEC sections; granular requirements within each section must be expanded into test IDs by responsible stage. Never consider a group passed just because one check passed.

| ID | Requirement group | Stages | Required evidence | Status |
|---|---|---|---|---|
| R01 | Design/navigation/accessibility | DEV-01/02/37, QA-01 | five tabs, screenshots, hit targets, no raster UI | PENDING |
| R02 | Offline sky/sensor/AR/search | DEV-05–11, DATA-02/03/05, QA-02 | airplane mode, reference ephemeris, real AR, manual fallback | PENDING |
| R03 | Catalog/education/equipment | DEV-12/14, DATA-01–07, QA-02 | licensed actual counts, aliases, sources, FOV, solar safety | PENDING |
| R04 | Plans/records/backup | DEV-13/34/35/36, QA-05 | local alerts, archive validation, records and rollback | PENDING |
| R05 | Native camera/silent/preflight | DEV-15–19, QA-03 | real native dimensions, supported modes, no OS bypass | PENDING |
| R06 | Unlimited/foreground/lifecycle | DEV-20/24/25/38, QA-04 | no arbitrary cap, safe stop and recovery, actual device | PENDING |
| R07 | Bounded precision/storage/export | DEV-21–24/32/33/35, QA-03/04 | bounded scratch, no Photos intermediates, atomic checkpoints, true dimensions | PENDING |
| R08 | Modes/processing/solver | DEV-26–33, DATA-08, QA-03/04 | real/synthetic tests, provenance, distinguish expected/detected | PENDING |
| R09 | 33+ locales/accessible/red | DEV-03/37, DATA-06/07, QA-01/05 | verified language coverage, offline/RTL/accessibility | PENDING |
| R10 | Free/banner/¥500/restore/privacy | DEV-39, QA-05, RELEASE-02 | no overlap, no ads in protected routes/owned/unknown, verified IAP | PENDING |
| R11 | Global distribution/quality/CI | DEV-00/38/39, QA-01–05, RELEASE-01–03 | licenses, real-device evidence, privacy, signed archive, PR gates | PENDING |

Every stage append individual acceptance IDs, source requirement, test/fixture/command, result, commit and blocker; cross-check all earlier requests and design notes, including Rev.1. Document contradictions, omitted features and decisions. No requirement may be silently deferred; user approval for scope changes.

## DEV-00 audit

All R01–R11 were checked against PROJECT_SPEC, DEV-00, the roadmap, data, localization, monetization and release guides, design tokens/spec and the DESIGN-01–06 inventory. The baseline table tracks release-level acceptance. The stage-level evidence below tracks partial DEV-00 implementation and outstanding owner stages without shrinking the roadmap.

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

Other audit findings: `00_HQ_REFRESH_NOTES.md` overstates dimensions if applied to the current 863×1822 files. Old UI_SPEC references to the low-resolution icon/planner have been corrected. A dark or red token can pass body contrast while accent/border pairings fail control requirements. Banner eligibility must include actual protected activity even on an allowlisted parent. The hardware gate controls DEV-00 completion ahead of the roadmap's concise “evidence or blockers” description. No later acceptance ID, rollout stage or release requirement was removed.
