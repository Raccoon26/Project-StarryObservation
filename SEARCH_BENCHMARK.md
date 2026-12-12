# Search benchmark

Measured December 13, 2026 JST on Apple M1 MacBook Air (8 GiB), macOS 27.0 build 26A428, Swift Release and system SQLite 3.54.0. The driver uses deterministic project-generated IDs and aliases. The scope includes 120,000 stars and up to 13,000 synthetic deep-sky objects. The 50-locale stress case uses 17 test-only locale identifiers and a denser alias distribution. No result or count refers to an operational catalog. Some runs overlapped local simulator tests and compilation.

```sh
swift build -c release --product SearchBenchmark --scratch-path /tmp/starry-dev08-bench
python3 scripts/benchmark_search.py /tmp/starry-dev08-bench/release/SearchBenchmark
```

The driver creates a temporary read-only catalog and isolated user database for each scenario, verifies SQLite integrity/foreign keys, runs 101 queries per workload and removes the fixtures. Each result page is limited to 24 objects. Cancellation begins 0.3 ms after scheduling a broad two-character substring query. It measures the time from the cancel request until the caller sees cancellation, including scheduling. Index bytes include the alias primary B-tree but exclude the dedicated trigram columns, shown separately. Peak RSS is the process high-water mark. Delta compares the first-query high-water mark with the high-water mark after the repeated workloads.

| Objects / locales | Alias rows | SQLite MiB | B-trees MiB | FTS MiB | First search ms | Peak RSS / delta MiB |
|---|---:|---:|---:|---:|---:|---:|
| 1,000 / 5 | 1,109 | 0.80 | 0.48 | 0.00 | 15.00 | 13.56 / 2.50 |
| 10,000 / 33 | 18,650 | 7.95 | 5.20 | 0.00 | 5.11 | 17.23 / 5.25 |
| 120,000 / 33 | 223,785 | 98.82 | 64.09 | 0.00 | 7.16 | 21.58 / 9.67 |
| 133,000 / 33 | 248,027 | 153.58 | 69.55 | 40.03 | 33.39 | 23.03 / 10.72 |
| 133,000 / 50 | 1,436,400 | 483.75 | 198.43 | 242.52 | 44.64 | 21.95 / 9.37 |

P50 / P95 / P99 / maximum latency in milliseconds.

| Objects / locales | Exact ID | Prefix | Substring | Kind | Page | Favorites | Cancel |
|---|---|---|---|---|---|---|---|
| 1,000 / 5 | 0.552 / 0.726 / 0.765 / 0.784 | 0.565 / 0.865 / 1.267 / 1.332 | 0.901 / 1.618 / 1.873 / 1.885 | 1.229 / 1.428 / 2.773 / 4.062 | 1.237 / 1.524 / 2.550 / 6.063 | 0.031 / 0.035 / 0.047 / 0.098 | 0.047 / 0.100 / 0.170 / 0.170 |
| 10,000 / 33 | 2.072 / 4.778 / 4.914 / 5.235 | 1.976 / 4.297 / 5.075 / 5.550 | 4.611 / 6.671 / 10.688 / 14.521 | 1.323 / 1.801 / 2.927 / 4.344 | 1.246 / 1.469 / 2.038 / 2.298 | 0.030 / 0.034 / 0.052 / 0.101 | 0.194 / 1.240 / 1.315 / 1.315 |
| 120,000 / 33 | 1.763 / 2.823 / 3.537 / 3.756 | 2.094 / 3.401 / 5.906 / 6.589 | 33.524 / 53.691 / 81.769 / 98.356 | 4.441 / 18.014 / 26.499 / 41.481 | 4.433 / 13.339 / 17.179 / 19.169 | 0.096 / 0.161 / 0.349 / 0.532 | 3.113 / 3.588 / 4.065 / 4.065 |
| 133,000 / 33 | 1.827 / 2.754 / 3.605 / 3.719 | 2.176 / 3.236 / 3.840 / 4.276 | 6.960 / 8.779 / 10.229 / 16.636 | 1.388 / 1.544 / 1.605 / 1.691 | 1.404 / 1.599 / 1.687 / 1.815 | 0.031 / 0.039 / 0.061 / 0.098 | 0.113 / 0.778 / 0.950 / 0.950 |
| 133,000 / 50 | 2.350 / 4.441 / 7.750 / 13.360 | 2.895 / 4.293 / 7.088 / 11.941 | 35.496 / 48.781 / 53.026 / 53.144 | 1.759 / 2.845 / 3.852 / 8.943 | 1.585 / 1.874 / 2.804 / 4.948 | 0.033 / 0.051 / 0.077 / 0.103 | 0.742 / 1.602 / 1.684 / 1.684 |


SQLite plans reported indexed lookup for the resolution namespace/number pair, an alias primary-key range on locale and search key, the covering object kind/ID index, and a virtual-table MATCH plan for trigram. The 120,000-row run exercised the non-FTS substring path. The optional index accelerates suitable queries at the cost of a higher installed size. DATA-07 should compare both using actual reviewed locale distributions before selecting shipped indexes.

Initial Mac engineering budgets from these data are p95 ≤ 20 ms for ID/prefix/category/page, ≤ 75 ms for representative substrings and ≤ 5 ms for cancellation acknowledgement, plus ≤ 30 MiB for runner peak RSS in this isolated process. These are measured workload targets. They do not cap catalog size or set iPhone guarantees. DEV-38 and QA-02/05 retain device frame cadence, search latency, memory and energy validation on approved distributions.
