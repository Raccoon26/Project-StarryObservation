import CAstronomyEngine
import Foundation

public enum SolarSystemBody: String, CaseIterable, Codable, Sendable {
    case sun, moon, mercury, venus, mars, jupiter, saturn, uranus, neptune, pluto

    var engineBody: astro_body_t {
        switch self {
        case .sun: BODY_SUN
        case .moon: BODY_MOON
        case .mercury: BODY_MERCURY
        case .venus: BODY_VENUS
        case .mars: BODY_MARS
        case .jupiter: BODY_JUPITER
        case .saturn: BODY_SATURN
        case .uranus: BODY_URANUS
        case .neptune: BODY_NEPTUNE
        case .pluto: BODY_PLUTO
        }
    }

    /// Reference equatorial radius in km. This does not include rings or irregular limb features.
    var equatorialRadiusKilometers: Double {
        switch self {
        case .sun: 695_700
        case .moon: 1_737.4
        case .mercury: 2_439.7
        case .venus: 6_051.8
        case .mars: 3_396.2
        case .jupiter: 71_492
        case .saturn: 60_268
        case .uranus: 25_559
        case .neptune: 24_764
        case .pluto: 1_188.3
        }
    }
}

public enum OrbitAvailability: Equatable, Sendable {
    case available, limitedAccuracy, stale, expired, missing, unsupported, calculationFailed
}

/// A future orbital-data record can be assessed without implying an implemented orbit propagator.
public struct OrbitValidity: Equatable, Sendable {
    public let version: String
    public let validFrom: Date
    public let validUntil: Date
    public let reviewAfter: Date

    public init(version: String, validFrom: Date, validUntil: Date, reviewAfter: Date) throws {
        guard !version.isEmpty, validFrom.timeIntervalSince1970.isFinite, validUntil.timeIntervalSince1970.isFinite,
            validFrom < validUntil, validFrom <= reviewAfter, reviewAfter <= validUntil
        else { throw AstronomyError.invalidTime }
        self.version = version
        self.validFrom = validFrom
        self.validUntil = validUntil
        self.reviewAfter = reviewAfter
    }

    public func status(at time: Date) -> OrbitAvailability {
        guard time.timeIntervalSince1970.isFinite else { return .calculationFailed }
        guard validFrom <= time, time < validUntil else { return .expired }
        return time >= reviewAfter ? .stale : .unsupported
    }
}

public enum RefractionModel: String, Sendable {
    case none, standardAtmosphere
}

public struct AstronomyAccuracyMetadata: Equatable, Sendable {
    public static let modelVersion = "Astronomy Engine C 2.1.19 / Starry DEV-05"
    public let usesEstimatedDUT1: Bool
    public let futureLeapScheduleProvisional: Bool
    public let refraction: RefractionModel

    init(time: AstronomyTime, refraction: RefractionModel) {
        usesEstimatedDUT1 = time.earthRotation == .estimatedZeroDUT1
        futureLeapScheduleProvisional = time.leapScheduleProvisional
        self.refraction = refraction
    }
}

public struct ApparentBodyPosition: Equatable, Sendable {
    public let body: SolarSystemBody
    public let time: AstronomyTime
    public let observer: ObserverLocation?
    /// Airless apparent line of sight in the true equator/equinox of date.
    public let equatorOfDate: EquatorialDirection
    /// Same line of sight in the true ecliptic/equinox of date.
    public let eclipticOfDate: LongitudeLatitude
    public let airlessHorizon: HorizonDirection?
    /// Display-only standard refraction. Nil unless separately requested and above the model cutoff.
    public let refractedAltitudeDegrees: Double?
    public let distanceAU: Double
    public let approximateLightTimeSeconds: Double
    public let equatorialAngularDiameterArcseconds: Double
    public let geocentricPhaseAngleDegrees: Double?
    public let geocentricIlluminatedFraction: Double?
    public let accuracy: AstronomyAccuracyMetadata

    /// Geometric elevation information does not convey observing conditions or camera detections.
    public var aboveGeometricHorizon: Bool? { airlessHorizon.map { $0.altitudeDegrees > 0 } }
}

public enum SolarGeometryStatus: Equatable, Sendable {
    case solarTarget, requiresSolarReview, positionOnly
}

public enum OfflineAstronomy {
    // Upstream uses process-global mutable ephemeris caches. Public calls never expose C handles.
    // Threads share the lock only around C operations. Bulk stellar transforms can use their immutable context independently.
    static let engineLock = NSLock()

    public static func greenwichApparentSiderealDegrees(at time: AstronomyTime) -> Double {
        var native = time.engineTime
        return normalizedTurn(Astronomy_SiderealTime(&native) * 15)
    }

