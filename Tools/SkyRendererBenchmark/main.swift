import Foundation
import StarryCore
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

func usage() -> (rss: Int64, cpu: Double) {
    var totals = rusage()
    #if canImport(Darwin)
    getrusage(RUSAGE_SELF, &totals)
    let multiplier: Int64 = 1
    #else
    getrusage(Int32(RUSAGE_SELF.rawValue), &totals)
    let multiplier: Int64 = 1024
    #endif
    let cpu = Double(totals.ru_utime.tv_sec + totals.ru_stime.tv_sec)
        + Double(totals.ru_utime.tv_usec + totals.ru_stime.tv_usec) / 1_000_000
    return (Int64(totals.ru_maxrss) * multiplier, cpu)
}

func milliseconds(_ duration: Duration) -> Double {
    let (seconds, attoseconds) = duration.components
    return Double(seconds) * 1_000 + Double(attoseconds) / 1e15
}

func percentile(_ sorted: [Double], _ fraction: Double) -> Double {
    sorted[max(0, Int(ceil(Double(sorted.count) * fraction)) - 1)]
}

let count = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 133_000
let iterations = max(30, CommandLine.arguments.dropFirst(2).first.flatMap(Int.init) ?? 120)
precondition(count > 0 && iterations > 0)
let clock = ContinuousClock()
let baseline = usage()
let start = clock.now

// A deterministic near-uniform unit sphere. This tool never processes source catalog data.
let golden = 137.50776405003785
let objects = try (0..<count).map { index -> SkyObject in
    let az = (Double(index) * golden).truncatingRemainder(dividingBy: 360)
    let z = 2 * (Double(index) + 0.5) / Double(count) - 1
    let alt = asin(z) * 180 / .pi
    let category: SkyCategory = index % 10 == 0 ? .deepSky : .star
    let name = index % 111 == 0 ? "Fixture \(index)" : nil
    let magnitude = Double((index * 391) % 1_400) / 100 - 1
    return SkyObject(id: NavigationID("fixture:\(index)")!, label: name, category: category,
                     direction: try HorizonDirection(altitudeDegrees: alt, azimuthDegrees: az),
                     magnitude: magnitude, tint: SkyTint.allCases[index % 3])!
}
let catalog = try SkyCatalogSnapshot(availability: .synthetic, objects: objects)
let prepared = clock.now
let time = try AstronomyTime.utc(year: 2025, month: 1, day: 15, hour: 9)
let observer = try ObserverLocation(latitudeDegrees: 35, longitudeDegrees: 140, source: .fixture)
let scene = try SkyScene(time: time, observer: observer, catalog: catalog)
let contextReady = clock.now
let options: SkyPreferences = {
    var options = SkyPreferences()
    options.magnitudeLimit = 9
    return options
}()

func frame(_ fov: Double, index: Int) throws -> SkyFrame {
    let pose = try ManualOrientation(azimuthDegrees: Double(index * 17), altitudeDegrees: Double(index % 121 - 60)).pose
    let viewport = SkyViewport(width: 393, height: 350, fieldOfView: fov, kind: .stereographic, pose: pose)!
    return try SkyRenderer.frame(scene: scene, viewport: viewport, options: options)
}

let first = try frame(100, index: 0)
let firstReady = clock.now
print("objects=\(count) scenePrepMS=\(milliseconds(prepared.duration(to: contextReady))) indexAndInputMS=\(milliseconds(start.duration(to: prepared))) firstFrameMS=\(milliseconds(contextReady.duration(to: firstReady))) firstMarks=\(first.marks.count)")

for (mode, fovs) in [("narrow", [30.0]), ("ordinary", [60.0, 90.0, 100.0]), ("wide", [160.0])] {
    let cpu = usage()
    let wall = clock.now
    var samples = [Double]()
    var candidates = 0
    var maxMarks = 0
    var checksum = 0
    for i in 0..<iterations {
        let start = clock.now
        let result = try frame(fovs[i % fovs.count], index: i)
        samples.append(milliseconds(start.duration(to: clock.now)))
        candidates += result.candidatesExamined
        maxMarks = max(maxMarks, result.marks.count)
        checksum += result.labels.count
    }
    let elapsed = milliseconds(wall.duration(to: clock.now))
    let current = usage()
    let sorted = samples.sorted()
    print("\(mode) n=\(iterations) p50=\(percentile(sorted, 0.50)) p95=\(percentile(sorted, 0.95)) p99=\(percentile(sorted, 0.99)) max=\(sorted.last!) prepPerSecond=\(1_000 * Double(iterations) / elapsed) minPrepPerSecond=\(1_000 / sorted.last!) processCPUPercent=\((current.cpu - cpu.cpu) * 100_000 / elapsed) meanCandidates=\(candidates / iterations) maxMarks=\(maxMarks) labelChecksum=\(checksum)")
}
print("baselinePeakRSSBytes=\(baseline.rss) peakRSSBytes=\(usage().rss)")
