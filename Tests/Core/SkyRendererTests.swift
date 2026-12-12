import Foundation
import Testing
@testable import StarryCore

@Suite("Sky projection and offline rendering")
struct SkyRendererTests {
    private func horizon(_ az: Double?, _ alt: Double = 0) throws -> HorizonDirection {
        try HorizonDirection(altitudeDegrees: alt, azimuthDegrees: az)
    }

    private func viewport(_ fov: Double = 100, kind: SkyProjectionKind = .stereographic,
                          pose: DevicePose = ManualOrientation.initial.pose, screen: ScreenOrientation = .portrait) throws -> SkyViewport {
        try #require(SkyViewport(width: 400, height: 400, fieldOfView: fov, kind: kind, pose: pose, screen: screen))
    }

    private func object(_ id: String, az: Double, alt: Double = 0, category: SkyCategory = .star,
                        magnitude: Double? = nil, name: String? = nil) throws -> SkyObject {
        let key = try #require(NavigationID(id))
        return try #require(SkyObject(id: key, label: name, category: category,
                                      direction: horizon(az, alt), magnitude: magnitude))
    }

    @Test func analyticProjectionAndClipping() throws {
        for kind in SkyProjectionKind.allCases {
            let map = try viewport(90, kind: kind)
            let center = try #require(map.project(horizon(0)))
            let west = try #require(map.project(horizon(330)))
            let east = try #require(map.project(horizon(30)))
            #expect(abs(center.x - 200) < 1e-10 && abs(center.y - 200) < 1e-10)
            #expect(abs(west.x + east.x - 400) < 1e-10)
            let expected = kind == .perspective ? tan(Double.pi / 6) / tan(.pi / 4)
                : tan(Double.pi / 12) / tan(.pi / 8)
            #expect(abs(east.x - (200 + 200 * expected)) < 1e-10)
            #expect(map.project(try horizon(180)) == nil)
            #expect(map.project(try horizon(360)) == map.project(try horizon(0)))
            #expect(map.project(try horizon(50)) == nil)
        }
        let upper = try DevicePose.localVector(horizon(0, 1))
        let lower = try DevicePose.localVector(horizon(0, -1))
        let clipped = try #require(SkyRenderer.aboveHorizon(upper, lower))
        #expect(clipped.0 == upper)
        #expect(abs(clipped.1.z) < 1e-12 && abs(clipped.1.y - 1) < 1e-12)
        #expect(SkyRenderer.aboveHorizon(lower, lower) == nil)
        #expect(SkyViewport(width: .infinity, height: 400, fieldOfView: 80,
                            kind: .perspective, pose: ManualOrientation.initial.pose) == nil)
        #expect(SkyViewport(width: 400, height: 400, fieldOfView: 180,
                            kind: .perspective, pose: ManualOrientation.initial.pose) == nil)
    }

    @Test func zenithNadirAndScreenOrientation() throws {
        let up = try ManualOrientation(azimuthDegrees: 359, altitudeDegrees: 90)
        let down = try ManualOrientation(azimuthDegrees: 1, altitudeDegrees: -90)
        let zenith = try #require(viewport(pose: up.pose).project(horizon(nil, 90)))
        let nadir = try #require(viewport(pose: down.pose).project(horizon(nil, -90)))
        #expect(abs(zenith.x - 200) < 1e-10 && abs(zenith.y - 200) < 1e-10)
        #expect(abs(nadir.x - 200) < 1e-10 && abs(nadir.y - 200) < 1e-10)
        for (orientation, positive, vertical) in [
            (ScreenOrientation.portrait, true, false), (.landscapeLeft, true, true),
            (.landscapeRight, false, true), (.portraitUpsideDown, false, false)
        ] {
            let rotated = try #require(viewport(screen: orientation).project(horizon(25)))
            #expect(((vertical ? rotated.y : rotated.x) > 200) == positive)
            #expect(abs((vertical ? rotated.x : rotated.y) - 200) < 1e-10)
        }
    }

    @Test func skyUsesOnlyQualifiedTrueNorthOrManualAlignment() {
        for reference in [HeadingReference.magneticNorth, .relative, .unknown] {
            let pose = DevicePose(deviceToLocal: .identity, reference: reference)
            #expect(SkyDirection.trackedPose(pose, quality: .good, manual: false) == nil)
        }
        let pose = DevicePose(deviceToLocal: .identity, reference: .trueNorth)
        #expect(SkyDirection.trackedPose(pose, quality: .good, manual: false) == pose)
        #expect(SkyDirection.trackedPose(pose, quality: .stale, manual: false) == nil)
        #expect(SkyDirection.trackedPose(pose, quality: .suspectedInterference, manual: false) == nil)
        #expect(SkyDirection.trackedPose(pose, quality: .good, manual: true) == nil)
        let aligned = DevicePose(deviceToLocal: .identity, reference: .manuallyAligned)
        #expect(SkyDirection.trackedPose(aligned, quality: .limited, manual: false) == aligned)
    }

    @Test func ephemerisAndGeographicPoles() throws {
        let time = try AstronomyTime.utc(year: 2025, month: 1, day: 15, hour: 9)
        for lat in [35.0, -33, 90, -90] {
            let observer = try ObserverLocation(latitudeDegrees: lat, longitudeDegrees: 140)
            let scene = try SkyScene(time: time, observer: observer)
            #expect(scene.bodies.count == 10)
            #expect(Set(scene.bodies.compactMap(\.body)) == Set(SolarSystemBody.allCases))
            #expect(scene.usesPolarMeridian == (abs(lat) == 90))
            for body in scene.bodies {
                let truth = try OfflineAstronomy.position(of: #require(body.body), at: time, observer: observer)
                let original = try #require(truth.airlessHorizon)
                #expect(abs(body.direction.altitudeDegrees - original.altitudeDegrees) < 1e-9)
                if !scene.usesPolarMeridian { #expect(body.direction == original) }
            }
        }
        #expect(SkyScene.horizonOnly.bodies.isEmpty)
        #expect(SkyScene.horizonOnly.catalog.availability == .unavailable)
    }

    @Test func filtersLODLabelsAndSelection() throws {
        let time = try AstronomyTime.utc(year: 2025, month: 1, day: 15, hour: 9)
        let observer = try ObserverLocation(latitudeDegrees: 0, longitudeDegrees: 0)
        let bright = try object("bright", az: 1, magnitude: 1, name: "Bright")
        let faint = try object("faint", az: 0, magnitude: 8, name: "Faint")
        let nearby = try object("nearby", az: 2, magnitude: 1.5, name: "Nearby")
        let deep = try object("deep", az: 10, alt: -5, category: .deepSky)
        let hidden = try object("hidden", az: 210, magnitude: 0)
        let independent = try SkyStroke(kind: .constellationLine, directions: [horizon(355, 5), horizon(5, 5)])
        let boundary = try SkyStroke(kind: .constellationBoundary, directions: [horizon(355, 7), horizon(5, 7)])
        let catalog = try SkyCatalogSnapshot(availability: .synthetic, objects: [bright, faint, nearby, deep, hidden],
                                             strokes: [independent, boundary])
        let scene = try SkyScene(time: time, observer: observer, catalog: catalog)
        var options = SkyPreferences()
        options.categories.remove(.solarSystem)
        let wide = try SkyRenderer.frame(scene: scene, viewport: viewport(), options: options, selected: nearby.id)
        #expect(wide.marks.map(\.object.id.value).sorted() == ["bright", "deep", "nearby"])
        #expect(wide.labels.map(\.title) == ["Nearby"])
        #expect(wide.strokes[.constellationLine]?.isEmpty == false && wide.strokes[.constellationBoundary]?.isEmpty == false)
        #expect(wide.strokes[.horizon]?.isEmpty == false && wide.strokes[.equatorial]?.isEmpty == false)
        let point = try #require(wide.marks.first { $0.object.id == nearby.id }).center
        #expect(wide.closest(to: point)?.id == nearby.id)
        #expect(wide.closest(to: SkyPoint(x: -300, y: -300)) == nil)
        options.magnitudeLimit = 10
        options.belowHorizon = false
        options.categories.remove(.constellation)
        options.grid = false
        let close = try SkyRenderer.frame(scene: scene, viewport: viewport(34), options: options)
        #expect(close.marks.map(\.object.id.value).sorted() == ["bright", "faint", "nearby"])
        #expect(close.strokes[.constellationLine] == nil && close.strokes[.equatorial] == nil)
    }

    @Test func sparseSpatialCullingMatchesExhaustiveProjection() throws {
        let points = try stride(from: 0, to: 360, by: 10).flatMap { az in
            try stride(from: -85, through: 85, by: 10).map { alt in
                try object("s:\(az):\(alt)", az: Double(az), alt: Double(alt), magnitude: 0)
            }
        }
        let catalog = try SkyCatalogSnapshot(availability: .synthetic, objects: points)
        let time = try AstronomyTime.utc(year: 2025, month: 1, day: 15)
        let scene = try SkyScene(time: time, observer: ObserverLocation(latitudeDegrees: 0, longitudeDegrees: 0), catalog: catalog)
        var options = SkyPreferences()
        options.categories = [.star]
        for kind in SkyProjectionKind.allCases {
            for (az, alt, fov) in [(359.0, 0.0, 18.0), (180, 83, 120), (45, -89, 155)] {
                let pose = try ManualOrientation(azimuthDegrees: az, altitudeDegrees: alt).pose
                let map = try viewport(fov, kind: kind, pose: pose)
                let frame = try SkyRenderer.frame(scene: scene, viewport: map, options: options)
                let expected = Set(points.filter { map.project($0.direction) != nil }.map(\.id))
                #expect(Set(frame.marks.map(\.object.id)) == expected)
                if fov == 18 { #expect(frame.candidatesExamined < points.count / 8) }
            }
        }
    }

    @Test func failsClosedForBadCatalogAndRestoresPreferences() throws {
        let star = try object("star", az: 0, magnitude: 4)
        #expect(throws: AstronomyError.invalidCoordinates) {
            try SkyCatalogSnapshot(availability: .unavailable, objects: [star])
        }
        #expect(throws: AstronomyError.invalidCoordinates) {
            try SkyCatalogSnapshot(availability: .synthetic, objects: [star, star])
        }
        #expect(throws: OrientationError.invalidDirection) {
            try SkyStroke(kind: .constellationLine, directions: [horizon(0), horizon(180)])
        }
        let valid = try #require(NavigationID("bad"))
        #expect(SkyObject(id: valid, category: .star, direction: try horizon(0), magnitude: .nan) == nil)
        #expect(SkyObject(id: valid, category: .solarSystem, direction: try horizon(0)) == nil)
        var options = SkyPreferences()
        options.belowHorizon = false
        options.projection = .perspective
        options.categories = []
        #expect(SkyPreferences(rawValue: options.rawValue) == options)
        #expect(SkyPreferences(rawValue: "1|nan|perspective|true|false|true|6|star") == nil)
        #expect(SkyPreferences(rawValue: "1|90|perspective|true|false|true|6|unsupported") == nil)
        #expect(options.zoomed(by: 1e10).fieldOfView == 15)
        #expect(options.zoomed(by: 1e-10).fieldOfView == 160)
        #expect(options.zoomed(by: .nan) == options)
    }
}
