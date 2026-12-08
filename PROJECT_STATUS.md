# Project status — DEV-00 (2026-12-08 JST)

| Stage | Current status | Evidence and remaining work |
|---|---|---|
| DESIGN-01–06 | REFERENCES_AUDITED | 42 decoded PNGs, 27 DESIGN-05 paths, shared tokens and DESIGN-06 Rev.1 placement audited. Visual implementation and icon approval remain open. |
| DEV-00 | PARTIAL | Native shell, camera feasibility/probe, bounded stack, recovery tests, source review, offline locale baseline and portable CI. Physical camera gate BLOCKED by app provisioning. |
| DEV-01–39 / DATA-01–08 / QA-01–05 / RELEASE-01–03 | NOT_STARTED | Roadmap intact. No production observation, camera, catalog, language, accessibility, monetization or distribution capability declared complete. |

Baseline `fc1cc2b` from `origin/main`. Work branch `dev/dev-00-foundation`. See [traceability](REQUIREMENTS_MATRIX.md#dev-00-audit), [design evidence](DESIGN_AUDIT.md), [camera procedure](CAMERA_CAPABILITY_MATRIX.md), [technical details](TECHNICAL_FEASIBILITY.md), and [candidate licenses](DEPENDENCY_LICENSES.md). Japanese is the shell default. The other four locale resources cover the small shell only and await native-language and scientific review. iOS 16 is a provisional deployment floor, and this stage was tested with newer tooling. No production SDK, account, backend, tracking, ads, payment or App Store configuration was introduced.

## Evidence and commands

Host macOS 27.0 (26A428) on Apple Silicon, Xcode 27.2 (27B52), Swift 6.4.2, iOS SDK and simulator runtime 27.2. No physical identifiers or credentials are committed. Build logs, result bundles and screenshots are under `/tmp/starry-dev00`.

- Design: `python3 scripts/audit_design.py`, independent Pillow 11.3.0 full decode and contact-sheet review, and exact decoded pixel comparison for the 144px banner insertion. 42 PNGs and all designated manifest/token checks passed. Legacy mockups contain illustrative metrics and tab-label conflicts. UI_SPEC icon/planner wording now reflects delivered assets.
- Swift: `swift test --scratch-path /tmp/starry-dev00/swift`. 12 passed. The cases include valid/invalid sizes, explicit unlimited remaining time, analytic geometry, fail-closed banners, tile parity and precision, concurrent inbox overload, A/B rotation, bad generations, interruption and failed publication.
- Xcode: use README commands for the simulator and unsigned generic iOS Release build. Lint project, privacy and strings files with `plutil -lint`. The generic iOS Debug and Release builds passed without signing. The Release bundle contains the privacy manifest and five .lproj groups. It contains zero design PNGs and no Debug camera permission.
- UI: `xcodebuild … -destination "platform=iOS Simulator,name=iPhone 17e,OS=27.2,arch=arm64" -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test` passed 3/3 in `ui-final.xcresult`. Six screenshots were exported and inspected. Japanese Home, five tabs, off-device-language Japanese fallback, localized settings, immediate language switch and relaunch persistence verified. The AX XXXL Korean Home shows the English brand in two lines, and settings screenshots in Korean, English, Simplified Chinese and Traditional Chinese show readable text and selection. The OS-native iOS 27 tab bar and system settings form, with slim Home content, intentionally differ from the final reference compositions. Broader device size/accessibility acceptance remains DEV-01/37 and QA-01.
- Physical: `xcrun devicectl list devices` / `xcrun devicectl device info details --device <paired-device>` located an iPhone 13 Pro Max, iOS 27.3 (24C65), initially disconnected and then connected. Two existing unexpired development profiles include the device, but neither matches `com.raccoon26.StarryObservation`. No matching provisioning profile is available. Installation and all sensor/shot tests remain BLOCKED. No signing identity or configuration change was made. No 24/48MP device was confirmed available.
- GitHub: base branch API reported no protection and no active branch rules. Stage-level hardware gates still apply. Linux workflow uses standard public Ubuntu capacity with a versioned Swift image and pinned checkout; local app builds provide iOS evidence. No hosting or paid service was added.

## Synthetic imaging benchmark

Built Release with `swift build -c release --scratch-path /tmp/starry-dev00/swift`. Ran the resulting `SyntheticStack <width> <height> <frame-count>` with `/usr/bin/time -l`. Input was a deterministic alternating 0.25/0.75 monochrome Float field with identity registration. Checkpoints were written after frames 1, 2 and the last frame. Each run recovered the expected mean/count/geometry from disk, rejected excess inbox offers, retained precisely two generations and removed staging. Durable bytes below are actual file lengths. The staging bound includes three logical generations. Filesystem overhead is additional. RSS is process peak, measured on the Mac. Timing is end-to-end ingestion and publish elapsed, including host contention, with recovery outside the value shown.

| Synthetic geometry | Frames | Stable checkpoint bytes | Staging bound bytes | Peak RSS bytes | Processing and publish |
|---|---:|---:|---:|---:|---:|
| 4032 × 3024 | 3 | 195,084,368 | 292,626,552 | 264,699,904 | 6.88 s |
| 4032 × 3024 | 12 | 195,084,368 | 292,626,552 | 246,890,496 | 9.44 s |
| 4032 × 3024 | 96 | 195,084,368 | 292,626,552 | 487,636,992 | 4.67 s |
| 5712 × 4284 | 3 | 391,523,408 | 587,285,112 | 461,832,192 | 12.31 s |
| 5712 × 4284 | 12 | 391,523,408 | 587,285,112 | 512,081,920 | 9.25 s |
| 8064 × 6048 | 3 | 780,337,232 | 1,170,505,848 | 594,624,512 | 14.88 s |
| 8064 × 6048 | 12 | 780,337,232 | 1,170,505,848 | 729,038,848 | 17.04 s |

Disk bytes were stable with more frames for each geometry. Peak RSS varied across runs. The live input/accumulator bounds follow the design and tests, and iOS peak behavior, steady-state RSS, disk-full behavior, GPU, bit depth, registration, thermal and endurance still require profiling. The first benchmark attempt used an exact comparison with a differently rounded reference expression for an odd frame count. The reference now uses independent weighted sums before division, and the small three-frame integration fixture runs in CI. Development build fixes also included the Swift-imported photo-dimensions type, safe duration arithmetic for negative/extreme durations, and separate simulator/build architecture handling. Simulator QA exposed title truncation at the largest text size and an unstable language-picker accessibility selector. The app now wraps the full heading in scroll content and gives language rows explicit accessible selection and identifiers.

## Next stage and release blockers

The DEV-00 integrated baseline remains PARTIAL until the iPhone probe supplies required hardware evidence. A matching development provisioning profile and a testable 24/48MP-capable iPhone are needed to settle native dimensions, RAW/ProRAW, achieved exposure/cadence, Japan and other official shutter conditions, foreground restrictions, interrupts and thermal behavior. Device endurance for 1/3/6/12/24 hours belongs to QA-04 with DEV-20–25/38 integration. Production data/ephemeris, icon approval, localized scientific content, privacy/network audit and verified StoreKit/ads remain later gates.

DEV-01's token mapping and native components can be designed from this baseline. The sequential DEV-01 entry gate remains blocked by the open DEV-00 device gate and PR. Leave the DEV-00 PR open until required validations pass. Preserve all user-authored visual assets and the existing roadmap.
