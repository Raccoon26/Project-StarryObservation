# DEV-06 verification

Baseline `b0e09409df1e52016a46e43ab1c73c7bf569dd1b`. Stage branch `dev/dev-06-sensors`.

The user approved completion of the sensor software basis with official API checks, independent maths, synthetic sensor sequences, iOS adapter compilation, simulator unavailable/manual behavior and a separate physical gate when no device can be used. Earlier DEV-05 device connection checking was stopped at the user's request. No hardware search or re-connection was attempted for DEV-06. No actual phone error, power, device pose or absolute north claim is recorded.

The portable coordinate inputs and quality policy are specified in [sensor architecture](SENSOR_ARCHITECTURE.md), [coordinates](ORIENTATION_COORDINATE_SYSTEMS.md), [calibration](SENSOR_CALIBRATION.md), [accuracy and physical protocol](SENSOR_ACCURACY.md) and [benchmark](SENSOR_BENCHMARK.md).

## Scope and requirements

All R01–R11 and the 62-stage roadmap remain intact. H00-01–12 retain their existing owners and mandatory product conditions. H00-11 device camera and integrated release tests remain assigned to DEV-15 and QA-05. Separate S06-01 direction hardware evidence is required in DEV-09 and QA-02. DEV-07 owns the sky renderer and map gestures, and DATA-01 owns production data intake. Both remain outside this change. DEV-11 owns AR optical calibration and projection. The initial language roster, native shell, ad protection and offline astronomy conventions remain in effect.

## Current evidence

Runtime, test, benchmark and merge evidence is recorded as each gate concludes.
