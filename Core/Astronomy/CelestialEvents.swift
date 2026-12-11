import CAstronomyEngine
import Foundation

public enum Crossing: String, Codable, Sendable { case rising, setting }

public enum CelestialEvent: Equatable, Sendable {
    /// The engine's standard upper-limb rise/set model for Sun and Moon, center for planets.
    case riseSet(Crossing)
    /// Airless center crossing of a specified geometric altitude.
    case altitude(Crossing, degrees: Double)
    case twilight(Crossing, Twilight)
    case meridian(Meridian)

    public enum Twilight: Int, Sendable { case civil = 6, nautical = 12, astronomical = 18 }
    public enum Meridian: Sendable { case upper, lower }
}

public enum MoonQuarter: Int, CaseIterable, Sendable {
    case new = 0, first, full, last
}

public enum SolarSeason: Int, CaseIterable, Sendable {
    case marchEquinox = 0, juneSolstice = 90, septemberEquinox = 180, decemberSolstice = 270
}

public enum EventSearchResult: Equatable, Sendable {
    case found(Date)
    case noneInWindow
    case unsupported
}

public enum FixedDirectionVisibility: Equatable, Sendable {
    case alwaysAbove, alwaysBelow, crosses, grazes
}

public struct MoonCycle: Equatable, Sendable {
    /// Geocentric ecliptic Moon–Sun longitude difference in [0, 360).
    public let longitudeDifferenceDegrees: Double
    public let illuminatedFraction: Double
}

extension OfflineAstronomy {
    /// Search a half-open interval. A full-year ceiling applies to one event query, with no capture limit.
    /// A supplied DUT1 is held constant over this search. Upstream trial points use its Delta-T model.
    public static func event(_ event: CelestialEvent, for body: SolarSystemBody, from start: AstronomyTime,
                             until end: Date, observer: ObserverLocation) throws -> EventSearchResult {
        let days = try searchDays(from: start, until: end)
        try Task.checkCancellation()
        let site = observer.engineObserver
        let native = start.engineTime
        let result: (astro_status_t, astro_time_t)
        switch event {
        case .riseSet(let crossing):
            let value = engineLock.withLock {
                Astronomy_SearchRiseSetEx(body.engineBody, site, nativeDirection(crossing), native, days, 0)
            }
            result = (value.status, value.time)
        case .altitude(let crossing, let degrees):
            guard degrees.isFinite, abs(degrees) < 90 else { throw AstronomyError.invalidCoordinates }
            let value = engineLock.withLock {
                Astronomy_SearchAltitude(body.engineBody, site, nativeDirection(crossing), native, days, degrees)
            }
            result = (value.status, value.time)
        case .twilight(let crossing, let phase):
            guard body == .sun else { return .unsupported }
            let value = engineLock.withLock {
                Astronomy_SearchAltitude(BODY_SUN, site, nativeDirection(crossing), native, days, -Double(phase.rawValue))
            }
            result = (value.status, value.time)
        case .meridian(let meridian):
            let hour = meridian == .upper ? 0.0 : 12.0
            let value = engineLock.withLock { Astronomy_SearchHourAngleEx(body.engineBody, site, hour, native, 1) }
            result = (value.status, value.time)
        }
        try Task.checkCancellation()
        return try eventResult(status: result.0, date: AstronomyTime.approximateUTC(fromUTDays: result.1.ut,
                                                                                   rotation: start.earthRotation),
                               from: start, until: end)
    }

    public static func moonCycle(at time: AstronomyTime) throws -> MoonCycle {
        let native = time.engineTime
        return try engineLock.withLock {
            let phase = Astronomy_MoonPhase(native)
            let illumination = Astronomy_Illumination(BODY_MOON, native)
            try checkedAstronomy(phase.status)
            try checkedAstronomy(illumination.status)
            return MoonCycle(longitudeDifferenceDegrees: normalizedTurn(phase.angle),
                             illuminatedFraction: illumination.phase_fraction)
        }
    }

    public static func moonQuarter(_ quarter: MoonQuarter, from start: AstronomyTime,
                                   until end: Date) throws -> EventSearchResult {
        let days = try searchDays(from: start, until: end)
        try Task.checkCancellation()
        let found = engineLock.withLock {
            Astronomy_SearchMoonPhase(Double(quarter.rawValue * 90), start.engineTime, days)
        }
        return try phaseResult(found, from: start, until: end)
    }

    public static func nextMoonQuarter(from start: AstronomyTime, until end: Date) throws
        -> (quarter: MoonQuarter, outcome: EventSearchResult) {
        let cycle = try moonCycle(at: start)
        let nextIndex = (Int(cycle.longitudeDifferenceDegrees / 90) + 1) % MoonQuarter.allCases.count
        let quarter = MoonQuarter.allCases[nextIndex]
        return (quarter, try moonQuarter(quarter, from: start, until: end))
    }

