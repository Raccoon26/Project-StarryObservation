# Catalog scientific quality rules

| Rule | Intake disposition |
|---|---|
| Source format | Verify receipt first. Strict UTF-8 and CSV column inventory, full gzip CRC, no unexpected HTML/LFS. Unknown fields or invalid widths stop schema intake. |
| Coordinates | RA hours × 15 into degrees, signed declination including negative zero sexagesimal, canonical RA [0,360), Dec [-90,90]. Keep explicit frame/Epoch. Compare parallel encodings and isolate mismatches. Verify B1875 to J2000 handling independently before combining geometry datasets. |
| Motion, distance, brightness | Require units and paired motion. Preserve a signed measured parallax and record its uncertainty separately. HYG sentinel and missing values become NULL. No photometric band substitution by display brightness. Convert OpenNGC axes from arcmin to arcsec exactly. |
| Identity | Invalid or duplicate primary IDs stop normalized publication. Treat duplicate designations and component/group relationships as audit evidence. Review crosswalks before resolving. An alias collision is never a merge signal. |
| Source uncertainty | Record source edition, native regime, license disposition, uncertainty and field transform. Exclude scopes with unavailable grants, unknown frames or invalid values until the owning data stage can verify them. |
| Moving models | Input requires source record/model, reference, named time scale and ordered UTC validity interval. Retain data revision and measurement uncertainties in provenance. Freshness, propagator limits and review remain product gates. |
| Localization and science | Valid locale registry IDs and UTF-8, original language separate from local names, editorial and scientific review tracked separately. Field mappings require evidence. |
| Release | Revalidate SQLite and its external receipt, exact known schema, read-only access, indexed queries, provenance and file hash. Keep data and artifacts outside source tree until appropriately cleared. |

Audit reports include raw row counts, scientific candidates, field missing/range statistics, source codes, collision groups and selected discrepancy locations. Scientific candidates remain subject to provenance, identity and rights review. Approval status is independent of numerical validity. Actual catalog size, subgroup counts, compression, images and solver indexes are measured in the downstream DATA stages. [Source audit](DATA_SOURCE_AUDIT.md) · [Fixture verification](DATA-01_VERIFICATION.md)
