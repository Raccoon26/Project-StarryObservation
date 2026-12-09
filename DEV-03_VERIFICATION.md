# DEV-03 localization verification

Base commit `cda26b622b90350f0cf1012584464c426868eb35` is the verified DEV-02R merge. The prior [exact-floor evidence](DEV-02R_VERIFICATION.md) is retained. This stage checks localization source and compiled assets, current UI and portable regression, with separate exact-floor evidence.

## Scope

33 candidate descriptors, five existing selectable languages, eleven explicitly flagged Debug drafts and coverage that excludes fallback. Native/scientific review and public release eligibility remain tracked independently. The searchable Settings child uses the existing tab stack, theme, view and banner components. The future object/translation interface and glossary have no catalog implementation or production scientific descriptions. See [architecture](LOCALIZATION_ARCHITECTURE.md) and [coverage](TRANSLATION_COVERAGE.md).

## Verification

Local evidence stays under `/tmp/starry-dev03`. The macOS and Linux jobs run the locale audit, portable Swift and existing design/gate checks. The iOS verifier asserts Release deployment metadata, installed resources and fixture exclusion before executing tests. Use only current-stage results when assessing DEV-03.

### Local tests and visual evidence

- Foundation passed 38 Swift tests, including the 27 inherited tests, and seven audit error cases. The design PNG/token/manifest and H00-01–12 checks passed. Regression includes the existing ad policy, camera shell, horizontal coordinates, synthetic accumulation and checkpoint recovery.
- The initial iPhone 17e / iOS 27.2 run passed 18/18 with no failures, skips or reported runtime warnings. It covers all 15 original cases and three new tests for filtered search, actual selection and relaunch, Arabic mirroring and candidate exclusion, and large text across German, Hindi, Bengali, Thai, Hebrew and Persian fixtures.
- Actual snapshots were compared with the DESIGN-05 language composition and the DEV-01 components. The screen uses the existing back control, top artwork, info panel, native scrolling rows and dock. Selection indicators, autonyms and current-language names follow the reference. The search input and only the five installed rows reflect runtime scope. AX XXXL uses wrapping, vertical scrolling and the existing horizontally scrollable dock, including long German compound words.
- A signed Debug build using the existing identity and profile showed the English picker on iPhone 13 Pro Max / iOS 27.3. On relaunch, the same isolated navigation state restored the picker configured in Korean and Power Saving. The checked comparison excludes a physical capture that did not show the app. This visual test uses temporary launch arguments. XCTest independently verifies a user's saved language remains after relaunch. The physical visual review found a low-contrast system search prompt and the picker now applies the design text-secondary token.

## Offline and resource measurements

A local optimized Core harness loaded the five compiled Release tables with network access denied by the macOS process sandbox. Initial table load took 2.85 ms. Each of four runs cycled through 50,000 locale selections and performed 150,000 exact lookups in 0.57–0.62 s. Resident bytes after each run were 6,782,976, 6,782,976, 5,767,168 and 5,783,552. This measures the localized read path and formatter-free message lookup, with no repeated Bundle construction. The app has one immutable table cache for the installed build. SwiftUI render profiling and whole-device network restrictions are separate from this measurement.

The actual unsigned Release contained ten localized plist resources, totaling 9,983 logical bytes versus 8,216 in DEV-02R. The complete unsigned Release app tree measured 2,150,107 logical bytes versus 1,821,366. The measurements are file sizes outside App Store compression and install allocation.

## Requirements audit

R01–R11, the 62-stage roadmap and H00-01–12 remain in effect. The iOS policy is unchanged. DEV-15 and QA-05 retain their H00-11 hardware and release work. Stage completion is contingent on actual verification and GitHub checks. DEV-04 remains NOT_STARTED.
