# Localization guide

星空観測 (Starry Observation) starts in Japanese. The user's in-app choice persists locally and the installed shell works offline. The targets remain 33+ initial languages and 50+ over time. [Coverage](TRANSLATION_COVERAGE.md) separates the five selectable shell languages from other candidates and tracks editorial and scientific verification.

## Authoring and promotion

1. Add a semantic message to [MESSAGES.json](localization/MESSAGES.json) and an original Japanese value. Add matching values and context in every installed `.lproj` table. Use stable keys for copy and separate IDs for routes and science.
2. Use expressive sentences instead of concatenated fragments. For the integer result count, supply each required form and the positional number placeholder `%1$@`. Reserve `%%` for literal percent inside templates. Use literal UTF-8 text in quoted Apple strings entries.
3. Track candidates and regional variants in [LOCALE_MANIFEST.json](localization/LOCALE_MANIFEST.json). Partial AI-assisted examples go in [SHELL_DRAFTS.json](localization/SHELL_DRAFTS.json). Preview with `--dev03-language-preview <id>` in Debug. Treat fallback values as missing when counting translation coverage.
4. Run `python3 scripts/audit_localization.py --write` to update typed keys, registry, Debug fixtures and coverage. Run the same command without `--write` and the Foundation and iOS tests to verify changes.
5. Before new public selection, record linguistic reviewer and evidence under `reviewEvidence`, review context, add complete tables and maintain Xcode localization references. Set the locale to `approved` only after `REVIEWED`. The five `existingShell` entries carry the DEV-02 user experience forward with editorial review pending. Product release readiness also requires scientific review evidence under `scienceEvidence` and release QA.
6. Review language and script names, punctuation, breaks, plurals, plain-language context, wrong-format states, screen layouts, accessibility labels and actual VoiceOver traversal. Review terminology against [the glossary](TRANSLATION_GLOSSARY.md) and source references.

| State | Meaning |
|---|---|
| MISSING | Original translated material for the tracked scope is absent. |
| DRAFT | Authored or machine-assisted copy awaits editorial review. |
| AUTOMATED_VALIDATED | Resource and format checks passed for the available copy. Coverage and editorial status are separate. |
| REVIEW_PENDING | Editorial sign-off is outstanding. |
| REVIEWED | A documented human review passed for the recorded scope. |

## Locale conventions

The manifest carries all 33 candidates. The Norwegian candidate uses BCP 47 `nb` for Bokmål and accepts legacy `no`; Nynorsk would require independent resources and review. Portuguese remains a generic `pt` candidate and the preview uses Portuguese as written in Portugal. Review separate `pt-BR` and `pt-PT` variants before enabling any shared or regional copy. Explicit `zh-Hans` and `zh-Hant` select different resources. Recognized regions map script-less Chinese to the corresponding script, and ambiguous `zh` falls back to Japanese. The product accepts a constrained language/script/region subset. [Unicode locale conventions](https://unicode.org/reports/tr35/) · [Apple localization identifiers](https://developer.apple.com/documentation/foundation/bundle/localizations)

## App language and system language

The app controls its own SwiftUI copy and text direction. iOS decides homescreen names and permission prompts from `InfoPlist.strings` and its system or per-app language settings. The diagnostic camera screen is a Debug tool. When capture becomes available, show a contextual localized explanation before the system permission request. The system photo picker, purchase sheet and App Store page follow OS/store rules. Display the actual StoreKit `Product.displayPrice` in DEV-39. App Store listing translation and privacy metadata have independent release evidence and settings. [Architecture](LOCALIZATION_ARCHITECTURE.md)

DEV-06 adds the direction panel, calibration states and contextual motion/location purpose strings to the five installed locales through the existing registry and audit. The 33 candidates, review states, Japanese default and fallback rules are preserved. RTL changes layout while physical axes stay the same.
