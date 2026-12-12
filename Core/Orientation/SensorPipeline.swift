import Foundation

public enum SensorQuality: String, Sendable {
    case good, calibrationRecommended, limited, suspectedInterference, unknownReference
    case waiting, stale, unsupported, permissionDenied, error, manual

    public var permitsAlignment: Bool {
        self == .good || self == .limited || self == .unknownReference
    }
}

public enum MagneticCalibration: String, Sendable {
    case unavailable, low, medium, high
}

public enum LocationAccess: String, Sendable {
    case notDetermined, unavailable, denied, reduced, full

    public var authorized: Bool { self == .reduced || self == .full }
}

public struct SensorAvailability: Equatable, Sendable {
    public let motion, gyroscope, accelerometer, magnetometer, heading: Bool
    public let frames: Set<MotionReferenceFrame>

    public init(motion: Bool, gyroscope: Bool, accelerometer: Bool, magnetometer: Bool,
                heading: Bool, frames: Set<MotionReferenceFrame>) {
        self.motion = motion
        self.gyroscope = gyroscope
        self.accelerometer = accelerometer
        self.magnetometer = magnetometer
        self.heading = heading
        self.frames = frames
    }

    public func frame(locationAccess: LocationAccess, hasFreshTrueHeading: Bool) -> MotionReferenceFrame? {
        guard motion else { return nil }
        let supported = magnetometer ? frames : frames.intersection([.relative])
        return MotionReferenceFrame.preferred(in: supported,
            trueNorthReady: heading && locationAccess.authorized && hasFreshTrueHeading)
    }
}

public struct HeadingObservation: Equatable, Sendable {
    public let magneticDegrees: Double
    public let trueDegrees: Double?
    public let accuracyDegrees: Double
    public let timestamp: Date

    public init?(magneticDegrees: Double, trueDegrees: Double, accuracyDegrees: Double, timestamp: Date) {
        guard (0..<360).contains(magneticDegrees), (0...180).contains(accuracyDegrees),
              timestamp.timeIntervalSince1970.isFinite else { return nil }
        self.magneticDegrees = magneticDegrees
        self.trueDegrees = (0..<360).contains(trueDegrees) ? trueDegrees : nil
        self.accuracyDegrees = accuracyDegrees
        self.timestamp = timestamp
    }

    public func isFresh(at now: Date) -> Bool { (-1...15).contains(now.timeIntervalSince(timestamp)) }
}

public struct OrientationUncertainty: Equatable, Sendable {
    /// OS-provided heading accuracy, separate from the full 3D pose and app quality heuristics.
    public let operatingSystemHeadingDegrees: Double?
    public let magnetometerCalibration: MagneticCalibration
    public let independentPointingBoundDegrees: Double? = nil
}

public struct OrientationSample: Equatable, Sendable {
    public let pose: DevicePose
    public let timestamp: TimeInterval
    public let angularSpeedRadians: Double
    public let userAccelerationG: Double
    public let magneticMicrotesla: Double?
    public let calibration: MagneticCalibration

    public init(pose: DevicePose, timestamp: TimeInterval, angularSpeedRadians: Double,
                userAccelerationG: Double, magneticMicrotesla: Double?, calibration: MagneticCalibration) {
        self.pose = pose
        self.timestamp = timestamp
        self.angularSpeedRadians = angularSpeedRadians
        self.userAccelerationG = userAccelerationG
        self.magneticMicrotesla = magneticMicrotesla
        self.calibration = calibration
    }
}

public struct SensorReading: Equatable, Sendable {
    public let pose: DevicePose
    public let quality: SensorQuality
    public let uncertainty: OrientationUncertainty
    public let timestamp: TimeInterval
    public let sampleRateHz: Double?
    public let sampleAgeSeconds: Double
}

/// Core Motion already fuses the sensors. This filter smooths that rotation and guards against discontinuities.
public struct OrientationFilter: Sendable {
    public static let staleAfter: TimeInterval = 1
    public private(set) var last: SensorReading?
    private var raw: OrientationSample?
    private var lastSeenTimestamp: TimeInterval?
    private var pending: OrientationSample?
    private var magneticBaseline: Double?
    private var interference = false
    private var recoveryFrames = 0

    public init() {}

    public func status(now: TimeInterval) -> SensorQuality {
        guard let last else { return .waiting }
        return (0...Self.staleAfter).contains(now - last.timestamp) ? last.quality : .stale
    }

