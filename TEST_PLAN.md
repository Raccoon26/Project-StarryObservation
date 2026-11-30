# Test plan and quality gates
Every stage records exact commands, environment, device/OS, fixture provenance, actual results, failures and skipped checks. Unit, integration, UI, golden screenshot, property/boundary and regression tests. No mocked pass presented as hardware validation. Set quantitative tolerances in DEV-00 or relevant stage based on documented reference and measurements; no invented pass. Use fixed seeds, time/location, golden fixtures, independent ephemeris comparisons; record accepted deviations. Release blockers remain open until real-device verification.

| Gate | Required checks |
|---|---|
| UI | native layout vs references, 5 tabs, compact/large screens, Dynamic Type, VoiceOver, RTL, contrast, glove/one-hand, red no flash, error/empty/loading, no fake values |
| Offline | airplane mode fresh install with bundled catalog, manual location, search, time travel, guidance, planner, editing, records, no network dependency; denied permissions fallback |
| Astronomy | UTC/local time, DST, hemispheres, poles, horizon, epoch/proper motion, rise/set/no rise, lunar phase, orientation uncertainty, FOV units; compare independent reference and document tolerances |
| Camera | actual lens/mode/format maximum dimensions and selected/actual output, RAW capability, supported ISO/exposure/focus/WB, shutter region/OS constraints, no app-generated sounds, no silent downsample; real device in dark sky and controlled fixtures |
| Long sessions | 1/3/6/12/24h where safe and hardware permits; battery/thermal/memory/disk telemetry; fixed bounded default scratch after warmup within measured budget, no Photos intermediate assets; interrupt/background/low disk/kill/checkpoint corruption, recover last verified state; never force unsafe endurance |
| Imaging | linear accumulation vs reference, precision/registration/calibration, synthetic and real images, hot pixels/streaks/noise, sky foreground, quality rejection, no hallucinated stars, true dimensions, scientific vs aesthetic provenance, export/import round trip |
| Solver | known WCS/field, false positive/negative, confidence, failed solve, expected vs detected labels; real and synthetic fixtures |
| Storage | disk accounting, bounded queues, backpressure, orphan cleanup, protected checkpoints, optional originals/video budgets, final-only export, no Recently Deleted intermediates, backup corruption/path traversal/migration/rollback |
| Localization | 33+ verified language coverage, glossary/aliases, Unicode, RTL, plural/date/unit/timezone, long strings, no missing placeholder; native/scientific review |
| Monetization | all MONETIZATION gates including no overlap at compact/large text/RTL, ad-free no gap, no SDK activity in protected routes, StoreKit sandbox and device entitlement/refund/restore/offline |
| Security/privacy | dependencies licenses, no secrets, no unnecessary permissions, redacted logs, no location/images to ads, local backup privacy, network inspection, privacy manifests |
| Release | signed archive, TestFlight, store listing accurate, accessibility, rights/credits, region availability, review notes, no unsupported marketing |

Release stage QA-01 UI, QA-02 astronomy/offline, QA-03 camera quality and silence, QA-04 long capture reliability, QA-05 audit/regression including commerce. CI cannot replace hardware. If hardware unavailable mark BLOCKED/PARTIAL and give manual steps and evidence required. Use safe power/temperature guidance; stop at OS thermal or storage limits. No fake success screenshots or fabricated test counts.
