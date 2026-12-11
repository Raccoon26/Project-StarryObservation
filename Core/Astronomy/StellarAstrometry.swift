import CAstronomyEngine
import Foundation

public struct ProperMotion: Equatable, Sendable {
    public enum RightAscensionConvention: Sendable { case tangentPlaneCosDeclination, coordinateRate }
    public let raMasPerYear: Double
    public let decMasPerYear: Double
    public let convention: RightAscensionConvention

    public init(raMasPerYear: Double, decMasPerYear: Double, convention: RightAscensionConvention) throws {
        guard raMasPerYear.isFinite, decMasPerYear.isFinite else { throw AstronomyError.invalidCoordinates }
        self.raMasPerYear = raMasPerYear
        self.decMasPerYear = decMasPerYear
        self.convention = convention
    }
}

public struct StellarAstrometry: Equatable, Sendable {
    public let id: NavigationID
    public let icrs: EquatorialDirection
    /// Julian epoch in TT (365.25 days per year), independent of the ICRS frame.
    public let epochJulianYearTT: Double
    public let properMotion: ProperMotion?
    public let parallaxMas: Double?
    public let parallaxUncertaintyMas: Double?
    public let distanceParsecs: Double?
    public let radialVelocityKilometersPerSecond: Double?
    public let provenance: String

    public init(id: NavigationID, icrs: EquatorialDirection, epochJulianYearTT: Double,
                properMotion: ProperMotion? = nil, parallaxMas: Double? = nil,
                parallaxUncertaintyMas: Double? = nil, distanceParsecs: Double? = nil,
                radialVelocityKilometersPerSecond: Double? = nil, provenance: String) throws {
        guard (1800...2200).contains(epochJulianYearTT),
              parallaxMas?.isFinite ?? true,
              parallaxUncertaintyMas.map({ $0.isFinite && $0 > 0 }) ?? true,
              distanceParsecs.map({ $0.isFinite && $0 > 0 }) ?? true,
              radialVelocityKilometersPerSecond.map({ abs($0) < 299_792.458 }) ?? true,
              !provenance.isEmpty else { throw AstronomyError.invalidCoordinates }
        self.id = id
        self.icrs = icrs
        self.epochJulianYearTT = epochJulianYearTT
        self.properMotion = properMotion
        self.parallaxMas = parallaxMas
        self.parallaxUncertaintyMas = parallaxUncertaintyMas
        self.distanceParsecs = distanceParsecs
        self.radialVelocityKilometersPerSecond = radialVelocityKilometersPerSecond
        self.provenance = provenance
    }

    var reliableDistanceAU: Double? {
        if let distanceParsecs { return distanceParsecs * 206_264.80624709636 }
        guard let parallaxMas, let uncertainty = parallaxUncertaintyMas,
              parallaxMas > 0, parallaxMas / uncertainty >= 5 else { return nil }
        return 206_264_806.24709636 / parallaxMas
    }
}

public struct ApparentStellarPosition: Equatable, Sendable {
    public let id: NavigationID
    public let time: AstronomyTime
    public let observer: ObserverLocation?
    /// Airless apparent equator/equinox of date.
    public let equatorOfDate: EquatorialDirection
    public let airlessHorizon: HorizonDirection?
    public let properMotionApplied: Bool
    public let parallaxApplied: Bool
    public let radialMotionApplied: Bool
    public let provenance: String
}

/// Reusable values for one exact time, observer and model version. A changed input creates a new context.
/// This immutable value owns no shared cache and can be passed to structured background workers.
public struct StellarObservation: Sendable {
    public let time: AstronomyTime
    public let observer: ObserverLocation?
    private let basisX: SIMD3<Double>
    private let basisY: SIMD3<Double>
    private let basisZ: SIMD3<Double>
    private let observerBarycentricAU: SIMD3<Double>
    private let observerVelocityOverC: SIMD3<Double>
    private let siderealDegrees: Double
    private let epochJulianYear: Double

