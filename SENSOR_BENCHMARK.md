# Sensor benchmark

Reproduce using `swift run -c release --scratch-path /tmp/starry-sensor-bench SensorBenchmark`. The benchmark streams deterministic synthetic motion at 15, 30 and 60 Hz, starting with ±1° alternating noise and then a 90° synthetic turn over 250 ms. It reports stationary absolute output deviation and time after the turn ends to reach a 2° band. A 200,000-sample run measures the portable ingest wall time in groups of 2,000 with constant filter state.

Apple M1, macOS 27.0, optimized Swift. The synthetic stationary input has 1° absolute deviation before filtering.

| Input rate | Stationary P50 / P95 / max (degrees) | 90° turn settle after end (ms) |
|---|---:|---:|
| 15 Hz | 0.2054 / 0.2054 / 0.2054 | 350.0 |
| 30 Hz | 0.1038 / 0.1038 / 0.1038 | 316.7 |
| 60 Hz | 0.0520 / 0.0520 / 0.0520 | 266.7 |

All 200,000 samples were processed. Across 100 batches, per-sample wall time was 0.236 μs P50, 0.645 μs P95 and 0.957 μs max for the deterministic stream. Whole-process peak RSS was 6,160,384 bytes. The reported settling time includes filter response and synthetic sampling cadence. Input delay in this fixture is set to zero. The Debug diagnostics expose actual sample arrival age and observed interval when hardware provides a reading.

Platform-specific SDK update and display cadence, physical jitter, power, thermal behavior and camera-alignment error require actual sensor evidence. The estimator keeps gradual drift visible for these tests. Sensor processing, UI publication and future sky frame rate are distinct quantities.
