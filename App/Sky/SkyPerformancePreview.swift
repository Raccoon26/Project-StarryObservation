#if DEBUG
import Darwin
import StarryCore
import SwiftUI

/// Isolated simulator diagnostic. It never reads sensors, the user's location, or a catalog file.
struct SkyPerformancePreview: View {
    let count: Int
    @State private var frame: SkyFrame?
    @State private var sequence = 0
    @State private var report = ""
    @State private var recorder = SkyPerformanceRecorder()
    @State private var worker = SkyPerformanceWorker()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("DEV07 synthetic sky").font(.headline)
            SkyCanvas(frame: frame, selected: nil, labelSize: 12)
                .environment(\.skyDrawProbe, SkyDrawProbe(sequence: sequence, finish: recorder.record))
                .frame(width: 350, height: 325)
                .clipped()
            Text(verbatim: report)
                .font(.system(.caption, design: .monospaced))
                .accessibilityIdentifier("sky.performance")
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { await sample() }
    }

    private func sample() async {
        do {
            let scene = try await worker.prepare(count: count)
            var options = SkyPreferences()
            options.categories.remove(.solarSystem)
            options.magnitudeLimit = 9
            let clock = ContinuousClock()
            let start = clock.now
            let usage = recorder.usage()
            for tick in 1...180 {
                try Task.checkCancellation()
                recorder.input(tick)
                let pose = try ManualOrientation(azimuthDegrees: Double(tick) * 1.5, altitudeDegrees: 15).pose
                let fov = tick < 60 ? 100.0 : tick < 120 ? 65.0 : 100.0
                guard let viewport = SkyViewport(width: 350, height: 325, fieldOfView: fov,
                    kind: .stereographic, pose: pose) else { break }
                frame = try await worker.frame(scene: scene, viewport: viewport, options: options)
                sequence = tick
                try await clock.sleep(until: start.advanced(by: .seconds(Double(tick) / 60)))
            }
            try await Task.sleep(for: .milliseconds(100))
            report = recorder.report(count: count, before: usage)
            print(report)
            fflush(nil)
        } catch {
            guard !Task.isCancelled else { return }
            report = "DEV07 PERFORMANCE FAILED: " + String(describing: error)
            print(report)
            fflush(nil)
        }
    }
}

@MainActor
private final class SkyPerformanceRecorder {
    private var inputs = [Int: TimeInterval]()
    private var timings = [(id: Int, latency: Double, draw: TimeInterval)]()
    private var previous = 0

    func input(_ sequence: Int) { inputs[sequence] = ProcessInfo.processInfo.systemUptime }

    func record(_ sequence: Int) {
        guard sequence > previous, let input = inputs[sequence] else { return }
        let now = ProcessInfo.processInfo.systemUptime
        timings.append((sequence, (now - input) * 1_000, now))
        previous = sequence
    }

    func usage() -> (cpu: Double, rss: Int64) {
        var entry = rusage()
        getrusage(RUSAGE_SELF, &entry)
        let cpu = Double(entry.ru_utime.tv_sec + entry.ru_stime.tv_sec) +
            Double(entry.ru_utime.tv_usec + entry.ru_stime.tv_usec) / 1_000_000
        return (cpu, Int64(entry.ru_maxrss))
    }

    func report(count: Int, before: (cpu: Double, rss: Int64)) -> String {
        let intervals = zip(timings, timings.dropFirst()).map { ($1.draw - $0.draw) * 1_000 }.sorted()
        guard let worst = intervals.last, let first = timings.first, let end = timings.last else {
            return "DEV07 PERFORMANCE FAILED: insufficient draw callbacks"
        }
        let latency = timings.map(\.latency).sorted()
        let wallSeconds = end.draw - first.draw
        let after = usage()
        func percentile(_ list: [Double], _ fraction: Double) -> Double {
            list[max(0, Int(ceil(Double(list.count) * fraction)) - 1)]
        }
        func metric(_ name: String, _ number: Double) -> String { name + "=" + String(format: "%.2f", number) }
        return ["DEV07 PERFORMANCE", "objects=\(count)", "draws=\(timings.count)/180",
                metric("intervalP50ms", percentile(intervals, 0.5)), metric("intervalP95ms", percentile(intervals, 0.95)),
                metric("intervalP99ms", percentile(intervals, 0.99)), metric("maxIntervalMs", worst),
                metric("meanDrawFPS", Double(intervals.count) / wallSeconds), metric("minDrawFPS", 1_000 / worst),
                metric("firstInputToDrawMs", first.latency), metric("inputToDrawP95ms", percentile(latency, 0.95)),
                metric("appCPUPercent", (after.cpu - before.cpu) * 100 / (wallSeconds + 0.1)),
                "peakRSSBytes=\(after.rss)"].joined(separator: " ")
    }
}

private actor SkyPerformanceWorker {
    func prepare(count: Int) throws -> SkyScene {
        let objects = try (0..<count).map { index -> SkyObject in
            let z = (2 * (Double(index) + 0.5) / Double(count)) - 1
            let az = (Double(index) * 137.50776405003785).truncatingRemainder(dividingBy: 360)
            return SkyObject(id: NavigationID("fixture:\(index)")!, label: index % 211 == 0 ? "Fixture \(index)" : nil,
                category: index % 10 == 0 ? .deepSky : .star,
                direction: try HorizonDirection(altitudeDegrees: asin(z) * 180 / .pi, azimuthDegrees: az),
                magnitude: Double((index * 391) % 1_400) / 100 - 1, tint: SkyTint.allCases[index % 3])!
        }
        let catalog = try SkyCatalogSnapshot(availability: .synthetic, objects: objects)
        let time = try AstronomyTime.utc(year: 2025, month: 1, day: 15)
        let observer = try ObserverLocation(latitudeDegrees: 0, longitudeDegrees: 0, source: .fixture)
        return try SkyScene(time: time, observer: observer, catalog: catalog)
    }

    func frame(scene: SkyScene, viewport: SkyViewport, options: SkyPreferences) throws -> SkyFrame {
        try SkyRenderer.frame(scene: scene, viewport: viewport, options: options)
    }
}

struct SkyDrawProbe: Sendable {
    let sequence: Int
    let finish: @MainActor @Sendable (Int) -> Void
}

private struct SkyDrawProbeKey: EnvironmentKey {
    static let defaultValue: SkyDrawProbe? = nil
}

extension EnvironmentValues {
    var skyDrawProbe: SkyDrawProbe? {
        get { self[SkyDrawProbeKey.self] }
        set { self[SkyDrawProbeKey.self] = newValue }
    }
}
#endif
