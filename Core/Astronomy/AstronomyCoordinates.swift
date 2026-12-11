import CAstronomyEngine
import Foundation

public struct ObserverLocation: Equatable, Sendable {
    public enum Source: String, Sendable { case manual, fixture, device }
    public let latitudeDegrees: Double
    /// Geodetic longitude east of Greenwich in [−180, 180).
    public let longitudeDegrees: Double
    /// Metres above the reference ellipsoid. Surveyed sea-level heights need explicit conversion.
    public let ellipsoidalHeightMeters: Double
    public let source: Source
    public let horizontalAccuracyMeters: Double?
    public let measuredAt: Date?

    public init(latitudeDegrees: Double, longitudeDegrees: Double, ellipsoidalHeightMeters: Double = 0,
                source: Source = .manual, horizontalAccuracyMeters: Double? = nil, measuredAt: Date? = nil) throws {
        guard (-90...90).contains(latitudeDegrees), longitudeDegrees.isFinite,
              (-500...100_000).contains(ellipsoidalHeightMeters),
              horizontalAccuracyMeters.map({ $0.isFinite && $0 >= 0 }) ?? true,
              measuredAt.map({ $0.timeIntervalSince1970.isFinite }) ?? true else { throw AstronomyError.invalidLocation }
        self.latitudeDegrees = latitudeDegrees
        self.longitudeDegrees = Self.signedLongitude(longitudeDegrees)
        self.ellipsoidalHeightMeters = ellipsoidalHeightMeters
        self.source = source
        self.horizontalAccuracyMeters = horizontalAccuracyMeters
        self.measuredAt = measuredAt
    }

    private static func signedLongitude(_ degrees: Double) -> Double {
        let angle = normalizedTurn(degrees)
        return angle >= 180 ? angle - 360 : angle
    }

    var engineObserver: astro_observer_t {
        Astronomy_MakeObserver(latitudeDegrees, longitudeDegrees, ellipsoidalHeightMeters)
    }
}

public struct ObservationContext: Equatable, Sendable {
    public let time: AstronomyTime
    public let observer: ObserverLocation
    public let displayTimeZone: TimeZone

    public init(time: AstronomyTime, observer: ObserverLocation, displayTimeZone: TimeZone) {
        self.time = time
        self.observer = observer
        self.displayTimeZone = displayTimeZone
    }
}

public struct EquatorialDirection: Equatable, Sendable {
    public let rightAscensionDegrees: Double
    public let declinationDegrees: Double

    public init(rightAscensionDegrees: Double, declinationDegrees: Double) throws {
        guard rightAscensionDegrees.isFinite, (-90...90).contains(declinationDegrees)
        else { throw AstronomyError.invalidCoordinates }
        self.rightAscensionDegrees = normalizedTurn(rightAscensionDegrees)
        self.declinationDegrees = declinationDegrees
    }

    public var rightAscensionHours: Double { rightAscensionDegrees / 15 }

    public func separationDegrees(from other: Self) -> Double {
        sphericalSeparation(vector, other.vector)
    }

    var vector: SIMD3<Double> { sphericalVector(rightAscensionDegrees, declinationDegrees) }
}

public struct HorizonDirection: Equatable, Sendable {
    public let altitudeDegrees: Double
    /// Clockwise from true north. Nil at zenith, nadir and exact geographic poles.
    public let azimuthDegrees: Double?

    public init(altitudeDegrees: Double, azimuthDegrees: Double?) throws {
        guard (-90...90).contains(altitudeDegrees) else { throw AstronomyError.invalidCoordinates }
        guard azimuthDegrees?.isFinite ?? true,
              abs(altitudeDegrees) != 90 || azimuthDegrees == nil else { throw AstronomyError.invalidCoordinates }
        self.altitudeDegrees = altitudeDegrees
        self.azimuthDegrees = azimuthDegrees.map(normalizedTurn)
    }

    public func separationDegrees(from other: Self) -> Double? {
        guard azimuthDegrees != nil || abs(altitudeDegrees) == 90,
              other.azimuthDegrees != nil || abs(other.altitudeDegrees) == 90 else { return nil }
        return sphericalSeparation(sphericalVector(azimuthDegrees ?? 0, altitudeDegrees),
                                   sphericalVector(other.azimuthDegrees ?? 0, other.altitudeDegrees))
    }
}

public struct LongitudeLatitude: Equatable, Sendable {
    public let longitudeDegrees: Double
    public let latitudeDegrees: Double

    public init(longitudeDegrees: Double, latitudeDegrees: Double) throws {
        let angular = try EquatorialDirection(rightAscensionDegrees: longitudeDegrees, declinationDegrees: latitudeDegrees)
        self.longitudeDegrees = angular.rightAscensionDegrees
        self.latitudeDegrees = angular.declinationDegrees
    }
}

public enum CoordinateTransformer {
    /// Geometric horizon of a direction already expressed in the equator/equinox of date.
    public static func horizon(_ direction: EquatorialDirection, latitudeDegrees: Double,
                               localApparentSiderealDegrees: Double) throws -> HorizonDirection {
        guard let horizontal = HorizontalCoordinates.geometric(rightAscension: direction.rightAscensionDegrees * radians,
            declination: direction.declinationDegrees * radians, latitude: latitudeDegrees * radians,
            localSiderealTime: localApparentSiderealDegrees * radians) else { throw AstronomyError.invalidCoordinates }
        let altitude = horizontal.altitude / radians
        let azimuth = abs(latitudeDegrees) == 90 || abs(altitude) == 90 ? nil : horizontal.azimuth.map { $0 / radians }
        return try HorizonDirection(altitudeDegrees: altitude, azimuthDegrees: azimuth)
    }

