import Foundation
import Testing
@testable import StarryCore

private struct SolarReference: Decodable {
    struct Series: Decodable {
        let body: SolarSystemBody
        let site: String?
        let points: [[Double]]
    }
    struct Event: Decodable {
        let body: SolarSystemBody
        let site: String
        let start: Double
        let kind: String
        let expected: Double?
    }
    struct Phase: Decodable {
        let phase: String
        let instant: Double
    }
    struct Season: Decodable {
        let longitude: Int
        let instant: Double
    }
    let sites: [String: [Double]]
    let series: [Series]
    let events: [Event]
    let phases: [Phase]
    let seasons: [Season]
}

private func readReference<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "DEV05"))
    return try JSONDecoder().decode(type, from: Data(contentsOf: url))
}

private func location(_ site: [Double], height: Double? = nil) throws -> ObserverLocation {
    try ObserverLocation(latitudeDegrees: site[0], longitudeDegrees: site[1],
                         ellipsoidalHeightMeters: height ?? site[2], source: .fixture)
}

private func statistics(_ name: String, _ samples: [Double]) throws {
    let ordered = samples.sorted()
    let max = try #require(ordered.last)
    let n = Double(ordered.count)
    func percentile(_ p: Double) -> Double { ordered[Int(ceil(p * n)) - 1] }
    let mean = ordered.reduce(0, +) / n
    let rms = sqrt(ordered.reduce(0) { $0 + $1 * $1 } / n)
    print("DEV05-ERROR \(name) n=\(ordered.count) mean=\(mean) rms=\(rms) p50=\(percentile(0.50)) p95=\(percentile(0.95)) p99=\(percentile(0.99)) max=\(max)")
}

