import Foundation
import StarryCore

let clock = ContinuousClock()

func milliseconds(_ duration: Duration) -> Double {
    let parts = duration.components
    return Double(parts.seconds) * 1_000 + Double(parts.attoseconds) / 1e15
}

func report(_ name: String, _ observations: [Double]) {
    let sorted = observations.sorted()
    func percentile(_ p: Double) -> Double { sorted[max(0, Int(ceil(Double(sorted.count) * p)) - 1)] }
    print("\(name) n=\(sorted.count) p50=\(percentile(0.50)) p95=\(percentile(0.95)) max=\(sorted.last ?? 0)")
}

func sample(azimuth: Double, seconds: Double, rate: Double) throws -> OrientationSample {
    let manual = try ManualOrientation(azimuthDegrees: azimuth, altitudeDegrees: 0)
    return OrientationSample(pose: DevicePose(deviceToLocal: manual.pose.deviceToLocal, reference: .magneticNorth),
        timestamp: seconds, angularSpeedRadians: rate, userAccelerationG: 0, magneticMicrotesla: 42, calibration: .high)
}

func wrapError(_ value: Double) -> Double { min(value, 360-value) }

for hz in [15.0, 30.0, 60.0] {
    var filter = OrientationFilter()
    var noise: [Double] = []
    for index in 0..<Int(hz * 15) {
        let seconds = Double(index) / hz
        let input = try sample(azimuth: index.isMultiple(of: 2) ? 1 : -1, seconds: seconds, rate: 0)
        let reading = filter.ingest(input, now: seconds)
        if seconds >= 2, let output = reading?.pose.pointing.azimuthDegrees { noise.append(wrapError(output)) }
    }
    report("fixture stationary hz=\(hz) degrees", noise)

    filter = OrientationFilter()
    var settle: Double?
    for index in 0..<Int(hz * 2) {
        let seconds = Double(index) / hz
        let azimuth = min(90, seconds * 360)
        let input = try sample(azimuth: azimuth, seconds: seconds, rate: seconds <= 0.25 ? 2 * Double.pi : 0)
        let reading = filter.ingest(input, now: seconds)
        if let output = reading?.pose.pointing.azimuthDegrees, seconds >= 0.25, abs(90-output) <= 2, settle == nil {
            settle = seconds - 0.25
        }
    }
    print("fixture rapid hz=\(hz) settling_after_end_ms=\((settle ?? -1) * 1_000)")
}

var timings: [Double] = []
var processed = 0
let prior = try sample(azimuth: 0, seconds: 0, rate: 0)
var filter = OrientationFilter()
for group in 0..<100 {
    let start = clock.now
    for index in 1...2_000 {
        let timestamp = Double(group * 2_000 + index) / 60
        let input = OrientationSample(pose: prior.pose, timestamp: timestamp, angularSpeedRadians: 0,
            userAccelerationG: 0, magneticMicrotesla: 42, calibration: .high)
        if filter.ingest(input, now: timestamp) != nil { processed += 1 }
    }
    timings.append(milliseconds(start.duration(to: clock.now)) / 2_000)
}
print("fixture bounded stream processed=\(processed)")
report("per sample wall time ms", timings)
