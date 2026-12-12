# Sky catalog integration contract

DEV-07 is based on the verified DEV-06 main. DATA-01 remains PARTIAL and its [Draft PR #8](https://github.com/Raccoon26/Project-StarryObservation/pull/8) carries the source audit. The production provider explicitly returns an unavailable catalog. Shipped ephemerides come from existing MIT-licensed Astronomy Engine code. No HYG, OpenNGC, IAU/CDS boundaries, fixture catalog, or approved-source claim is included in Release.

`SkyCatalogProvider.snapshot(at:observer:)` returns one immutable, time and observer scoped catalog with an availability classification, typed horizon directions, stable NavigationIDs, optional names and photometry, classifications and sampled linework. Null measurements remain unknown. Strokes have separate line and boundary roles. IDs prefixed `solar:` are reserved for computed Solar System bodies. Translation and aliases belong to the catalog layer, and the renderer consumes display names and typed scientific units.

Production provider admission must verify license scope, source manifest, stable identity, SQLite integrity and API/schema versions before returning a revision. Guard data loading so a trust failure leaves the existing valid payload and user v3 state untouched. Read the catalog through the existing read-only SQLite API. Avoid a full unbounded SQL query for each frame. Use prepared astrometry, query pages or spatial bulk loading, and recover on stale context by replacing the snapshot. Never reuse a location- or epoch-dependent vector as a new observation context. Keep geometry topology, scientific evidence and catalog sources available for downstream verification.

| Stage | Required work |
|---|---|
| DATA-01/02 | Exact fixed-star sources, commercial field permission, coordinate provenance and conflicting crosswalk disposition. |
| DATA-03 | Exact licensed constellation geometry, epoch, polygon topology and membership including split Serpens, RA wrap and polar caps. |
| DATA-04–08 | Approved deep-sky objects and aliases, orbital freshness, localized science and images, solver index licensing and reproducibility. |
| DEV-08 | Offline indexed search and stable ID resolution. Developer fixtures can support independent software work. Production result coverage depends on approved datasets. |
| DEV-09/QA-02 | Physical sensor accuracy S06-01 and scientific parity/visible scene acceptance with approved datasets. |
| DEV-38/QA-05 | Real-device performance, thermal and battery measurements and final catalog and UI regression. |

The renderer's software gate and actual catalog-integration gate have separate evidence. None of these downstream obligations can be closed by a synthetic rendering benchmark. [DATA-01 direction and evidence](https://github.com/Raccoon26/Project-StarryObservation/pull/8) · [Existing SQLite schema](DATABASE_SCHEMA.md)

## DEV-08 search acceptance

`SQLiteCelestialSearch` reads the independently verified catalog and declares the categories present in its manifest. The distribution loader must validate rights, source records, database integrity, digest, reserved namespaces and complete reviewed alias keys before activation. No operating database ships in DEV-08. Preserve each verified object's stable ID across publications or supply an explicitly approved identity migration. Expose ambiguous claims without equating their candidates, and publish any optional trigram index only after proving parity with reviewed aliases. DATA-04 owns subtype and crosswalk validation, DATA-06/07 own translations and search aliases, and QA-02 verifies retrieval and scientific labels on the actual distributed bytes. [Index policy](SEARCH_INDEX_POLICY.md)
