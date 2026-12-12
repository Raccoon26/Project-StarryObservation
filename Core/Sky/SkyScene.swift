import Foundation

public struct SkyGuide: Sendable {
    public let direction: HorizonDirection
    public let key: String
}

public struct SkyScene: Sendable {
    public let time: Date?
    public let usesPolarMeridian: Bool
    public let catalog: SkyCatalogSnapshot
    public let bodies: [SkyObject]
    let strokes: [SkyStroke]
    let guides: [SkyGuide]

    public static let horizonOnly = Self(time: nil, usesPolarMeridian: false, catalog: .unavailable, bodies: [], strokes: [horizon], guides: cardinals)

    public init(time: AstronomyTime, observer: ObserverLocation, catalog: SkyCatalogSnapshot = .unavailable) throws {
        let latitude = observer.latitudeDegrees
        let sidereal = try OfflineAstronomy.localApparentSiderealDegrees(at: time, longitudeDegrees: observer.longitudeDegrees)
        let polar = abs(latitude) == 90
        let positions = try OfflineAstronomy.solarSystem(at: time, observer: observer)
        let bodies = try positions.map { position in
            let direction = try polar
                ? Self.meridianDirection(position.equatorOfDate, latitude: latitude, sidereal: sidereal)
                : position.airlessHorizon
            guard let direction,
                  let id = NavigationID("solar:" + position.body.rawValue),
                  let body = SkyObject(id: id, category: .solarSystem, direction: direction,
                                       tint: position.body == .sun ? .warm : .neutral, body: position.body)
            else { throw AstronomyError.invalidCoordinates }
            return body
        }
        self.init(time: time.instant, usesPolarMeridian: polar, catalog: catalog, bodies: bodies,
                  strokes: [Self.horizon] + (try Self.equatorialGrid(latitude: observer.latitudeDegrees, sidereal: sidereal)),
                  guides: polar ? Array(Self.cardinals.suffix(2)) : Self.cardinals)
    }

    private init(time: Date?, usesPolarMeridian: Bool, catalog: SkyCatalogSnapshot, bodies: [SkyObject], strokes: [SkyStroke], guides: [SkyGuide]) {
        self.time = time
        self.usesPolarMeridian = usesPolarMeridian
        self.catalog = catalog
        self.bodies = bodies
        self.strokes = strokes
        self.guides = guides
    }

    public func object(withID id: NavigationID) -> SkyObject? {
        if let body = bodies.first(where: { $0.id == id }) { return body }
        for cell in catalog.grid.cells {
            if let object = cell.objects.first(where: { $0.id == id }) { return object }
        }
        return nil
    }

    private static let horizon = try! SkyStroke(kind: .horizon, directions: stride(from: 0, through: 360, by: 3).map {
        try HorizonDirection(altitudeDegrees: 0, azimuthDegrees: Double($0))
    })

    private static let cardinals: [SkyGuide] = [
        SkyGuide(direction: try! HorizonDirection(altitudeDegrees: 0, azimuthDegrees: 0), key: "north"),
        SkyGuide(direction: try! HorizonDirection(altitudeDegrees: 0, azimuthDegrees: 90), key: "east"),
        SkyGuide(direction: try! HorizonDirection(altitudeDegrees: 0, azimuthDegrees: 180), key: "south"),
        SkyGuide(direction: try! HorizonDirection(altitudeDegrees: 0, azimuthDegrees: 270), key: "west"),
        SkyGuide(direction: try! HorizonDirection(altitudeDegrees: 90, azimuthDegrees: nil), key: "zenith"),
        SkyGuide(direction: try! HorizonDirection(altitudeDegrees: -90, azimuthDegrees: nil), key: "nadir"),
    ]

    /// At a geographic pole, longitude defines a plotting meridian instead of geographic north.
    private static func meridianDirection(_ direction: EquatorialDirection, latitude: Double,
                                          sidereal: Double) throws -> HorizonDirection {
        guard let result = HorizontalCoordinates.geometric(
            rightAscension: direction.rightAscensionDegrees * radians,
            declination: direction.declinationDegrees * radians,
            latitude: latitude * radians, localSiderealTime: sidereal * radians) else {
            throw AstronomyError.invalidCoordinates
        }
        let altitude = result.altitude / radians
        return try HorizonDirection(altitudeDegrees: altitude,
                                    azimuthDegrees: abs(altitude) == 90 ? nil : result.azimuth.map { $0 / radians })
    }

    private static func equatorialGrid(latitude: Double, sidereal: Double) throws -> [SkyStroke] {
        func sample(ra: Int, dec: Int) throws -> HorizonDirection {
            let direction = try EquatorialDirection(rightAscensionDegrees: Double(ra), declinationDegrees: Double(dec))
            return try meridianDirection(direction, latitude: latitude, sidereal: sidereal)
        }
        let meridians = try stride(from: 0, to: 360, by: 30).map { ra in
            try SkyStroke(kind: .equatorial, directions: stride(from: -90, through: 90, by: 3).map {
                try sample(ra: ra, dec: $0)
            })
        }
        let parallels = try stride(from: -60, through: 60, by: 30).map { dec in
            try SkyStroke(kind: .equatorial, directions: stride(from: 0, through: 360, by: 3).map {
                try sample(ra: $0, dec: dec)
            })
        }
        return meridians + parallels
    }
}
