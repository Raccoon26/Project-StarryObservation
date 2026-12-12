import Foundation
import Testing
@testable import StarryCore

@Suite("Offline celestial search")
struct SearchTests {
    @Test func multilingualSolarSearchNeverChangesIdentity() async throws {
        let engine = CelestialSearchEngine()
        let inputs = [("土星", "ko"), ("토성", "zh-Hant"), ("Ｓａｔｕｒｎ", "zh-Hans"),
                      ("Saturn", "ja"), ("saturn", "en")]
        for (query, locale) in inputs {
            let result = try await engine.search(CelestialQuery(query, locale: locale))
            #expect(result.hits.map(\.id) == [SolarSystemBody.saturn.navigationID])
            #expect(result.hits.first?.match == .officialName)
            #expect(!result.catalogAvailable)
        }
        let bodies = try await engine.search(CelestialQuery("", locale: "ja", category: .solarSystem))
        #expect(Set(bodies.hits.compactMap(\.body)) == Set(SolarSystemBody.allCases))
        let direct = try await engine.search(CelestialQuery("solar:moon", locale: "zh-Hans"))
        #expect(direct.hits.first?.name == "月球")
        #expect(direct.hits.first?.match == .identifier)
        #expect(try await engine.search(CelestialQuery("太陽", locale: "zh-Hans")).hits.first?.name == "太阳")
        #expect(try await engine.search(CelestialQuery("太阳", locale: "zh-Hant")).hits.first?.name == "太陽")
    }

    @Test func identificationPreservesCatalogComponentsAndInputBounds() async throws {
        for equivalent in ["M31", "M 31", "Messier 31", "Ｍ００３１"] {
            #expect(CatalogDesignation.parseSearch(equivalent) == CatalogDesignation(namespace: "M", number: "31"))
        }
        let ngc = CatalogDesignation.parseSearch("NGC 0224")
        #expect(ngc == CatalogDesignation.parseSearch("NGC224"))
        #expect(ngc != CatalogDesignation.parseSearch("NGC224A"))
        #expect(ngc != CatalogDesignation.parseSearch("NGC224-1"))
        #expect(CatalogDesignation.parseSearch("GJ 0315.1 A")?.normalized == "315.1 a")
        #expect(CatalogDesignation.parseSearch("HIP -7") == nil)
        #expect(CatalogDesignation.parseSearch("HD 3.1") == nil)
        #expect(throws: CelestialSearchError.invalidQuery) { try CelestialQuery("a\u{0}b", locale: "ja") }
        #expect(throws: CelestialSearchError.invalidQuery) { try CelestialQuery(String(repeating: "星", count: 86), locale: "ja") }
        #expect(throws: CelestialSearchError.invalidQuery) { try CelestialQuery("Saturn", locale: "invalid-locale") }
        let engine = CelestialSearchEngine()
        let query = try CelestialQuery("Sat", locale: "en")
        await #expect(throws: CelestialSearchError.invalidPage) { try await engine.search(query, limit: 101) }
        #expect(try await engine.search(query).hits.first?.match == .prefix)
        #expect(try await engine.search(CelestialQuery("atur", locale: "en")).hits.first?.match == .substring)
        let unavailable = try await engine.search(CelestialQuery("M31", locale: "en", category: .deepSky))
        #expect(!unavailable.catalogAvailable && unavailable.hits.isEmpty && unavailable.identity == .unknown)
    }

    @Test func cancellationAndLatestRequest() async throws {
        let engine = CelestialSearchEngine()
        let saturn = try CelestialQuery("Saturn", locale: "en")
        let old = Task {
            try await Task.sleep(for: .seconds(1))
            return try await engine.search(saturn)
        }
        old.cancel()
        let newer = try await engine.search(CelestialQuery("月球", locale: "ja"))
        #expect(newer.hits.map(\.id) == [SolarSystemBody.moon.navigationID])
        await #expect(throws: CancellationError.self) { try await old.value }
    }

    @Test func geometryUsesOfflineModelAndSafetyWithoutVisibilityClaims() async throws {
        let service = SearchObservationService()
        let date = try AstronomyTime.utc(year: 2025, month: 1, day: 15, hour: 9)
        let bodies: Set<SolarSystemBody> = [.sun, .moon, .saturn, .mercury]
        let noLocation = try await service.observations(for: bodies, observer: nil, at: date.instant)
        #expect(noLocation[.sun]?.horizon == .locationRequired)
        #expect(noLocation[.sun]?.solarSafety == .solarTarget)
        #expect(noLocation[.moon]?.solarSafety == nil)

        let observer = try ObserverLocation(latitudeDegrees: 35, longitudeDegrees: 140, source: .fixture)
        let computed = try await service.observations(for: bodies, observer: observer, at: date.instant)
        for body in bodies {
            let position = try OfflineAstronomy.position(of: body, at: date, observer: observer)
            let altitude = try #require(position.airlessHorizon?.altitudeDegrees)
            #expect(computed[body]?.horizon == (altitude > 0 ? .above : .below))
            #expect(computed[body]?.solarSafety == (try OfflineAstronomy.solarGeometry(for: body, at: date, observer: observer)))
            #expect(computed[body]?.conditions == .unknown)
        }
        #expect(try await service.observations(for: [.sun], observer: observer, at: AstronomyTime.end)[.sun]?.horizon == .modelOutOfRange)
        let stale = try ObserverLocation(latitudeDegrees: 35, longitudeDegrees: 140, source: .device,
                                         horizontalAccuracyMeters: 15, measuredAt: date.instant - 301)
        let old = try await service.observations(for: bodies, observer: stale, at: date.instant, now: date.instant)
        #expect(old[.moon]?.horizon == .stale)
    }
}
