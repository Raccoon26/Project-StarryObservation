import Foundation
import StarryCore
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

let observer = try ObserverLocation(latitudeDegrees: 35.6895, longitudeDegrees: 139.6917, source: .fixture)
let alternate = try ObserverLocation(latitudeDegrees: -33.8688, longitudeDegrees: 151.2093, source: .fixture)
let time = try AstronomyTime.utc(year: 2026, month: 12, day: 12)
let tomorrow = try AstronomyTime(time.instant.addingTimeInterval(86_400))
let clock = ContinuousClock()
var checksum = 0.0

func sample(_ label: String, _ iterations: Int, _ operation: () throws -> Void) rethrows {
    var samples: [Double] = []
    samples.reserveCapacity(iterations)
    for _ in 0..<iterations {
        let start = clock.now
        try operation()
        let duration = start.duration(to: clock.now).components
        samples.append(Double(duration.seconds) * 1000 + Double(duration.attoseconds) / 1e15)
    }
    samples.sort()
    let p50 = samples[(samples.count - 1) / 2]
    let p95 = samples[Int(ceil(0.95 * Double(samples.count))) - 1]
    print("DEV05-PERF \(label) repeats=\(iterations) p50_ms=\(p50) p95_ms=\(p95) max_ms=\(samples.last!)")
}

func peakBytes() -> Int64 {
    var usage = rusage()
    #if canImport(Darwin)
    getrusage(RUSAGE_SELF, &usage)
    return Int64(usage.ru_maxrss)
    #else
    getrusage(Int32(RUSAGE_SELF.rawValue), &usage)
    return Int64(usage.ru_maxrss) * 1024
    #endif
}

try sample("cold-context", 1) { _ = try StellarObservation(time: time, observer: observer) }
let reused = try StellarObservation(time: time, observer: observer)
let stars = try (0..<133_000).map { index in
    let id = NavigationID("synthetic:\(index)")!
    let ra = Double(index * 577 % 360_000) / 1000
    let dec = Double(index * 137 % 180_001) / 1000 - 90
    let direction = try EquatorialDirection(rightAscensionDegrees: ra, declinationDegrees: dec)
    let motion = try ProperMotion(raMasPerYear: Double(index % 210 - 105), decMasPerYear: 30,
                                 convention: .tangentPlaneCosDeclination)
    return try StellarAstrometry(id: id, icrs: direction, epochJulianYearTT: 2000, properMotion: motion,
                                 parallaxMas: 20, parallaxUncertaintyMas: 1, provenance: "synthetic")
}
print("DEV05-PERF peakBeforeRepeatedBytes=\(peakBytes())")
try sample("single-moon", 300) {
    checksum += try OfflineAstronomy.position(of: .moon, at: time, observer: observer).distanceAU
}
try sample("solar-system-10", 100) {
    checksum += try OfflineAstronomy.solarSystem(at: time, observer: observer)[0].distanceAU
}
for n in [1, 1000, 10_000, 120_000, 133_000] {
    try sample("stars-\(n)", n > 10_000 ? 25 : 50) {
        try reused.forEachPosition(in: stars.prefix(n)) { checksum += $0.equatorOfDate.declinationDegrees }
    }
}
try sample("rebuild-context-date", 100) { _ = try StellarObservation(time: tomorrow, observer: observer) }
try sample("rebuild-context-observer", 100) { _ = try StellarObservation(time: time, observer: alternate) }
try sample("sunset", 100) {
    _ = try OfflineAstronomy.event(.riseSet(.setting), for: .sun, from: time, until: tomorrow.instant, observer: observer)
}
print("DEV05-PERF peakAfterRepeatedBytes=\(peakBytes()) checksum=\(checksum)")
