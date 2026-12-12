# Sensor accuracy and hardware acceptance

| Quantity | Evidence |
|---|---|
| Astronomy model | DEV-05 independent fixture results remain 19.802 arcseconds maximum observed solar-system direction error and 0.078 arcseconds maximum observed stellar horizon error. |
| OS heading accuracy | Optional `CLHeading.headingAccuracy` applies to the OS heading. Negative, invalid or stale values cannot authorize native true north or act as independent 3D uncertainty. |
| Sensor quality | Freshness, native magnetometer calibration, angular rate and acceleration, directional discontinuity, and multiple indicators of magnetic interference. A field magnitude change alone cannot confirm interference. |
| Independent phone direction, manual alignment and lens error | UNVERIFIED. Separate from the input location, UTC time, astronomical model, device pose, projection and optical axes. No aggregate confidence claim. |

The filter performs shortest-path quaternion smoothing. Time constants are 160 ms for ordinary readings and 35 ms above 0.35 rad/s. Unexpected jumps require a second consistent sample. A supported magnetic pose with a sudden field change plus poor heading or a turn-rate discrepancy is flagged. Suspected interference freezes the internal filtered pose while the UI presents manual fallback. Recovery requires 12 samples without the field discrepancy. A stable distorted environment or slow gyro drift may escape detection. Synthetic precision describes software behavior and needs hardware validation.

## Required follow-up S06-01

DEV-09 and QA-02 each require evidence. Use an explicitly authorized physical iPhone and an independent surveyed true-north azimuth/level or calibrated fixture. Record model and OS, supported frames, approximate versus full location permission, sample and visible update rates, thermal/power conditions and independent reference provenance. Keep actual locations and identifiers private.

1. Measure several cardinal and intermediate azimuths and positive and negative elevations. Repeat in portrait, both landscape orientations, and near zenith/nadir. Collect rest stability, bias, absolute angular error and P50/P95/max.
2. Measure 90° and 180° steps with an independent clock or reference video. Report input age, first motion and settling time separately. Repeat after a long rest and report drift.
3. Change magnetic conditions using ordinary environmental cases, compare quality against independent readings, then remove the interference and validate recovery. Test denial, reduced accuracy, app background/return, screen lock, route changes, manual mode and permission revocation.
4. Compare requested and observed frequencies and foreground/baseline energy with Instruments on a physical phone. DEV-38 owns sustained resource profiling. DEV-11 owns camera-axis and lens projection validation. For DEV-09, DEV-12 and DEV-14, apply the solar review state together with conservative pointing uncertainty. Even an outside-cone result cannot establish safe optical use.

Current sensor software uses mathematical and synthetic fixtures plus actual simulator capability queries. No physical direction measurement was performed in DEV-06.
