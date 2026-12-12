# DEV-08 offline celestial search

The Sky and Catalog roots open search through their own native navigation stacks. Favorites opens a protected Catalog destination. A result carries a stable `NavigationID`. Solar results open a focused copy of the existing calculated map in the originating stack. Back restores the query and category in that stack. Selecting a result does not request location or camera permission. The shared manual Observer location panel remains available.

## Responsibilities

| Component | Responsibility |
|---|---|
| `CelestialQuery` and `CatalogDesignation` | Bound input and page sizes, canonicalize locale, parse supported catalog families while retaining meaningful components. |
| `CelestialSearchEngine` | Merge local Solar System names with an optional catalog provider. Deduplicate by stable ID and return an opaque, query- and revision-scoped keyset cursor. |
| `SQLiteCelestialSearch` | Query the read-only DEV-04 database through bound inputs. Only reviewed names/aliases enter matching. Expose explicit catalog availability and identity resolution. |
| `SearchObservationService` | Evaluate geometric horizon and Sun separation for only the bodies on the current page. Use one observing context and cache up to ten positions. |
| `CelestialSearchScreen` | Debounce typed search by 160 ms, cancel on departure or supersession, check the request before display, and present loading, errors, absence, ambiguity and favorites. Native text editing owns IME composition. |
| `UserStorage` | Read and write favorites by primary key and publish success after the transaction commits. |

The installed languages are Japanese, Korean, English, Simplified Chinese and Traditional Chinese. The Sun, Moon, Mercury, Venus, Mars, Jupiter, Saturn, Uranus, Neptune and Pluto are searchable across all five independently of the display language. Their stable `solar:` IDs are shared with the chart. Pluto belongs to the Solar System category. No new science translations or external catalog data were imported.

Search name normalization reuses `CatalogAlias` and `LocaleSearch` for canonical composition, width, case, whitespace and Latin diacritics. Distinct scripts and IDs are preserved, including Simplified and Traditional Chinese. Production catalog import must provide reviewed official names and alias keys in the accepted locale registry. Name matches do not establish identity. The catalog result also exposes the independently resolved, ambiguous or unknown catalog designation.

Results use ascending match rank (exact ID, official name, reviewed alias, prefix, substring, browse) followed by binary stable ID order. Locale selects the display label and the alias normalization. The category and optional magnitude range constrain the candidate set. Unknown magnitudes stay unknown. Favorites are a separate saved list. Ads, entitlement and network do not enter the order.

## Geometry and safety

The chart and search share the manual/device observer and selected observing date. Without a context, names and favorites still work. Current-time search samples model geometry in 30-second buckets (60 seconds in Power Saving). Fixed dates remain fixed. Status distinguishes above, below, on the geometric horizon, no observer, stale fix, model range and unavailable calculation. Actual observing conditions remain unknown. Catalog-moving-object freshness and science models require reviewed operating records.

The Sun warning is shown even without an observer. Near-Sun checks share the DEV-05 15° geometry policy. The displayed diagram and coordinates are mathematical positions. The app does not issue an optical go-ahead, actuate a camera or start a pointing session. Physical pointing and safety acceptance remain with DEV-09, DEV-12 and DEV-14. [NASA solar viewing safety](https://science.nasa.gov/eclipses/safety/)

## UI and data scope

The production shell starts without an external provider. It reports unavailable catalog data separately from no matches in available data. Existing v1 kinds cover stars, constellations, deep sky, comets, minor planets, meteors and satellite categories. Galaxy, nebula and cluster filters require reviewed DATA-04 subtypes. No classification is inferred from a name. An approved provider can advertise subtype coverage without changing the query or screen contract.

The existing color tokens, cards, icons, enlarged touch targets and dock are reused. DESIGN-05 search rows and category controls are native and expandable at large text sizes. The current availability and search controls take the place of illustrative Popular and Recent sections and source imagery. The new strings are authored UI copy pending the existing language review gate.
