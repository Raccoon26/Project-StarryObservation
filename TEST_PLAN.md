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

## DEV-00 test entry points

- `scripts/check-foundation.sh` validates committed design PNG structure/dimensions, token and manifest consistency, portable Swift behavior and whitespace. GitHub runs the same command on Linux. Locally lint the Xcode plist, localization resources and app privacy manifest with `plutil -lint`.
- `swift test --scratch-path /tmp/starry-dev00/swift` verifies analytically derived horizon geometry, requested versus delivered dimensions, duration handling, ad gating, finite normalized frame ingestion, overload, tile parity, file count/size and corruption/failed staging. Images and matrices are synthetic; no test double establishes physical capability.
- Run XCUITest with the shared scheme for Japanese default, navigation, priority locale strings, language switch/relaunch and screenshots. App and simulator commands are in README. The current floor-runtime checks, compact hardware, spoken VoiceOver and language quality are separate validations.
- Run `SyntheticStack` in release configuration with `/usr/bin/time -l` on macOS. Compare equal dimensions at differing frame counts. Capture actual file bytes and peak RSS. Disk/full rate, frames over hours, GPU and battery characterize different conditions and must be measured in their responsible stages.
- Track the real device evidence in CAMERA_CAPABILITY_MATRIX and PROJECT_STATUS, including explicit denial/error/no-device and model combinations. Platform-only permission, signing, acoustic, background, thermal and endurance tests require hardware. Use representative 12MP and higher-capability devices and stop safely if thermal, battery or storage conditions require it.

## DEV-00R follow-on test procedures