    public static func equatorial(_ direction: HorizonDirection, latitudeDegrees: Double,
                                  localApparentSiderealDegrees: Double) throws -> EquatorialDirection {
        guard (-90...90).contains(latitudeDegrees), localApparentSiderealDegrees.isFinite,
              direction.azimuthDegrees != nil || abs(direction.altitudeDegrees) == 90
        else { throw AstronomyError.invalidCoordinates }
        let latitude = latitudeDegrees * radians
        let enu = sphericalVector(direction.azimuthDegrees ?? 0, direction.altitudeDegrees)
        let x = -enu.x * sin(latitude) + enu.z * cos(latitude)
        let y = -enu.y
        let z = enu.x * cos(latitude) + enu.z * sin(latitude)
        guard hypot(x, y) > 8 * Double.ulpOfOne else { throw AstronomyError.invalidCoordinates }
        return try EquatorialDirection(rightAscensionDegrees: localApparentSiderealDegrees - atan2(y, x) / radians,
                                       declinationDegrees: atan2(z, hypot(x, y)) / radians)
    }

    public static func eclipticJ2000(fromICRS direction: EquatorialDirection) throws -> LongitudeLatitude {
        try sphere(direction, rotation: Astronomy_Rotation_EQJ_ECL())
    }

    public static func galactic(fromICRS direction: EquatorialDirection) throws -> LongitudeLatitude {
        let vector = direction.vector
        let rotated = SIMD3(dot(galacticX, vector), dot(galacticY, vector), dot(galacticZ, vector))
        return try LongitudeLatitude(longitudeDegrees: atan2(rotated.y, rotated.x) / radians,
                                     latitudeDegrees: atan2(rotated.z, hypot(rotated.x, rotated.y)) / radians)
    }

    public static func icrs(fromGalactic direction: LongitudeLatitude) throws -> EquatorialDirection {
        let vector = sphericalVector(direction.longitudeDegrees, direction.latitudeDegrees)
        let rotated = galacticX * vector.x + galacticY * vector.y + galacticZ * vector.z
        return try EquatorialDirection(rightAscensionDegrees: atan2(rotated.y, rotated.x) / radians,
                                       declinationDegrees: atan2(rotated.z, hypot(rotated.x, rotated.y)) / radians)
    }

    // ICRS / Galactic System II orientation adopted for Hipparcos and IAU SOFA icrs2g.
    private static let galacticX = SIMD3(-0.0548755604162154, -0.8734370902348850, -0.4838350155487132)
    private static let galacticY = SIMD3(0.4941094278755837, -0.4448296299600112, 0.7469822444972189)
    private static let galacticZ = SIMD3(-0.8676661490190047, -0.1980763734312015, 0.4559837761750669)

    public static func icrs(fromEclipticJ2000 direction: LongitudeLatitude) throws -> EquatorialDirection {
        try equatorial(direction, rotation: Astronomy_Rotation_ECL_EQJ())
    }

    private static func sphere(_ direction: EquatorialDirection, rotation: astro_rotation_t) throws -> LongitudeLatitude {
        let vector = engineVector(direction.vector, at: Astronomy_TimeFromDays(0))
        let result = Astronomy_SphereFromVector(Astronomy_RotateVector(rotation, vector))
        try checkedAstronomy(result.status)
        return try LongitudeLatitude(longitudeDegrees: result.lon, latitudeDegrees: result.lat)
    }

    private static func equatorial(_ direction: LongitudeLatitude, rotation: astro_rotation_t) throws -> EquatorialDirection {
        let vector = engineVector(sphericalVector(direction.longitudeDegrees, direction.latitudeDegrees),
                                  at: Astronomy_TimeFromDays(0))
        let result = Astronomy_EquatorFromVector(Astronomy_RotateVector(rotation, vector))
        try checkedAstronomy(result.status)
        return try EquatorialDirection(rightAscensionDegrees: result.ra * 15, declinationDegrees: result.dec)
    }
}

let radians = Double.pi / 180

func normalizedTurn(_ value: Double) -> Double {
    let remainder = value.truncatingRemainder(dividingBy: 360)
    let wrapped = remainder < 0 ? remainder + 360 : remainder
    return wrapped == 360 || wrapped == 0 ? 0 : wrapped
}

func sphericalVector(_ longitude: Double, _ latitude: Double) -> SIMD3<Double> {
    let l = longitude * radians
    let b = latitude * radians
    if abs(latitude) == 90 { return SIMD3(0, 0, latitude > 0 ? 1 : -1) }
    return SIMD3(cos(b) * cos(l), cos(b) * sin(l), sin(b))
}

func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
    a.x * b.x + a.y * b.y + a.z * b.z
}

func norm(_ v: SIMD3<Double>) -> Double { hypot(hypot(v.x, v.y), v.z) }

func sphericalSeparation(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
    let cross = SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    return atan2(norm(cross), dot(a, b)) / radians
}

func engineVector(_ vector: SIMD3<Double>, at time: astro_time_t) -> astro_vector_t {
    astro_vector_t(status: ASTRO_SUCCESS, x: vector.x, y: vector.y, z: vector.z, t: time)
}

func checkedAstronomy(_ status: astro_status_t) throws {
    guard status == ASTRO_SUCCESS else { throw AstronomyError.calculationFailed(Int(status.rawValue)) }
}