    public static func localApparentSiderealDegrees(at time: AstronomyTime, longitudeDegrees: Double) throws -> Double {
        guard longitudeDegrees.isFinite else { throw AstronomyError.invalidLocation }
        return normalizedTurn(greenwichApparentSiderealDegrees(at: time) + normalizedTurn(longitudeDegrees))
    }

    public static func position(of body: SolarSystemBody, at time: AstronomyTime,
                                observer: ObserverLocation? = nil,
                                refraction: RefractionModel = .none) throws -> ApparentBodyPosition {
        try engineLock.withLock { try bodyPosition(body, at: time, observer: observer, refraction: refraction) }
    }

    public static func solarSystem(at time: AstronomyTime, observer: ObserverLocation? = nil,
                                   refraction: RefractionModel = .none) throws -> [ApparentBodyPosition] {
        try engineLock.withLock {
            try SolarSystemBody.allCases.map { body in
                try Task.checkCancellation()
                return try bodyPosition(body, at: time, observer: observer, refraction: refraction)
            }
        }
    }

    public static func solarGeometry(for body: SolarSystemBody, at time: AstronomyTime,
                                     observer: ObserverLocation) throws -> SolarGeometryStatus {
        if body == .sun { return .solarTarget }
        let sun = try position(of: .sun, at: time, observer: observer)
        let target = try position(of: body, at: time, observer: observer)
        return solarGeometry(target: target, sun: sun)
    }

    static func solarGeometry(target: ApparentBodyPosition, sun: ApparentBodyPosition) -> SolarGeometryStatus {
        if target.body == .sun { return .solarTarget }
        return sun.equatorOfDate.separationDegrees(from: target.equatorOfDate) <= 15 ? .requiresSolarReview : .positionOnly
    }

    private static func bodyPosition(_ body: SolarSystemBody, at time: AstronomyTime, observer: ObserverLocation?,
                                     refraction: RefractionModel) throws -> ApparentBodyPosition {
        var native = time.engineTime
        let eqj: astro_vector_t
        let equatorial: astro_equatorial_t
        if let observer {
            equatorial = Astronomy_Equator(body.engineBody, &native, observer.engineObserver, EQUATOR_OF_DATE, ABERRATION)
            // Transform the same topocentric ray, including parallax, back to J2000 for the ecliptic conversion.
            try checkedAstronomy(equatorial.status)
            eqj = Astronomy_RotateVector(Astronomy_Rotation_EQD_EQJ(&native), equatorial.vec)
        } else {
            eqj = Astronomy_GeoVector(body.engineBody, native, ABERRATION)
            try checkedAstronomy(eqj.status)
            let eqd = Astronomy_RotateVector(Astronomy_Rotation_EQJ_EQD(&native), eqj)
            equatorial = Astronomy_EquatorFromVector(eqd)
            try checkedAstronomy(equatorial.status)
        }
        let ecliptic = Astronomy_Ecliptic(eqj)
        try checkedAstronomy(ecliptic.status)
        let direction = try EquatorialDirection(rightAscensionDegrees: equatorial.ra * 15,
                                                 declinationDegrees: equatorial.dec)
        let horizon = try observer.map { location in
            try CoordinateTransformer.horizon(direction, latitudeDegrees: location.latitudeDegrees,
                localApparentSiderealDegrees: Astronomy_SiderealTime(&native) * 15 + location.longitudeDegrees)
        }
        let displayAltitude: Double?
        if refraction == .standardAtmosphere, let altitude = horizon?.altitudeDegrees, altitude >= -1 {
            displayAltitude = min(90, altitude + Astronomy_Refraction(REFRACTION_NORMAL, altitude))
        } else {
            displayAltitude = nil
        }
        guard equatorial.dist.isFinite, equatorial.dist > 0 else { throw AstronomyError.invalidCoordinates }
        let illumination = body == .sun ? nil : Astronomy_Illumination(body.engineBody, native)
        if let illumination { try checkedAstronomy(illumination.status) }
        let angularRadius = asin(body.equatorialRadiusKilometers / (149_597_870.7 * equatorial.dist))
        return ApparentBodyPosition(body: body, time: time, observer: observer, equatorOfDate: direction,
            eclipticOfDate: try LongitudeLatitude(longitudeDegrees: ecliptic.elon, latitudeDegrees: ecliptic.elat),
            airlessHorizon: horizon, refractedAltitudeDegrees: displayAltitude, distanceAU: equatorial.dist,
            approximateLightTimeSeconds: equatorial.dist / C_AUDAY * 86_400,
            equatorialAngularDiameterArcseconds: 2 * angularRadius / radians * 3600,
            geocentricPhaseAngleDegrees: illumination?.phase_angle,
            geocentricIlluminatedFraction: illumination?.phase_fraction,
            accuracy: AstronomyAccuracyMetadata(time: time, refraction: displayAltitude == nil ? .none : refraction))
    }
}