Track each execution against the [gate IDs and mandatory owners](REQUIREMENTS_MATRIX.md#dev-00r-follow-on-gates) and attach the commands, hardware model and OS, input/configuration and measured output. These are open product acceptance tests.

- **H00-01, H00-02, H00-03** — Use physical 24MP/48MP-capable devices and record request, resolution and output by supported lens and format. Exercise the public shutter API with eligible and ineligible configurations and independent listening. Repeat across actual custom exposure settings and measure sustainable cadence.
- **H00-04, H00-05** — Compare a real registered RGB stack with a trusted full-frame linear reference at input bit depth. Verify per-channel precision and clipping, GPU and CPU parity, tile seams and live memory/throughput on device. Keep the existing monochrome fixture as a separate foundation regression.
- **H00-06, H00-07, H00-08** — Drive disk low/full and interrupt or terminate the physical capture process during staging. Verify safe recovery, restoration of the last verified result, protected unsaved work, lifecycle controls and compatible pause/resume.
- **H00-09, H00-10** — Measure battery, thermal pressure and resource use in safe device tests. Run the 1/3/6/12/24-hour matrix and log interruptions and recovery. Abort and record a safety limit when encountered.
- **H00-11** — DEV-02R exercises the shell on exactly iOS 18.0 using the procedure below. DEV-15 verifies actual camera discovery, availability and supported capability combinations at the floor on compatible physical hardware. QA-05 repeats integrated launch, navigation, preferences, permission fallback, camera handling and release configuration checks at the approved floor. A simulator no-camera result covers the fallback only.
- **H00-12** — Inspect reference-matched icon variants on-device and in the archive and retain user approval evidence before release.

For DEV-00R itself run `sh scripts/check-foundation.sh` and `STARRY_IOS_EVIDENCE=/tmp/starry-dev00r/ios sh scripts/check-ios.sh`. The macOS workflow exercises the unsigned release bundle and shell on an available iPhone simulator. Use the [separate device procedure](CAMERA_CAPABILITY_MATRIX.md#device-procedure) for actual capture evidence. Keep dated captures and distinguish any rerun from the original nine reports.

## DEV-01 design regression

Run `python3 scripts/generate_design_tokens.py --check`, `sh scripts/check-foundation.sh`, and `STARRY_IOS_EVIDENCE=/tmp/starry-dev01/ios sh scripts/check-ios.sh`. The simulator tests cover the five native tabs and selected traits, shell localization and preference persistence, supported camera diagnostic behavior, constrained banner layout and empty slot, last-content activation, themed and large-text gallery controls, mirrored navigation, and disabled/loading/error states. Verify release resource parity and exclusion of Debug fixture strings. Inspect actual screenshots separately and publish comparisons in [DEV-01 verification](DEV-01_VERIFICATION.md). Spoken VoiceOver, extended reachability and the real SDK request and fill lifecycle retain their downstream gates.

## DEV-02 navigation regression

Run `sh scripts/check-foundation.sh` and `STARRY_IOS_EVIDENCE=/tmp/starry-dev02/ios sh scripts/check-ios.sh`. The portable suite checks independent paths, typed identifiers, tab reselection, depth, modal conflicts, contextual placement, stale exit acknowledgement, work protection, bounded input, and malformed or incompatible navigation checkpoints. The iOS suite replays the nine DEV-01 cases and adds five-path traversal, full-screen presentation, active-route banner suppression, safe relaunch, compact layout, RTL back and localized display state. Use `--dev02-routes` for navigation previews. Keep test results and sanitized screenshots outside the repository.

Exercise launch, five tabs, independent paths, safe relaunch and anchor restoration, language fallback, camera diagnostic and unsupported-feature handling on the chosen minimum iOS runtime for H00-11. Record compiler and device/runtime separately. See [DEV-02 verification](DEV-02_VERIFICATION.md).

## DEV-02R minimum OS and regression

Use `STARRY_IOS_RUNTIME_VERSION=18.0 STARRY_IOS_EVIDENCE=/tmp/starry-dev02r/floor sh scripts/check-ios.sh` on an installed iPhone simulator at the exact release floor. The selector fails when only a different runtime or a mismatched explicit device is available. Record the printed runtime build. The iOS suite covers Japanese fallback, five paths, push and back, safe relaunch and scroll restoration, corrupt state, locale, theme and gloves, simulated camera fallback, banner geometry and protected routes, Dynamic Type and safe-area layout. Record the latest simulator and compact tests separately. Verify `MinimumOSVersion` in the built Info.plist and `minos` in the Release Mach-O. See [DEV-02R verification](DEV-02R_VERIFICATION.md).

## DEV-03 localization

Run `python3 scripts/audit_localization.py`, `sh scripts/check-foundation.sh` and `STARRY_IOS_EVIDENCE=/tmp/starry-dev03/ios sh scripts/check-ios.sh`. Verify registry admission, resource parity and generated coverage, malformed and missing tables, cycle rejection, positional formatting, plural categories, and independent display context. Run the shell suite on current iOS and repeat on exact iOS 18.0 when available. Compact UI checks include the language selector and the original banner and RTL regressions. Use Debug-only draft launches for unapproved locales. Keep images and timing logs outside the repository and record actual locale, runtime and device. Read [DEV-03 evidence](DEV-03_VERIFICATION.md) for current results. Preserve DEV-02R evidence and DEV-15/QA-05 H00-11 assignments.

Native-language review, scientific editorial review, complete VoiceOver and supported hardware/permissions, app listing translations, and DEV-39 purchases and SDK acceptance remain with their assigned stages.


## DEV-04 offline storage

Run `sh scripts/check-foundation.sh` and `STARRY_IOS_EVIDENCE=/tmp/starry-dev04/ios sh scripts/check-ios.sh`. Foundation runs the existing tests and new database and file-journal suites on Linux and macOS. `python3 scripts/check_storage_interruption.py` terminates a synthetic migration subprocess before COMMIT, requires a hot journal, and verifies the preceding version and original records after reopening. The Swift suite covers actual SQLite binding, transactions, FK enforcement, contention, cooperative cancellation, backup verification, schema/recovery faults, anchored path checks, protected file lifecycle, staging and deletion transitions, session isolation and checkpoint restoration. Synthetic disk-full failures use controlled faults.

The Debug-only seed/relaunch smoke exercises actual SQLite, file publication, checksums, schema and file policies in an isolated iOS app directory. Retain 18 inherited cases and require the new case on the current iPhone simulator and the official iOS 18.0 runtime (build `22A3351`). Compact regression includes storage, reachability above the ad, RTL and Night Red. The unsigned Release check verifies deployment metadata, Mach-O minimum OS, localization and fixture exclusion. In physical validation use a fresh sandbox fixture under the existing development identity and protect personal paths and IDs. Avoid Photos access and filling the phone's disk.

Run the three synthetic scenarios using `python3 scripts/benchmark_storage.py small|sparse33|dense50` with one scenario argument per run. Compare physical/logical sizes, index usage, peak RSS, migration time and query latency. The storage and recovery prototypes do not discharge the product tests for space, RGB, physical capture, endurance, backup or release. [DEV-04 evidence](DEV-04_VERIFICATION.md)

## DEV-05 astronomy

Run `python3 scripts/audit_astronomy.py`, `sh scripts/check-foundation.sh` and `sh scripts/check-ios.sh`. The astronomy tests compare per-body ray distance to independent Horizons data spanning 12 public/synthetic sites, and compare JPL geometric contacts, USNO Moon phases/seasons, and ESA HIP2/ERFA stellar and time results. Explicitly test time and longitude discontinuities, undefined azimuth, polar events, safe catalog interpretation, immutable context use and cancellation. The Debug route checks Sun/Moon position and a large off-main stream. The Release audit requires the MIT notice and fixture exclusion. Report current and exact iOS 18.0 results and the physical device separately. [Stage evidence](DEV-05_VERIFICATION.md)

## DEV-06 direction software and physical evidence

Run `swift test --filter Orientation` for known-axis quaternion math, reference and quality policy, manual alignment, bounded filtering and discarded generations. Run `SensorBenchmark` in optimized mode for synthetic latency and memory. Use the ordinary UI suite and exact iOS 18.0 runner for actual platform capability fallback, manual controls, protection and relaunch. Compact RTL and Dynamic Type additionally exercise the fixed physical sign.

For S06-01, DEV-09 and QA-02 use the separate [physical direction protocol](SENSOR_ACCURACY.md#required-follow-up-s06-01). Track DEV-11 optical accuracy and DEV-38 power and sustained resource measurements separately. Existing H00-01–12 remain required.

## DEV-07 map software

Run the portable SkyRenderer tests and `scripts/check-ios.sh` on latest available and exactly iOS 18.0. Check the twenty-two existing UI cases together with the added sky cases. Validate offline calculation without observer and with an explicitly supplied observer, projection continuity, indexed culling equivalence, remote-dataset failure, persisted manual options, Sun safety, night, Dynamic Type and protected route banners. Release checks exclude Debug fixtures, external datasets and mock assets. Compare actual chart screenshots to the approved map, navigation, night and accessibility references. [Renderer verification](DEV-07_VERIFICATION.md)

## DEV-08 search and favorites

Run Foundation for identity, Unicode, provider-state, cancellation, SQLite, geometry and persistent user v3 regression. Run all inherited shell cases and the DEV-08 scenarios on the current simulator and exactly iOS 18.0. Exercise compact-screen filtering, favorites, protected routes, accessibility text, RTL, solar warning, observer fallback, Night Red, Power Saving and glove targets. Verify the Release bundle excludes fixtures and external catalogs. Record simulator SQLite/FTS and screenshot evidence separately from Mac benchmarks and physical-device acceptance. [Verification](DEV-08_VERIFICATION.md) · [Benchmark](SEARCH_BENCHMARK.md)
