import Foundation

public enum SkyCategory: String, CaseIterable, Sendable {
    case solarSystem, star, constellation, deepSky
}

public enum SkyTint: UInt8, CaseIterable, Sendable {
    case neutral, cool, warm, selected
}

public struct SkyObject: Sendable {
    public let id: NavigationID
    public let label: String?
    public let category: SkyCategory
    public let direction: HorizonDirection
    public let magnitude: Double?
    public let tint: SkyTint
    public let body: SolarSystemBody?
    let vector: SIMD3<Double>

    public init?(id: NavigationID, label: String? = nil, category: SkyCategory, direction: HorizonDirection,
                 magnitude: Double? = nil, tint: SkyTint = .neutral, body: SolarSystemBody? = nil) {
        guard let vector = try? DevicePose.localVector(direction),
              magnitude?.isFinite != false, (body != nil) == (category == .solarSystem),
              label.map({ !$0.isEmpty && $0.utf8.count <= 256 && !$0.unicodeScalars.contains {
                  CharacterSet.controlCharacters.contains($0)
              } }) != false else { return nil }
        self.id = id
        self.label = label
        self.category = category
        self.direction = direction
        self.magnitude = magnitude
        self.tint = tint
        self.body = body
        self.vector = vector
    }
}

public struct SkyStroke: Sendable {
    public enum Kind: String, Hashable, Sendable { case horizon, equatorial, constellationLine, constellationBoundary }

    public let kind: Kind
    let samples: [SIMD3<Double>]

    /// Consecutive vertices form short great-circle arcs. Boundaries that follow parallels must
    /// supply vertices sampled along the intended geometry before projection.
    public init(kind: Kind, directions: [HorizonDirection]) throws {
        self.kind = kind
        let vectors = try directions.map(DevicePose.localVector)
        samples = try zip(vectors, vectors.dropFirst()).reduce(into: vectors.prefix(1).map { $0 }) { result, pair in
            let (a, b) = pair
            let cosine = max(-1, min(1, dot(a, b)))
            let angle = acos(cosine)
            guard angle < .pi - 1e-8 else { throw OrientationError.invalidDirection }
            guard angle > 1e-8 else { return }
            let steps = Int(ceil(angle * 90 / .pi))
            let sinAngle = sin(angle)
            for step in 1..<steps {
                let t = Double(step) / Double(steps)
                result.append((sin((1 - t) * angle) * a + sin(t * angle) * b) / sinAngle)
            }
            result.append(b)
        }
    }
}

public struct SkyCatalogSnapshot: Sendable {
    public enum Availability: Equatable, Sendable { case unavailable, licensed(revision: String), synthetic }
    public let availability: Availability
    public let strokes: [SkyStroke]
    let grid: SkySpatialIndex

    public init(availability: Availability, objects: [SkyObject], strokes: [SkyStroke] = []) throws {
        if availability == .unavailable, !objects.isEmpty || !strokes.isEmpty {
            throw AstronomyError.invalidCoordinates
        }
        if case .licensed(let revision) = availability, revision.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AstronomyError.invalidCoordinates
        }
        guard objects.allSatisfy({ $0.category != .solarSystem && !$0.id.value.hasPrefix("solar:") }),
              Set(objects.map(\.id)).count == objects.count,
              strokes.allSatisfy({ $0.kind == .constellationLine || $0.kind == .constellationBoundary })
        else { throw AstronomyError.invalidCoordinates }
        self.availability = availability
        self.strokes = strokes
        grid = SkySpatialIndex(objects)
    }

    private init() {
        availability = .unavailable
        strokes = []
        grid = SkySpatialIndex([])
    }

    public static let unavailable = Self()
}

/// One immutable, observer/time-scoped snapshot. Approved providers can use bounded SQLite
/// reads and prepared catalog astrometry without changing projection or presentation.
public protocol SkyCatalogProvider: Sendable {
    func snapshot(at time: AstronomyTime, observer: ObserverLocation) async throws -> SkyCatalogSnapshot
}

public struct UnavailableSkyCatalog: SkyCatalogProvider {
    public init() {}
    public func snapshot(at time: AstronomyTime, observer: ObserverLocation) async throws -> SkyCatalogSnapshot {
        .unavailable
    }
}

struct SkySpatialIndex: Sendable {
    struct Cell: Sendable {
        let center: SIMD3<Double>
        var objects: [SkyObject]
    }
    let cells: [Cell]

    init(_ objects: [SkyObject]) {
        var buckets = [Int: [SkyObject]]()
        for object in objects {
            let az = object.direction.azimuthDegrees ?? 0
            let column = min(35, Int(az / 10))
            let row = min(17, Int((object.direction.altitudeDegrees + 90) / 10))
            buckets[row * 36 + column, default: []].append(object)
        }
        cells = buckets.keys.sorted().map { key in
            let center = try! HorizonDirection(altitudeDegrees: Double(key / 36 * 10 - 85),
                                               azimuthDegrees: Double(key % 36 * 10 + 5))
            return Cell(center: try! DevicePose.localVector(center), objects: buckets[key]!)
        }
    }

    func threshold(for viewport: SkyViewport) -> Double {
        // Each point is at most 5° of altitude + 5° of azimuth from the cell center.
        cos(min(.pi, viewport.cornerRadius + 10 * .pi / 180 + 1e-10))
    }
}