    public static func season(_ season: SolarSeason, from start: AstronomyTime,
                              until end: Date) throws -> EventSearchResult {
        let days = try searchDays(from: start, until: end)
        try Task.checkCancellation()
        let found = engineLock.withLock {
            Astronomy_SearchSunLongitude(Double(season.rawValue), start.engineTime, days)
        }
        return try phaseResult(found, from: start, until: end)
    }

    /// Geometric center-above-horizon intervals. This describes neither sky clarity nor detection.
    public static func geometricWindows(for body: SolarSystemBody, from start: AstronomyTime, until end: Date,
                                        observer: ObserverLocation) throws -> [DateInterval] {
        let days = try searchDays(from: start, until: end)
        guard days <= 7 else { throw AstronomyError.invalidSearchInterval }
        let atStart = try position(of: body, at: start, observer: observer)
        var above = atStart.aboveGeometricHorizon == true
        var startAbove = above ? start.instant : nil
        var cursor = start
        var windows: [DateInterval] = []
        // A short window has a finite event count. Fail closed if the solver does not advance.
        for _ in 0..<64 {
            let next = try event(.altitude(above ? .setting : .rising, degrees: 0), for: body,
                                 from: cursor, until: end, observer: observer)
            guard case .found(let stamp) = next else {
                if above, let startAbove { windows.append(DateInterval(start: startAbove, end: end)) }
                return windows
            }
            if let startAbove, above { windows.append(DateInterval(start: startAbove, end: stamp)) }
            above.toggle()
            startAbove = above ? stamp : nil
            let advance = stamp.addingTimeInterval(0.25)
            guard advance > cursor.instant else { throw AstronomyError.calculationFailed(Int(ASTRO_NO_CONVERGE.rawValue)) }
            if advance >= end {
                if let startAbove { windows.append(DateInterval(start: startAbove, end: end)) }
                return windows
            }
            cursor = try AstronomyTime(advance, earthRotation: start.earthRotation)
        }
        throw AstronomyError.calculationFailed(Int(ASTRO_NO_CONVERGE.rawValue))
    }

    /// Diurnal extrema of an ideal fixed equatorial direction. Moving bodies use bounded searches instead.
    public static func fixedDirectionVisibility(declinationDegrees: Double,
                                                latitudeDegrees: Double) throws -> FixedDirectionVisibility {
        guard (-90...90).contains(declinationDegrees), (-90...90).contains(latitudeDegrees)
        else { throw AstronomyError.invalidCoordinates }
        let latitude = latitudeDegrees * radians
        let declination = declinationDegrees * radians
        let mean = sin(latitude) * sin(declination)
        let amplitude = cos(latitude) * cos(declination)
        let low = mean - amplitude
        let high = mean + amplitude
        let roundoff = 8 * Double.ulpOfOne
        if low > roundoff { return .alwaysAbove }
        if high < -roundoff { return .alwaysBelow }
        return abs(low) <= roundoff || abs(high) <= roundoff ? .grazes : .crosses
    }

    private static func nativeDirection(_ crossing: Crossing) -> astro_direction_t {
        crossing == .rising ? DIRECTION_RISE : DIRECTION_SET
    }

    private static func searchDays(from start: AstronomyTime, until end: Date) throws -> Double {
        let span = end.timeIntervalSince(start.instant) / 86_400
        guard end <= AstronomyTime.end, span > 0, span <= 366 else { throw AstronomyError.invalidSearchInterval }
        return span
    }

    private static func eventResult(status: astro_status_t, date: Date, from start: AstronomyTime,
                                    until end: Date) throws -> EventSearchResult {
        if status == ASTRO_SEARCH_FAILURE || status == ASTRO_NO_MOON_QUARTER { return .noneInWindow }
        if status == ASTRO_INVALID_BODY { return .unsupported }
        try checkedAstronomy(status)
        guard date.timeIntervalSince1970.isFinite else { throw AstronomyError.invalidTime }
        return date >= start.instant && date < end ? .found(date) : .noneInWindow
    }

    private static func phaseResult(_ value: astro_search_result_t, from start: AstronomyTime,
                                    until end: Date) throws -> EventSearchResult {
        try Task.checkCancellation()
        // Convert the solved TT, independent of the ephemeris' UT→TT polynomial used by its trial points.
        let j2000 = 946_728_000.0
        if value.status != ASTRO_SUCCESS {
            return try eventResult(status: value.status, date: start.instant, from: start, until: end)
        }
        var candidate = Date(timeIntervalSince1970: value.time.tt * 86_400 + j2000
                             - Double(start.taiMinusUTCSeconds) - 32.184)
        if let actual = try? AstronomyTime(candidate) {
            candidate.addTimeInterval(Double(start.taiMinusUTCSeconds - actual.taiMinusUTCSeconds))
        }
        return try eventResult(status: value.status, date: candidate, from: start, until: end)
    }
}