    public init(time: AstronomyTime, observer: ObserverLocation? = nil) throws {
        self.time = time
        self.observer = observer
        var native = time.engineTime
        let earth = OfflineAstronomy.engineLock.withLock { Astronomy_BaryState(BODY_EARTH, native) }
        try checkedAstronomy(earth.status)
        var position = SIMD3(earth.x, earth.y, earth.z)
        var velocity = SIMD3(earth.vx, earth.vy, earth.vz)
        if let observer {
            let site = Astronomy_ObserverState(&native, observer.engineObserver, EQUATOR_J2000)
            try checkedAstronomy(site.status)
            position += SIMD3(site.x, site.y, site.z)
            velocity += SIMD3(site.vx, site.vy, site.vz)
        }
        observerBarycentricAU = position
        observerVelocityOverC = velocity / C_AUDAY
        let rotation = Astronomy_Rotation_EQJ_EQD(&native)
        try checkedAstronomy(rotation.status)
        func rotated(_ input: SIMD3<Double>) -> SIMD3<Double> {
            let vector = Astronomy_RotateVector(rotation, engineVector(input, at: native))
            return SIMD3(vector.x, vector.y, vector.z)
        }
        basisX = rotated(SIMD3(1, 0, 0))
        basisY = rotated(SIMD3(0, 1, 0))
        basisZ = rotated(SIMD3(0, 0, 1))
        siderealDegrees = Astronomy_SiderealTime(&native) * 15 + (observer?.longitudeDegrees ?? 0)
        epochJulianYear = 2000 + (time.ttJulianDate - 2_451_545) / 365.25
    }

    public func position(of star: StellarAstrometry) throws -> ApparentStellarPosition {
        let ra = star.icrs.rightAscensionDegrees * radians
        let dec = star.icrs.declinationDegrees * radians
        let bary = star.icrs.vector
        let elapsed = epochJulianYear - star.epochJulianYearTT
        let masToRadians = radians / 3_600_000
        var rate = SIMD3<Double>.zero
        if let motion = star.properMotion {
            let east = SIMD3(-sin(ra), cos(ra), 0)
            let north = SIMD3(-cos(ra) * sin(dec), -sin(ra) * sin(dec), cos(dec))
            let eastRate = motion.convention == .coordinateRate ? motion.raMasPerYear * cos(dec) : motion.raMasPerYear
            rate = (east * eastRate + north * motion.decMasPerYear) * masToRadians
        }
        let lineOfSight: SIMD3<Double>
        let distance = star.reliableDistanceAU
        if let distance {
            let radialAUPerYear = (star.radialVelocityKilometersPerSecond ?? 0) * (31_557_600 / 149_597_870.7)
            lineOfSight = bary * distance + (rate * distance + bary * radialAUPerYear) * elapsed - observerBarycentricAU
        } else {
            lineOfSight = bary + rate * elapsed
        }
        let length = norm(lineOfSight)
        guard length.isFinite, length > 0 else { throw AstronomyError.invalidCoordinates }
        let ray = lineOfSight / length
        let beta = observerVelocityOverC
        let projection = dot(ray, beta)
        let inverseGamma = sqrt(1 - dot(beta, beta))
        let apparent = (ray * inverseGamma + beta * (1 + projection / (1 + inverseGamma))) / (1 + projection)
        let dateFrame = basisX * apparent.x + basisY * apparent.y + basisZ * apparent.z
        let equatorial = try EquatorialDirection(rightAscensionDegrees: atan2(dateFrame.y, dateFrame.x) / radians,
            declinationDegrees: atan2(dateFrame.z, hypot(dateFrame.x, dateFrame.y)) / radians)
        let horizon = try observer.map {
            try CoordinateTransformer.horizon(equatorial, latitudeDegrees: $0.latitudeDegrees,
                                              localApparentSiderealDegrees: siderealDegrees)
        }
        return ApparentStellarPosition(id: star.id, time: time, observer: observer, equatorOfDate: equatorial,
            airlessHorizon: horizon, properMotionApplied: star.properMotion != nil, parallaxApplied: distance != nil,
            radialMotionApplied: distance != nil && star.radialVelocityKilometersPerSecond != nil, provenance: star.provenance)
    }

    public func forEachPosition<S: Sequence>(in stars: S,
                                              _ use: (ApparentStellarPosition) throws -> Void) throws
    where S.Element == StellarAstrometry {
        for (index, star) in stars.enumerated() {
            if index.isMultiple(of: 256) { try Task.checkCancellation() }
            try use(position(of: star))
        }
        try Task.checkCancellation()
    }
}
