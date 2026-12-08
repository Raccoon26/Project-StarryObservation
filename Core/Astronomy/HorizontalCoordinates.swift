import Foundation

public struct HorizontalCoordinates: Equatable, Sendable {
    /// Geometric altitude in radians. No atmospheric refraction is included.
    public let altitude: Double
    /// Radians clockwise from true north. Nil at the zenith and nadir.
    public let azimuth: Double?

    /// The caller supplies apparent topocentric coordinates in a consistent
    /// equinox of date and the matching local apparent sidereal time.
    public static func geometric(
        rightAscension: Double, declination: Double,
        latitude: Double, localSiderealTime: Double
    ) -> Self? {
        guard rightAscension.isFinite, localSiderealTime.isFinite,
              abs(declination) <= .pi / 2, abs(latitude) <= .pi / 2 else { return nil }
        let turn = 2 * Double.pi
        let hourAngle = localSiderealTime.truncatingRemainder(dividingBy: turn) -
            rightAscension.truncatingRemainder(dividingBy: turn)
        let east = -cos(declination) * sin(hourAngle)
        let north = sin(declination) * cos(latitude) - cos(declination) * cos(hourAngle) * sin(latitude)
        let up = sin(declination) * sin(latitude) + cos(declination) * cos(hourAngle) * cos(latitude)
        let horizontal = hypot(east, north)
        let altitude = atan2(up, horizontal)
        guard horizontal > 8 * Double.ulpOfOne else { return Self(altitude: altitude, azimuth: nil) }
        let heading = atan2(east, north)
        let azimuth = heading < 0 ? heading + turn : heading
        return Self(altitude: altitude, azimuth: azimuth == turn ? 0 : azimuth)
    }
}