@Suite("Independent astronomy reference comparisons")
struct AstronomyReferenceTests {
    @Test func horizonsDirectionsAcrossBodiesAndSites() throws {
        let fixture = try readReference("solar-system", as: SolarReference.self)
        #expect(fixture.series.count == 66)
        #expect(fixture.series.flatMap(\.points).count == 528)
        var errors: [String: [Double]] = [:]
        for series in fixture.series {
            let site = try series.site.map { name in try location(#require(fixture.sites[name])) }
            for row in series.points {
                let time = try AstronomyTime(Date(timeIntervalSince1970: row[0]))
                let calculated = try OfflineAstronomy.position(of: series.body, at: time, observer: site)
                let reference = try EquatorialDirection(rightAscensionDegrees: row[1], declinationDegrees: row[2])
                let error = calculated.equatorOfDate.separationDegrees(from: reference) * 3600
                errors["\(series.body.rawValue)/\(site == nil ? "geo" : "topo-equatorial")", default: []].append(error)
                #expect(error <= 60, "\(series.body) \(series.site ?? "geocenter") \(row[0]) \(error) arcsec")
                if let site {
                    let azimuth = try HorizonDirection(altitudeDegrees: row[4], azimuthDegrees: row[3])
                    let horizon = try #require(calculated.airlessHorizon)
                    let angularError: Double
                    if abs(site.latitudeDegrees) == 90 {
                        #expect(horizon.azimuthDegrees == nil)
                        #expect(horizon.separationDegrees(from: azimuth) == nil)
                        angularError = abs(horizon.altitudeDegrees - row[4]) * 3600
                        errors["\(series.body.rawValue)/exact-pole-altitude", default: []].append(angularError)
                    } else {
                        angularError = try #require(horizon.separationDegrees(from: azimuth)) * 3600
                        errors["\(series.body.rawValue)/horizon", default: []].append(angularError)
                    }
                    #expect(angularError <= 60, "\(series.body) \(series.site ?? "") \(row[0]) \(angularError) arcsec")
                }
                let distance = try #require(row.last)
                #expect(abs(calculated.distanceAU - distance) / distance < 0.001)
            }
        }
        for (key, values) in errors.sorted(by: { $0.key < $1.key }) { try statistics(key, values) }
    }

    @Test func horizonsRiseSetTwilightAndNoCrossings() throws {
        let fixture = try readReference("solar-system", as: SolarReference.self)
        #expect(fixture.events.count == 60)
        var errors: [String: [Double]] = [:]
        var withoutEvent = 0
        for reference in fixture.events {
            let site = try location(#require(fixture.sites[reference.site]), height: 0)
            let start = try AstronomyTime(Date(timeIntervalSince1970: reference.start))
            let crossing: Crossing = reference.kind == "rise" || reference.kind.hasSuffix("Dawn") ? .rising : .setting
            let event: CelestialEvent
            if reference.kind.hasPrefix("civil") { event = .twilight(crossing, .civil) }
            else if reference.kind.hasPrefix("nautical") { event = .twilight(crossing, .nautical) }
            else if reference.kind.hasPrefix("astronomical") { event = .twilight(crossing, .astronomical) }
            else { event = .riseSet(crossing) }
            let actual = try OfflineAstronomy.event(event, for: reference.body, from: start,
                until: start.instant.addingTimeInterval(86_400), observer: site)
            if let expected = reference.expected {
                guard case .found(let instant) = actual else {
                    Issue.record("Missing \(reference.site) \(reference.body) \(reference.kind) at \(reference.start)")
                    continue
                }
                let error = abs(instant.timeIntervalSince1970 - expected)
                let family = reference.kind == "rise" || reference.kind == "set" ? reference.body.rawValue : "twilight"
                errors[family, default: []].append(error)
                #expect(error <= (reference.body == .moon ? 120 : 60), "\(reference.site) \(reference.kind) \(error) seconds")
            } else {
                withoutEvent += 1
                #expect(actual == .noneInWindow, "\(reference.site) \(reference.kind)")
            }
        }
        #expect(withoutEvent == 12)
        for (key, values) in errors.sorted(by: { $0.key < $1.key }) { try statistics("event/" + key, values) }
    }

    @Test func usnoEquinoxesAndSolstices() throws {
        let fixture = try readReference("solar-system", as: SolarReference.self)
        #expect(fixture.seasons.count == 12)
        var errors: [Double] = []
        for season in fixture.seasons {
            let expected = Date(timeIntervalSince1970: season.instant)
            let start = try AstronomyTime(expected.addingTimeInterval(-86_400))
            let event = try #require(SolarSeason(rawValue: season.longitude))
            let actual = try OfflineAstronomy.season(event, from: start, until: expected.addingTimeInterval(86_400))
            guard case .found(let instant) = actual else { Issue.record("Missing USNO season"); continue }
            let error = abs(instant.timeIntervalSince(expected))
            errors.append(error)
            #expect(error <= 120)
        }
        try statistics("event/solar-season", errors)
    }

    @Test func usnoPrincipalMoonPhases() throws {
        let fixture = try readReference("solar-system", as: SolarReference.self)
        let quarters: [String: MoonQuarter] = ["New Moon": .new, "First Quarter": .first,
                                              "Full Moon": .full, "Last Quarter": .last]
        #expect(fixture.phases.count == 24)
        var errors: [Double] = []
        for phase in fixture.phases {
            let expected = Date(timeIntervalSince1970: phase.instant)
            let start = try AstronomyTime(expected.addingTimeInterval(-86_400))
            let quarter = try #require(quarters[phase.phase])
            let actual = try OfflineAstronomy.moonQuarter(quarter, from: start, until: expected.addingTimeInterval(86_400))
            guard case .found(let instant) = actual else {
                Issue.record("Missing USNO quarter \(phase.phase) \(phase.instant)")
                continue
            }
            let error = abs(instant.timeIntervalSince(expected))
            errors.append(error)
            #expect(error <= 120, "\(phase.phase) \(phase.instant) \(error) seconds")
        }
        try statistics("event/moon-phase", errors)
    }
}

private struct StellarReference: Decodable {
    struct Star: Decodable {
        let hip: Int
        let name: String
        let astrometry: [Double]
        let points: [Point]
    }
    struct Point: Decodable {
        let instant: Double
        let site: String
        let ra: Double
        let dec: Double
        let azimuth: Double
        let altitude: Double

        init(from decoder: Decoder) throws {
            var array = try decoder.unkeyedContainer()
            instant = try array.decode(Double.self)
            site = try array.decode(String.self)
            ra = try array.decode(Double.self)
            dec = try array.decode(Double.self)
            azimuth = try array.decode(Double.self)
            altitude = try array.decode(Double.self)
        }
    }
    let sites: [String: [Double]]
    let stars: [Star]
    let frames: [[Double]]
    let timeChecks: [[Double]]
}

extension AstronomyReferenceTests {
    @Test func hipparcosStellarPositionsMatchErfa() throws {
        let fixture = try readReference("stellar", as: StellarReference.self)
        #expect(fixture.stars.count == 8)
        #expect(fixture.stars.flatMap(\.points).count == 288)
        for sample in fixture.stars {
            let a = sample.astrometry
            let motion = try ProperMotion(raMasPerYear: a[2], decMasPerYear: a[3], convention: .tangentPlaneCosDeclination)
            let star = try StellarAstrometry(id: #require(NavigationID("hip:\(sample.hip)")),
                icrs: EquatorialDirection(rightAscensionDegrees: a[0], declinationDegrees: a[1]),
                epochJulianYearTT: 1991.25, properMotion: motion, parallaxMas: a[4],
                parallaxUncertaintyMas: a[5], provenance: "HIP2/van Leeuwen 2007")
            var equatorialErrors: [Double] = []
            var horizontalErrors: [Double] = []
            for row in sample.points {
                let site = try location(#require(fixture.sites[row.site]))
                let time = try AstronomyTime(Date(timeIntervalSince1970: row.instant))
                let calculated = try StellarObservation(time: time, observer: site).position(of: star)
                let equator = try EquatorialDirection(rightAscensionDegrees: row.ra, declinationDegrees: row.dec)
                let horizon = try HorizonDirection(altitudeDegrees: row.altitude, azimuthDegrees: row.azimuth)
                let eqError = calculated.equatorOfDate.separationDegrees(from: equator) * 3600
                let horError = try #require(calculated.airlessHorizon?.separationDegrees(from: horizon)) * 3600
                equatorialErrors.append(eqError)
                horizontalErrors.append(horError)
                #expect(eqError <= 60 && horError <= 60, "\(sample.name) \(row.site): \(eqError), \(horError) arcsec")
                #expect(calculated.parallaxApplied && calculated.properMotionApplied && !calculated.radialMotionApplied)
            }
            try statistics("star/HIP\(sample.hip)/equator", equatorialErrors)
            try statistics("star/HIP\(sample.hip)/horizon", horizontalErrors)
        }
    }

    @Test func astropyFramesAndErfaSiderealTime() throws {
        let fixture = try readReference("stellar", as: StellarReference.self)
        for row in fixture.frames {
            let direction = try EquatorialDirection(rightAscensionDegrees: row[0], declinationDegrees: row[1])
            let gal = try CoordinateTransformer.galactic(fromICRS: direction)
            let ecl = try CoordinateTransformer.eclipticJ2000(fromICRS: direction)
            let galError = sphericalSeparation(sphericalVector(gal.longitudeDegrees, gal.latitudeDegrees),
                                                sphericalVector(row[2], row[3])) * 3600
            let eclError = sphericalSeparation(sphericalVector(ecl.longitudeDegrees, ecl.latitudeDegrees),
                                                sphericalVector(row[4], row[5])) * 3600
            #expect(galError < 0.1)
            #expect(eclError < 0.2)
            #expect(try CoordinateTransformer.icrs(fromGalactic: gal).separationDegrees(from: direction) < 1e-9)
            #expect(try CoordinateTransformer.icrs(fromEclipticJ2000: ecl).separationDegrees(from: direction) < 1e-9)
        }
        for row in fixture.timeChecks {
            let time = try AstronomyTime(Date(timeIntervalSince1970: row[0]), earthRotation: .suppliedDUT1(seconds: 0.123))
            #expect(abs(time.utcJulianDate - row[1]) < 1e-9)
            #expect(abs(time.ttJulianDate - row[2]) < 1e-9)
            let reference = try EquatorialDirection(rightAscensionDegrees: row[3], declinationDegrees: 0)
            let actual = try EquatorialDirection(rightAscensionDegrees: OfflineAstronomy.greenwichApparentSiderealDegrees(at: time),
                                                  declinationDegrees: 0)
            #expect(reference.separationDegrees(from: actual) * 3600 < 0.2)
        }
    }
}

@Suite("Astronomy time, transforms, and scientific boundaries")
struct AstronomyBoundaryTests {
    @Test func civilTimeAndEarthOrientation() throws {
        let j2000 = try AstronomyTime.utc(year: 2000, month: 1, day: 1, hour: 12)
        #expect(j2000.utcJulianDate == 2_451_545)
        #expect(j2000.utcModifiedJulianDate == 51_544.5)
        #expect(j2000.deltaTSeconds == 64.184)
        #expect(abs(j2000.approximateTDBMinusTTSeconds) < 0.002)
        let early = try AstronomyTime.utc(year: 2016, month: 12, day: 31, hour: 23, minute: 59, second: 59)
        let late = try AstronomyTime.utc(year: 2017, month: 1, day: 1)
        #expect(early.taiMinusUTCSeconds == 36)
        #expect(late.taiMinusUTCSeconds == 37)
        #expect(abs((late.ttJulianDate - early.ttJulianDate) * 86_400 - 2) < 0.0001)
        #expect(throws: AstronomyError.leapSecondNotRepresentable) {
            try AstronomyTime.utc(year: 2016, month: 12, day: 31, hour: 23, minute: 59, second: 60)
        }
        #expect(throws: AstronomyError.invalidTime) { try AstronomyTime.utc(year: 2025, month: 2, day: 29) }
        _ = try AstronomyTime.utc(year: 2024, month: 2, day: 29)
        #expect(throws: AstronomyError.invalidTime) { try AstronomyTime(Date(timeIntervalSince1970: .infinity)) }
        #expect(throws: AstronomyError.outsideModelRange) { try AstronomyTime(AstronomyTime.end) }
        let dut1 = try AstronomyTime(j2000.instant, earthRotation: .suppliedDUT1(seconds: -0.8))
        #expect(dut1.ut1JulianDate < j2000.ut1JulianDate)
        #expect(dut1.ttJulianDate == j2000.ttJulianDate)
        #expect(try AstronomyTime.utc(year: 2030, month: 1, day: 1).leapScheduleProvisional)
    }

    @Test func shortLongCivilDaysAndDisplayIndependence() throws {
        let ny = try #require(TimeZone(identifier: "America/New_York"))
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let spring = try AstronomyTime.utc(year: 2026, month: 3, day: 8, hour: 12)
        let fall = try AstronomyTime.utc(year: 2026, month: 11, day: 1, hour: 12)
        #expect(try AstronomyTime.civilDay(containing: spring.instant, in: ny).duration == 23 * 3600)
        #expect(try AstronomyTime.civilDay(containing: fall.instant, in: ny).duration == 25 * 3600)
        let site = try ObserverLocation(latitudeDegrees: 0, longitudeDegrees: 181)
        #expect(site.longitudeDegrees == -179)
        let a = ObservationContext(time: spring, observer: site, displayTimeZone: tokyo)
        let b = ObservationContext(time: spring, observer: site, displayTimeZone: ny)
        #expect(try OfflineAstronomy.position(of: .moon, at: a.time, observer: a.observer) ==
            OfflineAstronomy.position(of: .moon, at: b.time, observer: b.observer))
        #expect(ObservationDisplay(locale: Locale(identifier: "ja"), timeZone: tokyo).time(spring.instant) !=
            ObservationDisplay(locale: Locale(identifier: "en"), timeZone: ny).time(spring.instant))
        #expect(throws: AstronomyError.invalidLocation) {
            try ObserverLocation(latitudeDegrees: .nan, longitudeDegrees: 0)
        }
    }

