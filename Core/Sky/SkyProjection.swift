import Foundation

public enum SkyProjectionKind: String, CaseIterable, Codable, Sendable {
    case perspective, stereographic
}

public struct SkyPoint: Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct SkySegment: Equatable, Sendable {
    public let start: SkyPoint
    public let end: SkyPoint
}

/// Field of view is measured across the shorter screen edge.
public struct SkyViewport: Equatable, Sendable {
    public static let fieldOfViewRange = 15.0...160.0

    public let width: Double
    public let height: Double
    public let fieldOfView: Double
    public let kind: SkyProjectionKind
    private let screenRight: SIMD3<Double>
    private let screenUp: SIMD3<Double>
    private let scale: Double
    let viewingAxis: SIMD3<Double>
    let cornerRadius: Double
    private let strokeCutoff: Double

    public init?(width: Double, height: Double, fieldOfView: Double, kind: SkyProjectionKind,
                 pose: DevicePose, screen: ScreenOrientation = .portrait) {
        guard width.isFinite, height.isFinite, width > 0, height > 0,
              Self.fieldOfViewRange.contains(fieldOfView), pose.reference.canCompareToTrueNorth else { return nil }
        let angle = fieldOfView * .pi / 360
        let edgeRadius = kind == .perspective ? tan(angle) : tan(angle / 2)
        let screenToWorld = pose.deviceToLocal * screen.screenToDevice
        let scale = min(width, height) / (2 * edgeRadius)
        guard scale.isFinite, scale > 0 else { return nil }
        let corner = hypot(width / 2, height / 2) / scale
        self.width = width
        self.height = height
        self.fieldOfView = fieldOfView
        self.kind = kind
        self.scale = scale
        viewingAxis = screenToWorld.rotate(SIMD3(0, 0, -1))
        screenRight = screenToWorld.rotate(SIMD3(1, 0, 0))
        screenUp = screenToWorld.rotate(SIMD3(0, 1, 0))
        let radius = kind == .perspective ? atan(corner) : 2 * atan(corner)
        cornerRadius = radius
        strokeCutoff = cos(min(.pi, radius + .pi / 90 + 1e-9))
    }

    public func project(_ direction: HorizonDirection) -> SkyPoint? {
        guard let ray = try? DevicePose.localVector(direction) else { return nil }
        return project(ray)
    }

    func project(_ ray: SIMD3<Double>) -> SkyPoint? {
        guard let point = projected(ray), contains(point) else { return nil }
        return point
    }

    func contains(_ point: SkyPoint) -> Bool {
        point.x >= 0 && point.x <= width && point.y >= 0 && point.y <= height
    }

    private func projected(_ ray: SIMD3<Double>) -> SkyPoint? {
        let forward = dot(ray, viewingAxis)
        let depth = kind == .perspective ? forward : 1 + forward
        guard depth > 1e-8 else { return nil }
        let divisor = scale / depth
        return SkyPoint(x: width / 2 + dot(ray, screenRight) * divisor,
                        y: height / 2 - dot(ray, screenUp) * divisor)
    }

    /// Clips short, already sampled spherical strokes to the viewport.
    func segment(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SkySegment? {
        guard max(dot(a, viewingAxis), dot(b, viewingAxis)) >= strokeCutoff,
              let first = projected(a), let last = projected(b) else { return nil }
        let dx = last.x - first.x, dy = last.y - first.y
        var lo = 0.0, hi = 1.0
        for (p, q) in [(-dx, first.x), (dx, width - first.x), (-dy, first.y), (dy, height - first.y)] {
            if p == 0 {
                if q < 0 { return nil }
            } else if p < 0 {
                lo = max(lo, q / p)
            } else {
                hi = min(hi, q / p)
            }
        }
        guard lo <= hi else { return nil }
        return SkySegment(start: SkyPoint(x: first.x + lo * dx, y: first.y + lo * dy),
                          end: SkyPoint(x: first.x + hi * dx, y: first.y + hi * dy))
    }
}

/// Chooses a true-north projection only for fresh usable orientation or a manual reference.
public enum SkyDirection {
    public static func trackedPose(_ pose: DevicePose?, quality: SensorQuality, manual: Bool) -> DevicePose? {
        guard !manual, quality.permitsAlignment, let pose, pose.reference.canCompareToTrueNorth else { return nil }
        return pose
    }
}

public struct SkyPreferences: RawRepresentable, Equatable, Sendable {
    public var fieldOfView: Double
    public var projection: SkyProjectionKind
    public var belowHorizon: Bool
    public var grid: Bool
    public var labels: Bool
    public var magnitudeLimit: Double
    public var categories: Set<SkyCategory>

    public init() {
        fieldOfView = 100
        projection = .stereographic
        belowHorizon = true
        grid = true
        labels = true
        magnitudeLimit = 6
        categories = Set(SkyCategory.allCases)
    }

    public init?(rawValue: String) {
        let p = rawValue.split(separator: "|", omittingEmptySubsequences: false)
        guard p.count == 8, p[0] == "1", let fov = Double(p[1]), SkyViewport.fieldOfViewRange.contains(fov),
              let projection = SkyProjectionKind(rawValue: String(p[2])),
              let below = Bool(String(p[3])), let grid = Bool(String(p[4])), let labels = Bool(String(p[5])),
              let magnitude = Double(p[6]), (-2...12).contains(magnitude) else { return nil }
        let ids = p[7].split(separator: ",")
        let categories = ids.compactMap { SkyCategory(rawValue: String($0)) }
        guard ids.count == categories.count, Set(categories).count == categories.count else { return nil }
        fieldOfView = fov
        self.projection = projection
        belowHorizon = below
        self.grid = grid
        self.labels = labels
        magnitudeLimit = magnitude
        self.categories = Set(categories)
    }

    public var rawValue: String {
        ["1", String(fieldOfView), projection.rawValue, String(belowHorizon), String(grid), String(labels),
         String(magnitudeLimit), categories.map(\.rawValue).sorted().joined(separator: ",")].joined(separator: "|")
    }

    public func zoomed(by factor: Double) -> Self {
        guard factor.isFinite, factor > 0 else { return self }
        var result = self
        let range = SkyViewport.fieldOfViewRange
        result.fieldOfView = max(range.lowerBound, min(range.upperBound, fieldOfView / factor))
        return result
    }
}
