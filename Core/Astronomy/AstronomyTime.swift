import CAstronomyEngine
import Foundation

public enum AstronomyError: Error, Equatable, Sendable {
    case invalidTime, leapSecondNotRepresentable, outsideModelRange
    case invalidLocation, invalidCoordinates, invalidSearchInterval, missingCatalogData
    case unsupportedFrame, unsupportedTarget, calculationFailed(Int)
}

/// A physical instant with separate Earth rotation and atomic time corrections.
/// Dates use Foundation's UTC/POSIX representation and cannot represent the leap-second label 23:59:60.
public struct AstronomyTime: Equatable, Sendable {
    public enum EarthRotation: Equatable, Sendable {
        case estimatedZeroDUT1
        case suppliedDUT1(seconds: Double)

        var seconds: Double {
            switch self {
            case .estimatedZeroDUT1: 0
            case .suppliedDUT1(let seconds): seconds
            }
        }
    }

    public static let start = Date(timeIntervalSince1970: 915_148_800) // 1999-01-01 UTC
    public static let end = Date(timeIntervalSince1970: 2_556_144_000) // 2051-01-01 UTC, exclusive
    private static let day = 86_400.0
    private static let j2000UTC = 946_728_000.0
    private static let bulletinBoundary = Date(timeIntervalSince1970: 1_798_761_600) // 2027-01-01 UTC

    public let instant: Date
    public let earthRotation: EarthRotation
    public let taiMinusUTCSeconds: Int
    public let leapScheduleProvisional: Bool

    public init(_ instant: Date, earthRotation: EarthRotation = .estimatedZeroDUT1) throws {
        guard instant.timeIntervalSince1970.isFinite, earthRotation.seconds.isFinite,
              abs(earthRotation.seconds) <= 1 else { throw AstronomyError.invalidTime }
        guard Self.start <= instant, instant < Self.end else { throw AstronomyError.outsideModelRange }
        self.instant = instant
        self.earthRotation = earthRotation
        let second = instant.timeIntervalSince1970
        taiMinusUTCSeconds = Self.leapOffsets.last(where: { second >= $0.0 })?.1 ?? 32
        leapScheduleProvisional = instant >= Self.bulletinBoundary
    }

    public static func utc(year: Int, month: Int, day: Int, hour: Int = 0, minute: Int = 0,
                           second: Int = 0) throws -> Self {
        guard (1999...2050).contains(year) else { throw AstronomyError.outsideModelRange }
        guard second != 60 else { throw AstronomyError.leapSecondNotRepresentable }
        guard (1...12).contains(month), (1...31).contains(day), (0...23).contains(hour),
              (0...59).contains(minute), (0...59).contains(second) else { throw AstronomyError.invalidTime }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        guard let stamp = calendar.date(from: components),
              calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: stamp) == components else {
            throw AstronomyError.invalidTime
        }
        return try Self(stamp)
    }

    /// Half-open civil day with the calendar's actual duration across DST or date-line changes.
    public static func civilDay(containing instant: Date, in zone: TimeZone) throws -> DateInterval {
        guard instant.timeIntervalSince1970.isFinite else { throw AstronomyError.invalidTime }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let day = calendar.dateInterval(of: .day, for: instant) else { throw AstronomyError.invalidTime }
        return day
    }

    public var deltaTSeconds: Double { Double(taiMinusUTCSeconds) + 32.184 - earthRotation.seconds }
    public var utcJulianDate: Double { 2_451_545 + utcDays }
    public var utcModifiedJulianDate: Double { 51_544.5 + utcDays }
    public var ut1JulianDate: Double { 2_451_545 + utDays }
    public var ttJulianDate: Double { 2_451_545 + ttDays }

    /// Leading periodic terms in the geocentric TDB−TT approximation, for reporting only.
    public var approximateTDBMinusTTSeconds: Double {
        let g = (357.53 + 0.9856003 * ttDays) * .pi / 180
        return 0.001658 * sin(g) + 0.000014 * sin(2 * g)
    }

    public var approximateTDBJulianDate: Double { ttJulianDate + approximateTDBMinusTTSeconds / Self.day }

    private var utcDays: Double { (instant.timeIntervalSince1970 - Self.j2000UTC) / Self.day }
    private var utDays: Double { utcDays + earthRotation.seconds / Self.day }
    private var ttDays: Double { utcDays + (Double(taiMinusUTCSeconds) + 32.184) / Self.day }

    var engineTime: astro_time_t {
        var time = Astronomy_TimeFromDays(utDays)
        time.tt = ttDays
        return time
    }

    static func approximateUTC(fromUTDays days: Double, rotation: EarthRotation) -> Date {
        Date(timeIntervalSince1970: Self.j2000UTC + days * Self.day - rotation.seconds)
    }

    // Effective UTC midnights within the supported domain. Baseline TAI−UTC = 32 s.
    private static let leapOffsets: [(Double, Int)] = [
        (1_136_073_600, 33), (1_230_768_000, 34), (1_341_100_800, 35),
        (1_435_708_800, 36), (1_483_228_800, 37)
    ]
}
