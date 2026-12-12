import Foundation
import StarryCore
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

func peakMiB() -> Double {
    var usage = rusage()
    #if canImport(Darwin)
    getrusage(RUSAGE_SELF, &usage)
    return Double(usage.ru_maxrss) / (1024 * 1024)
    #else
    getrusage(Int32(RUSAGE_SELF.rawValue), &usage)
    return Double(usage.ru_maxrss) / 1024
    #endif
}

func milliseconds(_ duration: Duration) -> Double {
    Double(duration.components.seconds) * 1_000 + Double(duration.components.attoseconds) / 1e15
}

let arguments = CommandLine.arguments
guard arguments.count == 5, let samples = Int(arguments[2]), let locales = Int(arguments[3]),
      let stars = Int(arguments[4]), (30...1000).contains(samples), [5, 33, 50].contains(locales), stars > 0 else {
    fatalError("SearchBenchmark <synthetic database> <samples> <5|33|50 locales> <starCount>")
}

let clock = ContinuousClock()
let planned = (0..<17).map { index in
    let tag = "q" + String(Unicode.Scalar(97 + index)!) + "z"
    return LocaleEntry(id: tag, autonym: tag, script: "Latn", direction: .ltr, regions: [],
                       selection: .candidate, resource: .none, review: .missing, aliases: [],
                       cardinal: nil, fallback: [], science: .missing, releaseReady: false)
}
let registry = try LocaleRegistry(entries: LocaleRegistry.standard.entries + (locales == 50 ? planned : []))
let initial = clock.now
let database = try await CatalogDatabase.open(readOnly: URL(fileURLWithPath: arguments[1]), registry: registry)
let opened = clock.now
let first = try CelestialQuery("HIP 1", locale: "en")
_ = try await database.objects(kind: .star, limit: 1)
let fixtureManifest = try JSONDecoder().decode(CatalogManifest.self, from: Data("""
    {"schemaVersion":1,"dataVersion":"fixture","createdUTC":"2026-12-13T00:00:00Z",
     "sources":[{"name":"fixture","origin":"generator","version":"1","license":"test","attribution":"fixture"}],
     "fileSHA256":"\(String(repeating: "0", count: 64))",
     "generatorVersion":"1","objectCounts":{"star":\(stars)},"review":"synthetic","scope":"benchmark","restrictions":[]}
    """.utf8))
let provider = try SQLiteCelestialSearch(database: database, manifest: fixtureManifest)
_ = try await provider.search(first, after: nil, limit: 24)
let ready = clock.now
let sql = try SQLiteCapabilities.probe()
print("SQLite \(sql.version) FTS5=\(sql.fts5) open_ms=\(milliseconds(initial.duration(to: opened))) first_ms=\(milliseconds(opened.duration(to: ready)))")
let startRSS = peakMiB()

func report(_ label: String, data: [Double]) {
    let sorted = data.sorted()
    func p(_ fraction: Double) -> Double { sorted[max(0, Int(ceil(Double(sorted.count) * fraction)) - 1)] }
    print("\(label) p50/p95/p99/max ms: " + [p(0.50), p(0.95), p(0.99), sorted.last!]
        .map { String(format: "%.3f", $0) }.joined(separator: " "))
}

func run(_ label: String, run: (Int) async throws -> Int) async throws {
    var times: [Double] = []
    var returned = 0
    for index in 0..<samples {
        let start = clock.now
        returned += try await run(index)
        times.append(milliseconds(start.duration(to: clock.now)))
    }
    precondition(returned > 0)
    report(label, data: times)
}

func search(_ text: String, category: CelestialCategory = .all, substring: Bool = false,
            after: CelestialOrder? = nil) async throws -> [CelestialHit] {
    try await provider.search(CelestialQuery(text, locale: "en", category: category, allowsSubstring: substring),
                              after: after, limit: 24).hits
}

try await run("exactID") { i in try await search("HIP \((i * 79) % stars + 1)").count }
try await run("prefix") { i in try await search(String(format: "fixture %02d sector %04d", i % 29, (i * 9) % 90)).count }
try await run("substring") { i in try await search(String(format: "ector %06d", (i * 79) % stars + 1), substring: true).count }
try await run("kind") { _ in try await search("", category: .star).count }
let cursor = try await search("", category: .star).last!.order
try await run("page") { _ in try await search("", category: .star, after: cursor).count }

let directory = URL(fileURLWithPath: arguments[1]).deletingLastPathComponent()
let storage = try UserStorage(locations: StorageLocations(support: directory, caches: directory, temporary: directory))
for i in 0..<512 {
    try await storage.setFavorite(NavigationID("synthetic:\(i)")!, label: nil, at: .distantPast)
}
try await run("favorites") { _ in try await storage.favorites().records.count }
await storage.close()

var cancellation: [Double] = []
for _ in 0..<min(samples, 31) {
    let job = Task { try await search("00", substring: true) }
    try await Task.sleep(for: .microseconds(300))
    let start = clock.now
    job.cancel()
    do { _ = try await job.value }
    catch is CancellationError { cancellation.append(milliseconds(start.duration(to: clock.now))) }
    catch StorageError.cancelled { cancellation.append(milliseconds(start.duration(to: clock.now))) }
}
if !cancellation.isEmpty { report("cancellation(\(cancellation.count))", data: cancellation) }
print(String(format: "Peak RSS after first query %.2f MiB, after repetitions %.2f MiB, peak delta %.2f MiB",
             startRSS, peakMiB(), peakMiB() - startRSS))
