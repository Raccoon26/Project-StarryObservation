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
