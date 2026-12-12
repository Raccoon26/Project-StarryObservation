# Offline localization architecture

The SwiftUI shell selects language through a stable `AppLanguage` value backed by the platform-neutral `LocaleRegistry` in StarryCore. `starry.locale` persists the same five existing identifiers. Bad, obsolete or unapproved values use Japanese. The typed `.language` destination is a Settings child on the Home stack. Its destination can restore after restart. Search input stays within the active screen. Other tab routes, work ownership, banner policy and observer state retain their existing owners.

## Tables and fallback

Existing Apple `Localizable.strings` and `InfoPlist.strings` remain the storage format. The app reads the exact installed per-language compiled table once into immutable Swift values. Lookup avoids bundle creation and re-parsing while rendering or switching. Typed `MessageKey` and `CountMessage` are generated from a checked schema. Partial preview dictionaries compile only for Debug. The resource audit reconciles manifest, JSON drafts, Xcode regions, source keys and compiled Release values.

For a message, the catalog reports exact, approved parent, Japanese or emergency source. Parents are explicit, acyclic and follow declared order. Unselectable entries can enter the resolver only through the explicit Debug preview. Missing or unreadable files and invalid templates skip that source. If Japanese is unavailable too, the safe embedded Japanese error text avoids displaying an internal key. Fallback is visible to tests and excluded from coverage.

Apple String Catalogs are well suited to future translator workflows and automatic extraction. Migrating the existing tables now would duplicate resources and introduce new extraction behavior. Apple `.stringsdict` supports native plural rules, but explicit app-language Bundle resolution and portable format safety are needed on Linux and for a later Android port. The current count message uses validated flat variants and the applicable CLDR integer cardinal rules. Japanese, Korean and both Chinese scripts use other, English and German use one/other, and Arabic and Russian exercise their additional forms. New grammatical rules, fractional messages, gender and context require their own source-backed fixtures when introduced. [Apple String Catalog guidance](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog) · [Apple strings dictionaries](https://developer.apple.com/documentation/xcode/localizing-strings-that-contain-plurals) · [Unicode plural rules](https://cldr.unicode.org/index/cldr-spec/plural-rules)

Substitutions use positional preformatted text. Static and runtime checks require every positional argument and disallow unknown types or directives. A translator can change ordering and use escaped percent signs. Runtime formatting uses no C variadic string parser, preventing malformed templates from reinterpreting numeric or pointer arguments.

## Internationalization boundaries

`ObservationDisplay` accepts display locale, explicit time zone and hour cycle independently. It formats Gregorian display dates and 12-/24-hour clock, localized decimal/grouping, ISO 8601 UTC, explicit units, wrapped right ascension and signed declination. Storage/time exposure, azimuth/altitude, AU, light year, temperature and equipment values remain in their owning domain units. Numeric transformations or unit conversions belong in those domains. Canonical physical values and IDs never change for presentation. LTR isolation keeps catalog IDs and sexagesimal labels legible in a right-to-left sentence. Right-to-left UI does not transform geometry, optics, camera data or direction vectors.

## Future catalog content

| Record | Responsibility |
|---|---|
| Object | Stable typed ID, catalog cross-identifiers, type, reference frame/epoch, RA/Dec, distance, magnitude/band, uncertainty and physical attributes. Source/version and per-field provenance remain with scientific values. |
| Localized text | Object ID, BCP 47 language/script, common name, introductory and expert descriptions, terms, translation/editorial and science status, source revision and citations. |
| Alias | Object ID, original spelling, locale and alias kind. Store/search derived Unicode lookup keys without deduplicating identity by spelling. |
| Search result | One or more stable IDs and matched alias provenance. A validated crosswalk establishes identity. |

The design accommodates the target ~120,000 stars, ~13,000 deep-sky objects, 88 constellations, the solar system, phenomena, equipment and glossary entries. Scientific values live in a shared object record. Search looks across installed language aliases and stable catalog IDs. `CatalogAlias` provides lossless identity with derived lookup normalization for Unicode canonical equivalence, width and case. Latin-script diacritics may be folded as secondary search matching. Homonyms and catalog ambiguities produce separate candidates. DEV-04 provides SQLite tables for locale IDs, aliases, reviewed names and source-versioned explanations. Reads reuse the existing canonical locale and fallback graph. The catalog keeps scientific and translation review independent and exposes no unreviewed descriptions. See [catalog schema](DATABASE_SCHEMA.md#catalog-v1). DEV-08 and DATA-07 own the full search index. DATA-06/07 and QA-02/05 own sourced content and scientific/native-language review. No production catalog or scientific description collection is included by DEV-03.

## DATA-01 data attribution

The importer accepts canonical locale IDs from the existing registry. A locale's availability, a name's source and a description's translation and science review are independent. Physical values and crosswalks remain language-independent. DATA-06 and DATA-07 must review source and translator credit, publication rights and Swift search normalization of aliases. The 33 candidates and five installed shell locales retain their verified scope. [Provenance](DATA_PROVENANCE.md)
