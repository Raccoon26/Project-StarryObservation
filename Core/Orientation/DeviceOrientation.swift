import Foundation

public enum MotionReferenceFrame: String, CaseIterable, Hashable, Sendable {
    case trueNorth, magneticNorth, correctedRelative, relative

    public var heading: HeadingReference {
        switch self {
        case .trueNorth: .trueNorth
        case .magneticNorth: .magneticNorth
        case .correctedRelative, .relative: .relative
        }
    }

    public static func preferred(in available: Set<Self>, trueNorthReady: Bool) -> Self? {
        if trueNorthReady && available.contains(.trueNorth) { return .trueNorth }
        return [Self.magneticNorth, .correctedRelative, .relative].first(where: available.contains)
    }
}

public enum HeadingReference: String, Sendable {
    case trueNorth, magneticNorth, relative, manual, manuallyAligned, unknown

    var canCompareToTrueNorth: Bool {
        self == .trueNorth || self == .manual || self == .manuallyAligned
    }
}

public enum ScreenOrientation: String, CaseIterable, Sendable {
    case portrait, landscapeLeft, landscapeRight, portraitUpsideDown

    /// Angles rotate a screen-portrait vector into fixed physical device axes.
    public var screenToDevice: OrientationQuaternion {
        switch self {
        case .portrait: .identity
        case .landscapeLeft: try! OrientationQuaternion(axis: SIMD3(0,0,1), radians: .pi/2)
        case .landscapeRight: try! OrientationQuaternion(axis: SIMD3(0,0,1), radians: -.pi/2)
        case .portraitUpsideDown: try! OrientationQuaternion(axis: SIMD3(0,0,1), radians: .pi)
        }
    }
}

public struct DevicePose: Equatable, Sendable {
    /// Maps fixed device axes (+X right, +Y top, +Z out of screen) into the labeled local frame.
    public let deviceToLocal: OrientationQuaternion
    public let reference: HeadingReference

    public init(deviceToLocal: OrientationQuaternion, reference: HeadingReference) {
        self.deviceToLocal = deviceToLocal
        self.reference = reference
    }

    /// Core Motion reports reference-to-device. Reference axes are north/west/up (or an arbitrary origin).
    /// Check its direction against measured gravity before accepting an attitude.
    public init(coreMotionReferenceToDevice attitude: OrientationQuaternion, gravity: SIMD3<Double>,
                frame: MotionReferenceFrame) throws {
        let expected = attitude.rotate(SIMD3(0,0,-1))
        guard dot(expected, try orientationUnit(gravity)) >= cos(10 * radians) else {
            throw OrientationError.invalidRotation
        }
        let nwuToEnu = try OrientationQuaternion(axis: SIMD3(0,0,1), radians: .pi/2)
        self.init(deviceToLocal: nwuToEnu * attitude.inverse, reference: frame.heading)
    }

    public var rearAxis: SIMD3<Double> { deviceToLocal.rotate(SIMD3(0,0,-1)) }
    public var screenNormal: SIMD3<Double> { -rearAxis }
    public func screenTop(_ orientation: ScreenOrientation) -> SIMD3<Double> {
        (deviceToLocal * orientation.screenToDevice).rotate(SIMD3(0,1,0))
    }

    public var pointing: HorizonDirection {
        // A normalized internal quaternion always produces a finite unit ray, including poles.
        try! Self.horizon(from: rearAxis)
    }

    public static func horizon(from vector: SIMD3<Double>) throws -> HorizonDirection {
        let unit = try orientationUnit(vector)
        let horizontal = hypot(unit.x, unit.y)
        return try HorizonDirection(altitudeDegrees: atan2(unit.z, horizontal) / radians,
            azimuthDegrees: horizontal < 1e-12 ? nil : atan2(unit.x, unit.y) / radians)
    }

    public static func localVector(_ horizon: HorizonDirection) throws -> SIMD3<Double> {
        if abs(horizon.altitudeDegrees) == 90 { return SIMD3(0,0,horizon.altitudeDegrees.sign == .minus ? -1 : 1) }
        guard let azimuth = horizon.azimuthDegrees else { throw OrientationError.invalidDirection }
        let az = azimuth * radians, alt = horizon.altitudeDegrees * radians
        return SIMD3(sin(az)*cos(alt),cos(az)*cos(alt),sin(alt))
    }

