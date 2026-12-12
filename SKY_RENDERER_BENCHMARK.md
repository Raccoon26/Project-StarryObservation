# Sky renderer benchmark

The benchmark input is project-generated and uniformly distributed on a sphere. One in ten symbols is deep sky, names are sparse, and stellar magnitude is deterministic. There is no catalog source, device location, or live motion in the experiment. Counts of 500,000 are a scaling probe. The existing project catalog targets are unchanged.

```sh
swift build -c release --product SkyRendererBenchmark --scratch-path /tmp/starry-sky-bench
for n in 1000 10000 50000 120000 133000 500000; do
    /tmp/starry-sky-bench/release/SkyRendererBenchmark "$n" 120
done
```

The executable records index construction, first prepared frame, P50/P95/P99/max frame preparation, process CPU, peak resident set size, maximum marks and mean candidates. It rotates the viewport over 120 samples in each scenario. The shorter-axis FOV is 30° for narrow, a rotation across 60°/90°/100° for ordinary, and 160° for wide. Width and height are 393×350 points. The Core result excludes Canvas rasterization and compositing.

| Objects | Index and input ms | First prepare ms | Ordinary P50 | P95 | P99 | Max | Wide P95 ms | Peak RSS MiB |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1000 | 4.21 | 3.31 | 0.09 | 0.55 | 0.82 | 2.07 | 0.80 | 8.36 |
| 10000 | 10.55 | 3.52 | 0.27 | 0.84 | 4.65 | 6.08 | 8.12 | 12.22 |
| 50000 | 65.31 | 6.39 | 1.55 | 4.73 | 7.43 | 17.22 | 7.74 | 31.11 |
| 120000 | 174.06 | 6.87 | 3.67 | 10.30 | 16.56 | 52.38 | 29.25 | 53.97 |
| 133000 | 190.89 | 8.09 | 4.99 | 16.23 | 35.54 | 45.55 | 31.35 | 56.23 |
| 500000 | 1064.64 | 71.46 | 22.17 | 58.74 | 181.98 | 357.22 | 77.47 | 160.45 |

Local Apple M1, 8 GiB memory, macOS 27.0, Xcode 27.2, Swift 6.4.2. This run overlapped simulator startup and a compilation. Process CPU and observed latency can diverge when another task takes host CPU time. At 133,000 objects the ordinary indexed pass examined 43,428 candidates on average, with up to 14,197 drawn marks. The 500,000-wide path encountered up to 112,361 marks and is a scaling limit for continuous redraw. The view direction, right and up bases are prepared once, and projection is three dot products instead of a quaternion-per-object rotation. The comparative regression verifies equivalent visibility with the exhaustive projection at poles and near the wrap seam.

The Debug simulator probe `--dev07-sky-performance 133000` renders its own synthesized scene through Canvas. It issues pan and zoom inputs at a requested 60 Hz, observes distinct Canvas draw callbacks, and measures command-building cadence and input-to-draw latency. It does not measure when the compositor presents a frame, device sensor latency, independently charged GPU load, thermal limits or energy. These product measurements remain owned by DEV-09, DEV-38 and QA-02/05. The CI retains the synthetic projection checks without adding a performance threshold dependent on shared-runner load.

## Simulator Canvas measurements

iPhone 17e simulator, iOS 27.2 build 24B8117, on Apple M1. Each run offered 180 pose inputs. The first small run was cold and includes simulator startup scheduling. Intervals are between observed distinct Canvas draw callbacks. CPU is process execution expressed as a percentage of one core and RSS is whole-app peak memory in this debug experiment.

| Synthetic objects | Draws | P50/P95/P99 interval ms | Max ms | Mean/min callback FPS | First callback ms | Input-to-draw P95 ms | CPU | Peak RSS MiB |
|---:|---:|---|---:|---|---:|---:|---:|---:|
| 1,000 | 118 | 16.66 / 17.45 / 18.71 | 21.16 | 60.07 / 47.26 | 1,053.84 | 17.37 | 26.78% | 202.39 |
| 133,000 | 163 | 25.61 / 29.09 / 30.39 | 37.06 | 43.62 / 26.99 | 71.20 | 29.93 | 102.06% | 236.83 |
| 500,000 | 180 | 90.23 / 99.28 / 142.15 | 199.44 | 12.62 / 5.01 | 102.53 | 100.73 | 100.25% | 319.28 |

The 60 FPS goal remains open with the operating dataset on a supported physical device. A separate device profile is required before selecting GPU work or making an energy or refresh-rate claim. The measured pan/zoom inputs are synthetic. Real sensor arrival and frame presentation timing stay with S06-01 and S07-03.
