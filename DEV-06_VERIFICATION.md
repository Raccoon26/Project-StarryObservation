# DEV-06 verification

Baseline `b0e09409df1e52016a46e43ab1c73c7bf569dd1b`. Stage branch `dev/dev-06-sensors`.

The user approved completion of the sensor software basis with official API checks, independent maths, synthetic sensor sequences, iOS adapter compilation, simulator unavailable/manual behavior and a separate physical gate when no device can be used. Earlier DEV-05 device connection checking was stopped at the user's request. No hardware search or re-connection was attempted for DEV-06. No actual phone error, power, device pose or absolute north claim is recorded.

The portable coordinate inputs and quality policy are specified in [sensor architecture](SENSOR_ARCHITECTURE.md), [coordinates](ORIENTATION_COORDINATE_SYSTEMS.md), [calibration](SENSOR_CALIBRATION.md), [accuracy and physical protocol](SENSOR_ACCURACY.md) and [benchmark](SENSOR_BENCHMARK.md).

## Scope and requirements

All R01–R11 and the 62-stage roadmap remain intact. H00-01–12 retain their existing owners and mandatory product conditions. H00-11 device camera and integrated release tests remain assigned to DEV-15 and QA-05. Separate S06-01 direction hardware evidence is required in DEV-09 and QA-02. DEV-07 owns the sky renderer and map gestures, and DATA-01 owns production data intake. Both remain outside this change. DEV-11 owns AR optical calibration and projection. The initial language roster, native shell, ad protection and offline astronomy conventions remain in effect.

## Current evidence

- On Apple M1 with macOS 27.0 and Xcode 27.2, the final Swift suite passed 90 tests, including 16 DEV-06 geometry and sensor scenarios. A macOS network-denying sandbox independently ran those 16 tests. The interrupted-DB-migration audit, 42 design PNGs and token audits, 33-candidate/five-installed localization audit, astronomy checksums and twelve gate reference checks passed. The first hosted build exposed duplicate names in a new test. The fixture names were corrected and the manual preference consolidated into one validated record.
- The local iPhone 17e with iOS 27.2 build `24B8117` passed all 22 UI cases on the first completed run. Its sensor tests exercised actual reported lack of sensor hardware, a protected Sky route, offline manual adjustments and relaunch restoration, RTL and maximum Dynamic Type. That initial app used the earlier two-key manual persistence. The final single-record implementation is verified separately.
- Synthetic data only was used for the filter benchmark. 200,000 processed events, stationary variation, rapid-turn settling and process RSS are recorded in [performance](SENSOR_BENCHMARK.md). Actual physical sensor and power measurements remain pending S06-01.

The final code candidate passed 90 Swift cases on both Ubuntu 24.04 and standard ARM GitHub macOS. The Foundation macOS runner also passed the entire 22-case UI suite on iPhone 16e and iOS 26.2 build `23C54`. The local iPhone SE (3rd generation), iOS 27.2 build `24B8117`, passed three focused cases including both direction tests with the new single-record persistence. [Candidate Foundation CI](https://github.com/Raccoon26/Project-StarryObservation/actions/runs/48914904407)

Visual review compared the actual manual and RTL simulator screens with the DESIGN-05 Sky, guidance, permission, error, night and accessibility references. The direction card uses existing design tokens, panels, button styles and native controls. The preserved Sky placeholder labels the map work for DEV-07. Japanese fallback in the Arabic Debug preview follows the existing locale policy. The physical azimuth sign stayed the same when the button order mirrored. Test screenshots remain local.

## Exact iOS 18.0 and stage disposition

The standard `macos-15` ARM runner with macOS 15.8.3 and Xcode 26.3 installed Apple's exact iOS 18.0 runtime. It confirmed image build `22A3351` and booted an iPhone 16 simulator. All 22 UI cases passed with zero failures or skips on `573cca4a1cda7d2ffc90651f1c51e5a12508d88b`. The same job compiled Debug and unsigned Release and verified the Release Mach-O minimum iOS 18.0 and exclusion of the SDK diagnostic flag and reference fixtures. App, Core and tests are identical in the closeout commit. The temporary workflow was removed after verification. [Exact-runtime job](https://github.com/Raccoon26/Project-StarryObservation/actions/runs/48914899698/job/150439306487)

DEV-06 software foundation completion is conditional on the final local regression and Foundation CI plus the verified merge of [PR #7](https://github.com/Raccoon26/Project-StarryObservation/pull/7). The PR records the final iOS 27.2 run and merge checks. S06-01 remains pending at the product stages. DATA-01 and DEV-07 retain their design and implementation scope.
