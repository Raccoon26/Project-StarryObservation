# Astronomy benchmark

Run `swift run -c release --scratch-path /tmp/starry-astronomy-build AstronomyBenchmark` on a Mac or Linux Swift host. The executable prepares one time/observer context and streams deterministic synthetic rows through it while accumulating a checksum. It also measures fresh context creation, standalone solar-system calculation and standard sunset search. Production rendering and database wall time are outside this harness.

Apple M1, Apple Swift 6.4.2, macOS 27.0. P50, P95 and maximum are milliseconds. Each line is from a single optimized process. Concurrent host activity can contribute to tail latency.

| Scenario | Repeats | P50 | P95 | Maximum |
|---|---:|---:|---:|---:|
| Cold stellar context | 1 | 0.061 | 0.061 | 0.061 |
| One Moon position | 300 | 0.0038 | 0.0042 | 0.391 |
| Sun, Moon and eight planets/dwarf planet | 100 | 0.041 | 0.165 | 3.424 |
| 1,000 stars | 50 | 0.421 | 1.094 | 2.272 |
| 10,000 stars | 50 | 5.508 | 8.835 | 14.356 |
| 120,000 stars | 25 | 77.859 | 108.049 | 141.356 |
| 133,000 stars | 25 | 83.083 | 100.747 | 105.847 |
| Change date | 100 | 0.0034 | 0.0088 | 0.105 |
| Change site | 100 | 0.0138 | 0.0432 | 0.283 |
| Standard sunset search | 100 | 0.0174 | 0.0584 | 0.105 |

Peak RSS was 28,360,704 bytes after preparing all input rows and 28,508,160 bytes after repeated work. The process used 3.54 s user CPU and 0.06 s system CPU in 4.79 s elapsed. The reusable preparation is immutable for a single instant and observer and has no mutable result cache. A date or site change creates a fresh context. Each streaming pass uses bounded working memory beyond caller-provided input and checks cancellation. The iPhone/simulator Debug smoke measures a separate repeated single-input stream and whole-process peak RSS. DEV-07 owns culling, projection and frame pacing; DEV-38 owns device profiling.