    /// A physical direction in screen axes. Caller owns actual projection, field of view and camera calibration.
    public func screenDirection(of horizon: HorizonDirection, orientation: ScreenOrientation) throws -> SIMD3<Double> {
        guard reference.canCompareToTrueNorth else { throw OrientationError.incompatibleReference }
        return (deviceToLocal * orientation.screenToDevice).inverse.rotate(try Self.localVector(horizon))
    }
}

public struct ManualOrientation: Equatable, RawRepresentable, Sendable {
    public let azimuthDegrees: Double
    public let altitudeDegrees: Double

    public init(azimuthDegrees: Double, altitudeDegrees: Double) throws {
        guard azimuthDegrees.isFinite, (-90...90).contains(altitudeDegrees) else {
            throw OrientationError.invalidDirection
        }
        self.azimuthDegrees = normalizedTurn(azimuthDegrees)
        self.altitudeDegrees = altitudeDegrees
    }

    public static let initial = try! Self(azimuthDegrees: 0, altitudeDegrees: 0)

    /// One versioned preference stores both angles together. Location and sensor calibration are separate.
    public init?(rawValue: String) {
        let fields = rawValue.split(separator: "|", omittingEmptySubsequences: false)
        guard fields.count == 3, fields[0] == "1", let azimuth = Double(fields[1]), let altitude = Double(fields[2]),
              let value = try? Self(azimuthDegrees: azimuth, altitudeDegrees: altitude) else { return nil }
        self = value
    }

    public var rawValue: String { "1|\(azimuthDegrees)|\(altitudeDegrees)" }

    public func moving(azimuth: Double, altitude: Double) throws -> Self {
        guard azimuth.isFinite, altitude.isFinite else { throw OrientationError.invalidDirection }
        return try Self(azimuthDegrees: azimuthDegrees + normalizedTurn(azimuth),
                        altitudeDegrees: max(-90, min(90, altitudeDegrees + altitude)))
    }

    public var pose: DevicePose {
        let az = azimuthDegrees * radians, alt = altitudeDegrees * radians
        let right = SIMD3(cos(az), -sin(az), 0)
        let back = -SIMD3(sin(az)*cos(alt),cos(az)*cos(alt),sin(alt))
        return DevicePose(deviceToLocal: try! OrientationQuaternion(columns: (right, cross(back,right), back)),
                          reference: .manual)
    }
}

public struct CalibrationContext: Equatable, Sendable {
    public let generation: UUID
    public let frame: MotionReferenceFrame
    public let orientation: ScreenOrientation
    public let observerRevision: UUID

    public init(generation: UUID, frame: MotionReferenceFrame, orientation: ScreenOrientation, observerRevision: UUID) {
        self.generation = generation
        self.frame = frame
        self.orientation = orientation
        self.observerRevision = observerRevision
    }
}

public struct DirectionCalibration: Equatable, Sendable {
    private let rotation: OrientationQuaternion
    private let context: CalibrationContext
    private let created: TimeInterval

    public init(pose: DevicePose, alignedWith direction: ManualOrientation,
                context: CalibrationContext, uptime: TimeInterval) throws {
        guard uptime.isFinite, uptime >= 0, pose.reference == context.frame.heading else {
            throw OrientationError.incompatibleReference
        }
        rotation = try .aligning(pose.rearAxis, to: direction.pose.rearAxis)
        self.context = context
        created = uptime
    }

    public func applying(to pose: DevicePose, context: CalibrationContext, now: TimeInterval,
                         quality: SensorQuality) -> DevicePose? {
        guard self.context == context, pose.reference == context.frame.heading, (0...300).contains(now-created),
              quality.permitsAlignment else { return nil }
        return DevicePose(deviceToLocal: rotation * pose.deviceToLocal, reference: .manuallyAligned)
    }
}

/// Geometry and sensor uncertainty remain independent. No result certifies optical safety.
public enum SolarPointingState: Equatable, Sendable {
    case directOrNearSun, uncertain, outsideReviewCone

    public static func evaluate(pose: DevicePose, sun: HorizonDirection, independentBoundDegrees: Double?) -> Self {
        guard pose.reference.canCompareToTrueNorth, let ray = try? DevicePose.localVector(sun) else { return .uncertain }
        let separation = sphericalSeparation(pose.rearAxis, ray)
        if separation <= 15 { return .directOrNearSun }
        guard let bound = independentBoundDegrees, (0...180).contains(bound) else { return .uncertain }
        return separation <= 15 + bound ? .directOrNearSun : .outsideReviewCone
    }
}
