import Foundation

public enum SearchHorizon: Equatable, Sendable {
    case above, below, onHorizon, locationRequired, modelOutOfRange, stale, unavailable
}

public struct SearchObservation: Equatable, Sendable {
    public enum Conditions: Equatable, Sendable { case unknown }
    public let horizon: SearchHorizon
    public let solarSafety: SolarGeometryStatus?
    public let conditions: Conditions = .unknown
}

/// Caches one observing instant and at most the ten supported body positions. Coordinates
/// never depend on the app language, or on the physical orientation of the display.
public actor SearchObservationService {
    private struct Context: Equatable {
        let instant: Date
        let observer: ObserverLocation
    }

    private var context: Context?
    private var positions = [SolarSystemBody: ApparentBodyPosition]()

    public init() {}

    public func observations(for bodies: Set<SolarSystemBody>, observer: ObserverLocation?, at instant: Date,
                             now: Date = Date()) throws -> [SolarSystemBody: SearchObservation] {
        guard let observer else { return Self.status(.locationRequired, for: bodies) }
        if let fix = observer.measuredAt, !(-1...300).contains(now.timeIntervalSince(fix)) {
            return Self.status(.stale, for: bodies)
        }
        guard let time = try? AstronomyTime(instant) else { return Self.status(.modelOutOfRange, for: bodies) }
        let requested = Context(instant: instant, observer: observer)
        if context != requested {
            context = requested
            positions.removeAll(keepingCapacity: true)
        }
        guard !bodies.isEmpty else { return [:] }
        for body in bodies.union([.sun]) where positions[body] == nil {
            try Task.checkCancellation()
            positions[body] = try? OfflineAstronomy.position(of: body, at: time, observer: observer)
        }
        return Dictionary(uniqueKeysWithValues: bodies.map { body in
            let position = positions[body]
            let horizon: SearchHorizon
            if let altitude = position?.airlessHorizon?.altitudeDegrees {
                horizon = altitude > 0 ? .above : altitude < 0 ? .below : .onHorizon
            } else {
                horizon = .unavailable
            }
            let safety = position.flatMap { target in positions[.sun].map {
                OfflineAstronomy.solarGeometry(target: target, sun: $0)
            } }
            return (body, SearchObservation(horizon: horizon,
                                            solarSafety: body == .sun ? .solarTarget : safety))
        })
    }

    private static func status(_ status: SearchHorizon, for bodies: Set<SolarSystemBody>) -> [SolarSystemBody: SearchObservation] {
        Dictionary(uniqueKeysWithValues: bodies.map {
            ($0, SearchObservation(horizon: status, solarSafety: $0 == .sun ? .solarTarget : nil))
        })
    }
}
