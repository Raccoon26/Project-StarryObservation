# DEV-02R minimum iOS compatibility and navigation verification

DEV-02R continues [PR #3](https://github.com/Raccoon26/Project-StarryObservation/pull/3) on `dev/dev-02-navigation` from verified commit `b45c39386299e5853645bc1c78d505c67eeece58`. Its [Linux and macOS CI](https://github.com/Raccoon26/Project-StarryObservation/actions/runs/48314751161) passed. The [original DEV-02 evidence](DEV-02_VERIFICATION.md) records the former iOS 16.0 build and unsuccessful 16.0/16.4 runtime downloads.

The explicit user decision in DEV-02R section 1 replaces the former provisional iOS 16.0 app floor with iOS 18.0. It reduces legacy OS maintenance and aligns the app with the supported Xcode runtime range and public camera APIs. The project carries this floor in Debug and Release for both the app and UI tests. The independent Core package still declares iOS 16 and macOS 13 because its portable Foundation interfaces do not depend on the app’s UI or camera APIs.

## Toolchain and API evidence

The host is macOS 27.0 (26A428), Xcode 27.2 (27B52), Swift 6.4.2, and iOS SDK 27.2. Apple’s matrix lists iOS 15–27 for deployment and iOS 17 or later for devices and Simulator. The SDK declares public shutter-suppression support from iOS 18 and StoreKit 2 from iOS 15. SwiftUI and the local Core compile for the chosen app floor with the current SDK. Deployment settings and API availability are build evidence. Per-device lens and format ceilings, suppression support, regional behavior and acoustics retain their separate gates. [Apple Xcode matrix](https://developer.apple.com/xcode/system-requirements/) · [Runtime installation instructions](https://developer.apple.com/documentation/xcode/downloading-and-installing-additional-xcode-components) · [Public shutter support](https://developer.apple.com/documentation/avfoundation/avcapturephotooutput/isshuttersoundsuppressionsupported) · [StoreKit 2 availability](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-15-release-notes)

## H00-11 runtime verification

Apple’s downloadable index identifies the iOS 18.0 release simulator as build `22A3351`. The installed Xcode has iOS 27.2 runtimes. Official `xcodebuild -downloadPlatform` attempts for 18.0 (arm64 and universal), build 22A3351, and supplemental 18.6 all reported unavailable. Opening the Apple Developer archive in the signed-in browser displayed the developer-account access support page. No 18.0 runtime image was obtained or installed. [Apple Developer runtime downloads](https://developer.apple.com/download/all/?q=iOS%2018%20Simulator%20Runtime) · [Apple account access help](https://developer.apple.com/help/account/access/resolving-access-issues/)

| Owner | Required evidence | Status |
|---|---|---|
| DEV-02R | Exact iOS 18.0 release simulator execution of the shell suite. Confirm launch, Japanese fallback, independent navigation, back, relaunch, settings and stable scroll restoration, corrupt state, locales, theme and gloves, no-camera handling, protected routes and banner spacing, Dynamic Type and safe area. | PENDING exact runtime |
| DEV-15 | At the approved floor, discover and exercise camera capability on supported physical hardware, including available and unavailable devices, lenses, formats, and relevant OS or region restrictions. Record supported combinations and real outputs. | PENDING |
| QA-05 | Validate floor compatibility in the integrated release build on compatible hardware, including preferences, error and permission handling, supported device behavior and the signed archive deployment settings. | PENDING |

The shell selector has a strict `STARRY_IOS_RUNTIME_VERSION=18.0` option. Five checks verified default selection on the current host, rejection when 18.0 is missing, rejection of the real 27.2 simulator as 18.0, and two synthetic cases that select only 18.0 when both 18.0 and 18.6 appear. These checks exercise the selector. The iOS 18.0 app launch and shell suite remain pending.

## Regression evidence

Local builds, logs and captures stay outside source control under `/tmp/starry-dev02r`. The unsigned Release verifier requires both the bundle’s `MinimumOSVersion` and the application Mach-O `minos` to be 18.0, and checks fixture exclusion and locale parity. Existing tests, navigation and restoration policies, artwork and historical evidence remain in place. The app’s four legacy SwiftUI change handlers now use the iOS 17+ overload with the same selection, scene and diagnostic behavior.

- `sh scripts/check-foundation.sh` passed 27 Swift tests, the synthetic accumulation and checkpoint recovery regressions, design token and manifest checks, validation of 42 design PNGs, and checks of all 12 follow-on gates.
- `STARRY_IOS_RUNTIME_VERSION=18.0 sh scripts/check-ios.sh` built the unsigned Release. The app `MinimumOSVersion` and Mach-O `minos` were both `18.0`, with `sdk 27.2`. The five locale tables and their key parity, manifest, fixture exclusion and absence of design reference PNGs all passed. The script stopped before UI execution with `No available matching iPhone simulator (requested runtime: 18.0)`. Debug and Release settings for both the application and UI-test targets resolve to `18.0`.
- The existing development identity and matching profile signed the iPhone build. The iPhone 13 Pro Max on iOS 27.3 displayed the Japanese Home, five tabs, Home with the 92-point Debug banner and Settings in Power Saving after app relaunch with the same isolated navigation state. A system account prompt overlaid the Night Red capture and that image was excluded. Visual inspection used the remaining three captures. Full interactive navigation and settings coverage comes from the simulator suite.
- The device camera inventory reported a 4032 × 3024 photo ceiling and active video format on each of the three rear lenses. Each advertised processed, Bayer RAW and ProRAW. The public shutter-suppression capability was unavailable on all three. DEV-02R performed capability discovery. The prior DEV-00R still-output evidence remains in the camera matrix, and 24/48MP delivery and actual listening are tracked in their downstream gates. See [camera evidence](CAMERA_CAPABILITY_MATRIX.md).

## Requirements and GitHub

R01–R11 remain product requirements and all 62 stages remain in the roadmap. The 12 DEV-00R gates retain all product and hardware obligations. DEV-02R updates the approved floor and separates each H00-11 owner’s evidence. H00-12 remains a user approval and release gate. The two latest-runtime simulator regressions and hosted Linux/macOS checks are tracked in the existing [PR #3 test evidence](https://github.com/Raccoon26/Project-StarryObservation/pull/3). [Requirement matrix](REQUIREMENTS_MATRIX.md#dev-00r-follow-on-gates)

**PARTIAL.** Exact iOS 18.0 shell execution is required before DEV-02 acceptance. Keep PR #3 in Draft and DEV-03 at NOT_STARTED while that evidence is pending.