    public mutating func ingest(_ sample: OrientationSample, now: TimeInterval,
                                heading: HeadingObservation? = nil) -> SensorReading? {
        let age = now - sample.timestamp
        guard sample.timestamp >= 0, (-0.02...Self.staleAfter).contains(age),
              sample.angularSpeedRadians.isFinite, sample.angularSpeedRadians >= 0,
              sample.userAccelerationG.isFinite, sample.userAccelerationG >= 0,
              sample.magneticMicrotesla.map({ $0.isFinite && $0 >= 0 }) ?? true,
              sample.timestamp > (lastSeenTimestamp ?? -1),
              raw.map({ $0.pose.reference == sample.pose.reference }) ?? true else { return nil }
        lastSeenTimestamp = sample.timestamp
        let gap = sample.timestamp - (raw?.timestamp ?? sample.timestamp)
        let previous = gap > Self.staleAfter ? nil : last
        let jump = raw?.pose.deviceToLocal.separationDegrees(from: sample.pose.deviceToLocal) ?? 0
        let observedTurn = sample.angularSpeedRadians * min(0.2, gap) / radians
        if previous != nil, jump > max(24, 3 * observedTurn + 8) {
            // A single discontinuity cannot replace the displayed pose. Confirm a new attitude on a later sample.
            let agrees = pending.map {
                sample.timestamp - $0.timestamp < 0.3 &&
                sample.pose.deviceToLocal.separationDegrees(from: $0.pose.deviceToLocal) < 10
            } ?? false
            if !agrees { pending = sample; return nil }
        }
        pending = nil
        let magnetic = sample.pose.reference == .magneticNorth || sample.pose.reference == .trueNorth
        if magnetic { updateInterference(field: sample.magneticMicrotesla, jump: jump, expectedTurn: observedTurn,
                                         poorHeading: (heading?.accuracyDegrees ?? 0) > 30, hadPrevious: previous != nil) }
        let quality: SensorQuality
        if interference { quality = .suspectedInterference }
        else if magnetic && (sample.calibration == .unavailable || sample.calibration == .low) {
            quality = .calibrationRecommended
        } else if sample.pose.reference == .relative || sample.pose.reference == .unknown { quality = .unknownReference }
        else if sample.calibration == .medium || (heading?.accuracyDegrees ?? 0) > 15 || sample.userAccelerationG > 0.5 {
            quality = .limited
        } else { quality = .good }

        let rotation = sample.pose.deviceToLocal
        let smoothed: OrientationQuaternion
        if let previous {
            let timeConstant = sample.angularSpeedRadians > 0.35 ? 0.035 : 0.16
            let alpha = 1 - exp(-gap / timeConstant)
            if interference { smoothed = previous.pose.deviceToLocal }
            else { smoothed = (try? previous.pose.deviceToLocal.interpolated(to: rotation, fraction: alpha)) ?? rotation }
        } else { smoothed = rotation }
        let reading = SensorReading(pose: DevicePose(deviceToLocal: smoothed, reference: sample.pose.reference),
            quality: quality, uncertainty: OrientationUncertainty(operatingSystemHeadingDegrees: heading?.accuracyDegrees,
                magnetometerCalibration: sample.calibration),
            timestamp: sample.timestamp, sampleRateHz: (0...1).contains(gap) && gap > 0 ? 1/gap : nil,
            sampleAgeSeconds: max(0, age))
        last = reading
        raw = sample
        return reading
    }

    private mutating func updateInterference(field: Double?, jump: Double, expectedTurn: Double,
                                             poorHeading: Bool, hadPrevious: Bool) {
        let changed = field.flatMap { value in magneticBaseline.map { abs(value - $0) > 25 } } ?? false
        let inconsistent = hadPrevious && jump > max(16, expectedTurn * 3 + 8)
        if (changed && (poorHeading || inconsistent)) || (inconsistent && poorHeading) {
            interference = true
            recoveryFrames = 0
        } else if interference {
            recoveryFrames = changed ? 0 : recoveryFrames + 1
            if recoveryFrames >= 12 { interference = false }
        }
        if !interference, let field { magneticBaseline = magneticBaseline.map { $0 * 0.98 + field * 0.02 } ?? field }
    }
}

/// One generation owns live inputs. Delayed callbacks cannot enter the next session.
public struct SensorSession: Sendable {
    public private(set) var generation: UUID?
    public private(set) var frame: MotionReferenceFrame?
    public private(set) var filter = OrientationFilter()

    public init() {}

    @discardableResult
    public mutating func reconcile(visible: Bool, foreground: Bool, manual: Bool,
                                   desiredFrame: MotionReferenceFrame?) -> UUID? {
        let requested = visible && foreground && !manual ? desiredFrame : nil
        if frame != requested {
            frame = requested
            generation = requested == nil ? nil : UUID()
            filter = OrientationFilter()
        }
        return generation
    }

    public mutating func ingest(_ sample: OrientationSample, generation: UUID, now: TimeInterval,
                                heading: HeadingObservation? = nil) -> SensorReading? {
        guard generation == self.generation, sample.pose.reference == frame?.heading else { return nil }
        return filter.ingest(sample, now: now, heading: heading)
    }
}
