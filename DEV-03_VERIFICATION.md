# DEV-03 localization verification

Base commit `cda26b622b90350f0cf1012584464c426868eb35` is the verified DEV-02R merge. The prior [exact-floor evidence](DEV-02R_VERIFICATION.md) is retained. This stage checks localization source and compiled assets, current UI and portable regression, with separate exact-floor evidence.

## Scope

33 candidate descriptors, five existing selectable languages, eleven explicitly flagged Debug drafts and coverage that excludes fallback. Native/scientific review and public release eligibility remain tracked independently. The searchable Settings child uses the existing tab stack, theme, view and banner components. The future object/translation interface and glossary have no catalog implementation or production scientific descriptions. See [architecture](LOCALIZATION_ARCHITECTURE.md) and [coverage](TRANSLATION_COVERAGE.md).

## Verification

Local evidence stays under `/tmp/starry-dev03`. The macOS and Linux jobs run the locale audit, portable Swift and existing design/gate checks. The iOS verifier asserts Release deployment metadata, installed resources and fixture exclusion before executing tests. Use only current-stage results when assessing DEV-03.

## Requirements audit

R01–R11, the 62-stage roadmap and H00-01–12 remain in effect. The iOS policy is unchanged. DEV-15 and QA-05 retain their H00-11 hardware and release work. Stage completion is contingent on actual verification and GitHub checks. DEV-04 remains NOT_STARTED.
