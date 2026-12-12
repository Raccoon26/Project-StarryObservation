# Offline import foundation

The tools run with the Python standard library in an external workspace. DATA-01 verifies the two selected upstream catalogs and their normalized candidate fields. Later stages supply reviewed normalized input mapped from licensed source bytes. A fixture or reference database remains ineligible for a production publication.

1. Fetch one explicitly pinned HTTPS source into an external workspace. Require explicit review mode for pending/reference inputs, reject unsafe redirects, oversized responses, HTML and Git LFS pointers, and verify exact size and SHA-256 before publication without overwriting a file.
2. In a separate offline command, verify raw receipts and run the HYG/OpenNGC shape, units, identifier, NULL, source and conflict audits. Preserve downloaded original bytes. Save reports separately from raw input.
3. Supply a normalized JSON build spec with scope, time, policies, pinned sources, evidence-backed identity ledger and records. The builder validates numeric and Unicode fields, source allowlists, units, epochs, moving models and review states before SQLite publication. It attaches each supported numeric field's source record and transform method. For multiple input rows mapped to the same object, the reviewed ledger persists their bindings as identity provenance.
4. Build catalog v1 under a new output directory. Stage and verify SQLite before publishing the manifest last. An interrupted output without a complete, matching manifest is never eligible to activate. Verify application ID, exact DDL, foreign key and integrity checks, source declarations and semantic digest. Validate external production receipts against an independently trusted manifest digest.
5. Document source, column and field differences with retained reviewer decisions. Release approval is external to the file being checked. Production aliases require the DATA-07 normalization proof.

```sh
mkdir -p /tmp/starry-data-review
python3 -B scripts/catalog_import.py registry
python3 -B scripts/fetch_catalog_source.py hyg-v44 /tmp/starry-data-review/hyg.csv.gz --review
python3 -B scripts/fetch_catalog_source.py openngc-main /tmp/starry-data-review/NGC.csv --review
python3 -B scripts/fetch_catalog_source.py openngc-addendum /tmp/starry-data-review/addendum.csv --review
python3 -B scripts/catalog_import.py audit \
  --raw hyg-v44=/tmp/starry-data-review/hyg.csv.gz \
  --raw openngc-main=/tmp/starry-data-review/NGC.csv \
  --raw openngc-addendum=/tmp/starry-data-review/addendum.csv
python3 -B -m unittest discover -s Tests/DataImport
```

`build SPEC OUTPUT [--raw SOURCE=PATH ...]` accepts explicit source receipts. `verify OUTPUT --production --expected-manifest-sha256 SHA` is a separate activation eligibility check. [Manifest schema](data/CATALOG_MANIFEST.schema.json) · [Executable fixture and negative cases](Tests/DataImport/test_catalog_import.py)

SQLite's byte layout may depend on platform, build and insertion order. The importer compares an ordered logical digest of known tables to distinguish byte-level differences from semantic changes. The manifest separately identifies the normalized input digest, SQLite tool version, raw checksums and file digest. Any production reference to copyrighted fields still requires the separate distribution gate. CI uses small synthetic fixtures without downloading operating data.
