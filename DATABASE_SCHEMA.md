# Database schema

Swift and the synthetic benchmark both load the same SQL files under [Core/Storage/SQL](Core/Storage/SQL). SQLite `application_id` identifies database families. The local user database uses `1398031189` and the catalog uses `1398031171`. `user_version` is the schema version in each family. Data-release versions are independent manifest fields.

## Catalog v1

| Tables | Contract |
|---|---|
| `source`, `object` | Stable source-issued `NavigationID`, classification and source. Data goals include stars, deep sky, constellations, solar-system and supported events or satellite objects. |
| `astrometry` | Optional fixed-object measurements. RA and declination in degrees with explicit frame and epoch. Proper motion and parallax use mas/year and mas. Magnitudes carry a photometric band when known. Distances and physical sizes carry units. Angular size uses arcseconds. Unknown measurements remain NULL. |
| `moving_model`, `field_provenance` | Separate reference, epoch/time scale, validity and source for moving models. Per-field references identify original records, methods and uncertainty. The future ephemeris engine interprets the model. |
| `identifier_claim`, `identifier_resolution` | Preserve claims, original designations, review, collision evidence and independently verified outcomes. An accepted identifier maps to one stable object via a verified claim. Ambiguous identifiers remain ambiguous. |
| `locale`, `localized_text`, `alias` | Separate rows per object and locale. Names, spelling, aliases, derived normalized search key, beginner/expert copy, translation and scientific review, source, version and citation. Physical measurements remain in one record. |

Primary keys and B-trees support object ID, catalog identifier, kind and ID, RA with declination filter, visual magnitude, locale names, and locale-scoped alias prefixes. A caller splits any right-ascension window that crosses 0/360° into two queries. User queries use bounded page sizes and stable cursors. Matching names and aliases can return multiple IDs without merging identities. Arabic, Hebrew, Persian and Simplified and Traditional Chinese store separate Unicode spellings. The locale registry controls approved fallback and canonical lookup; the scientific copy is withheld until reviewed.

## User v1–v3

| Migration | Tables and constraints |
|---|---|
| v1 | `observation`, `favorite`, `equipment`, `plan`, `plan_target`, `plan_equipment`, `capture_preset`. UTC epoch seconds and IANA time-zone IDs are independent. Explicit optional location pairs accept latitude −90…90 and longitude −180…180. Catalog IDs are outside the user DB's foreign key graph. |
| v2 | `capture_session`, `file_record`, `result`, `processing_record`, `recovery_job`. Session ID, fingerprint, selected and delivered dimensions, lens, mode, format, elapsed/exposure, checkpoint version/time/generation, frames and status. Results refer to managed master and optional original; handling and export status remain local. |
| v3 | `observation_attachment` joining records to managed files, plan time and result time indexes. Removing an observation releases only its DB association. File ownership and retention remain separate. |

Observation create/read/update/delete, favorite mutations and queries, session registration and checkpoint metadata, validated file publication/read, and cache eviction use typed Swift APIs. The remaining tables establish contracts for later product stages. No file payload is stored as a BLOB. On user-driven app features, plans and results will adopt the same transaction and ownership rules. All timestamps, physical values and IDs persist independently of display locale.

## Version evolution

The DB and checkpoint format versions are separate. Changes to IDs, meaning, coordinate/unit definitions or provenance require a documented schema/data release and reviewed migration before shipping. Restore a snapshot only through the explicit recovery procedure. Previous versions and intermediate fixtures stay outside the production bundle. [Migration policy](DATA_MIGRATION_POLICY.md)

## DATA-01 field compatibility

The [schema crosswalk](DATA_SCHEMA_VALIDATION.md) records how HYG and OpenNGC fields fit v1 and tracks held fields. Constellation region and vertex topology require a versioned catalog schema change in DATA-03. Extended measurements, representation precision and additional passbands require explicit review. User v3 and catalog v1 DDL remain unchanged.
