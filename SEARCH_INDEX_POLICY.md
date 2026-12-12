# Search index and identity policy

Search uses the existing read-only SQLite catalog v1. It avoids a second database and does not load the alias collection into Swift memory. Fixed SQL shapes and bound parameters isolate query text. SQLite cancellation uses the existing progress handler. A bounded page is read at a time.

## Index paths

| Mode | Path |
|---|---|
| Exact stable key | `object.id` primary key. The reserved solar keys are served by the Solar System engine. |
| Exact external designation | `identifier_resolution(namespace, normalized)`, joined to its claim. Only a verified resolved claim can identify a target. Ambiguous claims return distinct eligible candidates and keep their ambiguity state. |
| Name and prefix | Per-locale B-tree range on `alias(locale_id, search_key, object_id, spelling)`. Matching a reviewed localized spelling supplies official-name rank. Multiple reviewed aliases retain only the best rank per ID. |
| Substring | After preferred matches are exhausted, SQLite uses `instr` on the reviewed locale scope. It admits two or more characters. Numeric designation and namespaced-ID queries skip substring matching. |
| Optional trigram acceleration | A complete, validated `alias_trigram` FTS5 side index can accelerate a common normalized term of at least three scalars. Exact containment and the source alias review are rechecked. A missing index or SQLite support keeps the portable query path. |
| Filters and paging | Known category scope, optional magnitude range, and keyset `(rank, id)`; empty-query browsing goes directly through object keys. Result labels use the DEV-03 locale fallback. |
| Displayed designations | New v1 builds index resolved designations by object ID. Existing v1 files are readable. |

A later data build may create `alias_trigram` with columns `search_key`, `locale_id UNINDEXED`, `object_id UNINDEXED`, `spelling UNINDEXED`, and `tokenize='trigram'`. Index only reviewed source alias rows and verify complete parity with that projection before signing the catalog manifest. Trigram matching is a byte-stable candidate optimization after locale folding. It does not replace script-aware editorial policies, Japanese/Chinese/Thai segmentation or RTL testing. [SQLite query planner](https://sqlite.org/queryplanner.html) · [FTS5 trigram tokenizer](https://sqlite.org/fts5.html#the_trigram_tokenizer)

## Catalog designations

Messier and M share a namespace. NGC, IC, HIP, HD, HR and GJ retain their own. ASCII width/case and leading zeros on the primary number normalize. Meaningful suffixes, GJ decimals and component separators are retained. A future catalog can add a tested normalization policy without affecting object IDs. Different namespaces do not self-resolve. Official crosswalk approval belongs to DATA-04. The synthetic fixture demonstrates the mechanism with zero production records.

Cursors bind the full query and the verified catalog data version and SHA-256. Reopen a new provider with a new revision on activation. Active screens discard their previous cursor after a query, locale or category change. There is no persistent query/result cache. Debug tooling uses a synthetic provider and production construction rejects it. The app release includes no catalog file at this stage.
