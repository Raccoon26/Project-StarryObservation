public struct ImageDimensions: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let pixelCount: Int

    public init?(width: Int, height: Int) {
        let (count, overflow) = width.multipliedReportingOverflow(by: height)
        guard width > 0, height > 0, !overflow else { return nil }
        self.width = width
        self.height = height
        pixelCount = count
    }

    public static func largest(in dimensions: [Self]) -> Self? {
        dimensions.max {
            ($0.pixelCount, $0.width, $0.height) < ($1.pixelCount, $1.width, $1.height)
        }
    }
}

public enum ShutterSuppression: Equatable, Sendable {
    case unavailableOnOS
    case unsupported
    case supported
}

public struct PhotoDelivery: Equatable, Sendable {
    public let requestedMaximum: ImageDimensions
    public let encodedDimensions: ImageDimensions
    public let resolvedDimensions: ImageDimensions?

    public init(
        requestedMaximum: ImageDimensions,
        encodedDimensions: ImageDimensions,
        resolvedDimensions: ImageDimensions? = nil
    ) {
        self.requestedMaximum = requestedMaximum
        self.encodedDimensions = encodedDimensions
        self.resolvedDimensions = resolvedDimensions
    }

    public var matchesRequest: Bool { requestedMaximum == encodedDimensions }
}
