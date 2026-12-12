# Favorites architecture

Favorites reside in the existing user SQLite v3 database. The row holds the stable object ID, an optional saved display label and a UTC timestamp. The primary key prevents duplicates. Existing observations, recordings, migration histories and file references share the same protected storage policy and are independent of a catalog revision.

The storage actor serializes an atomic read-and-toggle transaction. Search, the focused map and the normal map use one app-session adapter. A per-ID pending guard prevents concurrent presses from starting duplicate operations. UI rereads the committed state on a successful save or removal. The previous indicator remains visible if a write fails, and the error sheet permits a later retry. The underlying SQLite owner lock and rollback policy stay in effect.

Listing uses bounded ID-ordered keyset pages. Lookup against the active catalog or built-in Solar System names happens after reading the saved IDs. An unavailable favorite remains visible with its saved label and a catalog-unavailable state. It may be removed explicitly. It can resolve again under the same ID when a licensed catalog is activated. Catalog and locale changes never rewrite favorite IDs.

Production opens Application Support through the DEV-04 storage adapter. Debug UI coverage uses an isolated fixture directory and a forced write-error case. User positions, search text and favorite labels are not sent off-device or emitted in diagnostic logs. The offline app does not need an account or paid entitlement to save or retrieve favorites.
