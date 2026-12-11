import Foundation

public struct CatalogAstrometry: Equatable, Sendable {
    public let id: NavigationID
    public let kind: CatalogObjectKind
    public let frame: String?
    public let epoch: String?
    public let rightAscensionDegrees: Double?
    public let declinationDegrees: Double?
    public let motionRAMasPerYear: Double?
    public let motionDecMasPerYear: Double?
    public let motionRAConvention: String?
    public let parallaxMas: Double?
    public let distance: Double?
    public let distanceUnit: String?
    public let distanceUncertainty: Double?
    public let sourceID: String
    public let sourceVersion: String

    /// Catalog v1 keeps missing fields and unknown units explicit. Source metadata must identify the RA motion convention.
    public func stellarInput() throws -> StellarAstrometry {
        guard kind == .star || kind == .deepSky else { throw AstronomyError.unsupportedTarget }
        guard let rightAscensionDegrees, let declinationDegrees, let frame, let epoch else {
            throw AstronomyError.missingCatalogData
        }
        guard frame == "ICRS", epoch.hasPrefix("J"), let year = Double(epoch.dropFirst()) else {
            throw AstronomyError.unsupportedFrame
        }
        let properMotion: ProperMotion?
        if let ra = motionRAMasPerYear, let dec = motionDecMasPerYear {
            let convention: ProperMotion.RightAscensionConvention?
            switch motionRAConvention {
            case "mu-alpha-cos-delta": convention = .tangentPlaneCosDeclination
            case "d-alpha-dt": convention = .coordinateRate
            default: convention = nil
            }
            properMotion = try convention.map { try ProperMotion(raMasPerYear: ra, decMasPerYear: dec, convention: $0) }
        } else {
            properMotion = nil
        }
        let distanceParsecs: Double?
        switch distanceUnit {
        case "pc": distanceParsecs = distance
        case "au": distanceParsecs = distance.map { $0 / 206_264.80624709636 }
        case "ly": distanceParsecs = distance.map { $0 / 3.261563777 }
        default: distanceParsecs = nil
        }
        return try StellarAstrometry(id: id, icrs: EquatorialDirection(rightAscensionDegrees: rightAscensionDegrees,
            declinationDegrees: declinationDegrees), epochJulianYearTT: year, properMotion: properMotion,
            parallaxMas: parallaxMas, distanceParsecs: distanceParsecs, provenance: "\(sourceID)@\(sourceVersion)")
    }
}

public struct CatalogMovingModel: Equatable, Sendable {
    public let id: NavigationID
    public let model: String
    public let reference: String
    public let frame: String?
    public let epoch: String?
    public let timeScale: String?
    public let validFromUTC: Date?
    public let validUntilUTC: Date?
    public let sourceID: String
    public let sourceVersion: String

    public func availability(at date: Date) -> OrbitAvailability {
        guard date.timeIntervalSince1970.isFinite else { return .calculationFailed }
        guard let validFromUTC, let validUntilUTC else { return .missing }
        guard date >= validFromUTC, date < validUntilUTC else { return .expired }
        return .unsupported
    }
}
