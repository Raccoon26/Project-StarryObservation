public enum AdRoute: Equatable, Sendable {
    case home, encyclopediaList, recordsList, protected
}

public enum AdEntitlement: Equatable, Sendable {
    case unresolved, pending, verifiedAdSupported, verifiedAdFree
}

public struct BannerContext: Sendable {
    public var route: AdRoute = .protected
    public var entitlement: AdEntitlement = .unresolved
    public var isOnline = false
    public var hasConsent = false
    public var isNightRed = false
    public var isEducationOrEvent = false
    public var hasProtectedActivity = false
    public var hasSpace = false

    public init() {}

    public var mayAccessSDK: Bool {
        switch route {
        case .protected: return false
        case .home, .encyclopediaList, .recordsList:
            return entitlement == .verifiedAdSupported && isOnline && hasConsent &&
                !isNightRed && !isEducationOrEvent && !hasProtectedActivity && hasSpace
        }
    }

    public func mayShowBanner(hasFill: Bool) -> Bool {
        mayAccessSDK && hasFill
    }
}

public protocol AdRemovalPurchasing: Sendable {
    func currentEntitlement() async -> AdEntitlement
    func restore() async throws -> AdEntitlement
    func purchase() async throws -> AdEntitlement
}