    @Test func horizonRoundTripWrapAndSingularities() throws {
        for ra in [-0.0001, 0, 70, 202, 359.999, 360] {
            let input = try EquatorialDirection(rightAscensionDegrees: ra, declinationDegrees: -75)
            let horizon = try CoordinateTransformer.horizon(input, latitudeDegrees: -22, localApparentSiderealDegrees: 160)
            let back = try CoordinateTransformer.equatorial(horizon, latitudeDegrees: -22, localApparentSiderealDegrees: 160)
            #expect(input.separationDegrees(from: back) < 1e-10)
        }
        let zenith = try EquatorialDirection(rightAscensionDegrees: 0, declinationDegrees: 0)
        let up = try CoordinateTransformer.horizon(zenith, latitudeDegrees: 0, localApparentSiderealDegrees: 0)
        let down = try CoordinateTransformer.horizon(zenith, latitudeDegrees: 0, localApparentSiderealDegrees: 180)
        #expect(up.azimuthDegrees == nil && up.altitudeDegrees == 90)
        #expect(down.azimuthDegrees == nil && down.altitudeDegrees == -90)
        #expect(up.separationDegrees(from: down) == 180)
        #expect(try CoordinateTransformer.horizon(zenith, latitudeDegrees: 90, localApparentSiderealDegrees: 0).azimuthDegrees == nil)
        #expect(throws: AstronomyError.invalidCoordinates) {
            try EquatorialDirection(rightAscensionDegrees: 0, declinationDegrees: .infinity)
        }
    }

    @Test func fixedVisibilityPolarEventsAndModelValidity() throws {
        #expect(try OfflineAstronomy.fixedDirectionVisibility(declinationDegrees: 80, latitudeDegrees: 60) == .alwaysAbove)
        #expect(try OfflineAstronomy.fixedDirectionVisibility(declinationDegrees: -80, latitudeDegrees: 60) == .alwaysBelow)
        #expect(try OfflineAstronomy.fixedDirectionVisibility(declinationDegrees: 45, latitudeDegrees: 45) == .grazes)
        #expect(try OfflineAstronomy.fixedDirectionVisibility(declinationDegrees: 0, latitudeDegrees: 0) == .crosses)
        let t = try AstronomyTime.utc(year: 2026, month: 6, day: 21)
        let pole = try ObserverLocation(latitudeDegrees: 90, longitudeDegrees: 0)
        let end = t.instant.addingTimeInterval(86_400)
        #expect(try OfflineAstronomy.event(.riseSet(.rising), for: .sun, from: t, until: end, observer: pole) == .noneInWindow)
        #expect(try OfflineAstronomy.event(.twilight(.setting, .civil), for: .moon, from: t, until: end, observer: pole) == .unsupported)
        #expect(try OfflineAstronomy.geometricWindows(for: .sun, from: t, until: end, observer: pole) ==
                [DateInterval(start: t.instant, end: end)])
        #expect(throws: AstronomyError.invalidSearchInterval) {
            try OfflineAstronomy.event(.riseSet(.rising), for: .sun, from: t, until: t.instant, observer: pole)
        }
        let model = try OrbitValidity(version: "future-orbit-fixture", validFrom: t.instant, validUntil: end,
                                  reviewAfter: t.instant.addingTimeInterval(60))
        #expect(model.status(at: t.instant) == .unsupported)
        #expect(model.status(at: t.instant.addingTimeInterval(90)) == .stale)
        #expect(model.status(at: end) == .expired)
    }

    @Test func sunSafetyRefractionAndMeridian() throws {
        let t = try AstronomyTime.utc(year: 2026, month: 12, day: 12)
        let observer = try ObserverLocation(latitudeDegrees: 35.6895, longitudeDegrees: 139.6917)
        let bodies = try OfflineAstronomy.solarSystem(at: t, observer: observer, refraction: .standardAtmosphere)
        #expect(bodies.count == 10 && bodies.allSatisfy { $0.distanceAU > 0 })
        let sun = try #require(bodies.first { $0.body == .sun })
        let altitude = try #require(sun.airlessHorizon?.altitudeDegrees)
        #expect(try #require(sun.refractedAltitudeDegrees) > altitude)
        #expect(try OfflineAstronomy.solarGeometry(for: .sun, at: t, observer: observer) == .solarTarget)
        let end = t.instant.addingTimeInterval(86_400 * 2)
        for meridian in [CelestialEvent.Meridian.upper, .lower] {
            let found = try OfflineAstronomy.event(.meridian(meridian), for: .sun, from: t, until: end, observer: observer)
            guard case .found(let date) = found else { Issue.record("Missing meridian event"); continue }
            let eventTime = try AstronomyTime(date)
            let pos = try OfflineAstronomy.position(of: .sun, at: eventTime, observer: observer)
            let sidereal = try OfflineAstronomy.localApparentSiderealDegrees(at: eventTime, longitudeDegrees: observer.longitudeDegrees)
            let angle = normalizedTurn(sidereal - pos.equatorOfDate.rightAscensionDegrees)
            let error = meridian == .upper ? min(angle, 360 - angle) : abs(angle - 180)
            #expect(error < 0.01)
        }
    }

    @Test func missingMeasurementsAndContextIsolation() throws {
        let id = try #require(NavigationID("synthetic:example"))
        let direction = try EquatorialDirection(rightAscensionDegrees: 130, declinationDegrees: 42)
        let t = try AstronomyTime.utc(year: 2026, month: 12, day: 12)
        let other = try AstronomyTime(t.instant.addingTimeInterval(60))
        let first = try ObserverLocation(latitudeDegrees: 30, longitudeDegrees: 90)
        let second = try ObserverLocation(latitudeDegrees: -40, longitudeDegrees: 90)
        let record = try StellarAstrometry(id: id, icrs: direction, epochJulianYearTT: 2000, parallaxMas: -2,
                                          parallaxUncertaintyMas: 4, provenance: "synthetic")
        let reused = try StellarObservation(time: t, observer: first)
        let a = try reused.position(of: record)
        #expect(!a.parallaxApplied && !a.properMotionApplied && !a.radialMotionApplied)
        #expect(try reused.position(of: record) == a)
        #expect(try StellarObservation(time: other, observer: first).position(of: record).airlessHorizon != a.airlessHorizon)
        #expect(try StellarObservation(time: t, observer: second).position(of: record).airlessHorizon != a.airlessHorizon)
        let identicalMotionA = try ProperMotion(raMasPerYear: 100, decMasPerYear: 100, convention: .tangentPlaneCosDeclination)
        let identicalMotionB = try ProperMotion(raMasPerYear: 100 / cos(42 * radians), decMasPerYear: 100, convention: .coordinateRate)
        let a2 = try StellarAstrometry(id: id, icrs: direction, epochJulianYearTT: 2000, properMotion: identicalMotionA,
                                       parallaxMas: 200, parallaxUncertaintyMas: 1, provenance: "synthetic")
        let b2 = try StellarAstrometry(id: id, icrs: direction, epochJulianYearTT: 2000, properMotion: identicalMotionB,
                                       parallaxMas: 200, parallaxUncertaintyMas: 1, provenance: "synthetic")
        #expect(try reused.position(of: a2).equatorOfDate.separationDegrees(from: reused.position(of: b2).equatorOfDate) < 1e-10)
    }

    @Test func batchCancellationAndLargeStreamingRun() async throws {
        let time = try AstronomyTime.utc(year: 2026, month: 12, day: 12)
        let track = try StellarObservation(time: time)
        let record = try StellarAstrometry(id: #require(NavigationID("synthetic:repeat")),
            icrs: EquatorialDirection(rightAscensionDegrees: 130, declinationDegrees: 42), epochJulianYearTT: 2000,
            provenance: "synthetic")
        var count = 0
        try track.forEachPosition(in: repeatElement(record, count: 133_000)) { _ in count += 1 }
        #expect(count == 133_000)
        let task = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            try track.forEachPosition(in: repeatElement(record, count: 133_000)) { _ in
                Issue.record("Cancelled work yielded an output")
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

extension AstronomyBoundaryTests {
    @Test func catalogV1KeepsProvenanceAndUnknownValues() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("astronomy-fixture.sqlite")
        do {
            let writer = try SQLiteConnection(path: file.path, mode: .create)
            defer { writer.close() }
            try StorageSchema.apply("catalog-v1", to: writer)
            try writer.executeScript("""
                INSERT INTO source VALUES ('fixture','Sample','dev05','1','test only','sample');
                INSERT INTO object VALUES ('hip:example','star','fixture'),('object:missing','deepSky','fixture'),
                                          ('orbit:example','comet','fixture');
                INSERT INTO astrometry (object_id,frame,epoch,ra_degrees,dec_degrees,
                    proper_motion_ra_mas_year,proper_motion_dec_mas_year,parallax_mas,distance,distance_unit,distance_uncertainty)
                    VALUES ('hip:example','ICRS','J1991.25',130,45,200,500,-3,10,'pc',2);
                INSERT INTO astrometry(object_id) VALUES ('object:missing');
                INSERT INTO field_provenance(object_id,field,source_id,source_record,method)
                    VALUES ('hip:example','proper_motion_ra_mas_year','fixture','synthetic','mu-alpha-cos-delta');
                INSERT INTO moving_model VALUES ('orbit:example','example','fixture','ICRS','J2000','TT',
                    1797033600,1797120000,'fixture');
                """)
        }
        let reader = try await CatalogDatabase.open(readOnly: file)
        let id = try #require(NavigationID("hip:example"))
        let record = try #require(await reader.astrometry(id))
        let input = try record.stellarInput()
        #expect(input.id == id && input.epochJulianYearTT == 1991.25)
        #expect(input.properMotion?.convention == .tangentPlaneCosDeclination)
        #expect(input.parallaxMas == -3 && input.distanceParsecs == 10 && record.distanceUncertainty == 2)
        #expect(input.provenance == "fixture@1")
        let missingID = try #require(NavigationID("object:missing"))
        let missing = try #require(await reader.astrometry(missingID))
        #expect(throws: AstronomyError.missingCatalogData) { try missing.stellarInput() }
        let orbitID = try #require(NavigationID("orbit:example"))
        let model = try #require(await reader.movingModels(orbitID).first)
        #expect(model.sourceVersion == "1" && model.timeScale == "TT")
        #expect(model.availability(at: Date(timeIntervalSince1970: 1_797_033_601)) == .unsupported)
        #expect(model.availability(at: Date(timeIntervalSince1970: 1_797_120_000)) == .expired)
        await reader.close()
    }
}
