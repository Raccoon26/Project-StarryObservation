import Foundation
import Testing
@testable import StarryCore

@Suite("DEV-06 independent orientation geometry")
struct OrientationGeometryTests {
    @Test func rotatesAndInvertsKnownAxisVectors() throws {
        let q = try OrientationQuaternion(x: 0, y: 0, z: Double.greatestFiniteMagnitude,
                                          w: Double.greatestFiniteMagnitude)
        try expectVector(q.rotate(SIMD3(1,0,0)), SIMD3(0,1,0))
        try expectVector(q.inverse.rotate(SIMD3(0,1,0)), SIMD3(1,0,0))
        let pitch = try OrientationQuaternion(axis: SIMD3(1,0,0), radians: .pi/2)
        try expectVector((q * pitch).rotate(SIMD3(0,0,1)), SIMD3(1,0,0))
        #expect(abs(q.separationDegrees(from: .identity) - 90) < 1e-10)
    }

    @Test func rejectsCorruptedNumbersAndReflectionMatrices() throws {
        #expect(throws: OrientationError.invalidRotation) { try OrientationQuaternion(x: .nan, y: 0, z: 0, w: 1) }
        #expect(throws: OrientationError.invalidRotation) { try OrientationQuaternion(x: .infinity, y: 0, z: 0, w: 1) }
        #expect(throws: OrientationError.invalidRotation) { try OrientationQuaternion(x: 0, y: 0, z: 0, w: 0) }
        #expect(throws: OrientationError.invalidVector) { try OrientationQuaternion(axis: .zero, radians: 1) }
        #expect(throws: OrientationError.invalidVector) { try DevicePose.horizon(from: .zero) }
        #expect(throws: OrientationError.invalidVector) { try DevicePose.horizon(from: SIMD3(0,.infinity,1)) }
        #expect(throws: OrientationError.invalidRotation) {
            try OrientationQuaternion(columns: (SIMD3(1,0,0), SIMD3(0,1,0), SIMD3(0,0,-1)))
        }
        #expect(throws: OrientationError.invalidRotation) {
            try OrientationQuaternion(columns: (SIMD3(1,0,0), SIMD3(0.1,1,0), SIMD3(0,0,1)))
        }
        let tiny = try OrientationQuaternion(x: 0, y: 0, z: 0, w: .leastNonzeroMagnitude)
        #expect(tiny == .identity)
    }

    @Test func matrixRoundTripsAndShortestInterpolation() throws {
        for axis: SIMD3<Double> in [SIMD3(1,0,0), SIMD3(0,1,0), SIMD3(0,0,1), SIMD3(2,4,3)] {
            for angle in [0.0, 0.1, Double.pi/2, .pi, .pi*1.7] {
                let q = try OrientationQuaternion(axis: axis, radians: angle)
                let returned = try OrientationQuaternion(columns: q.columns)
                #expect(q.separationDegrees(from: returned) < 1e-10)
                let negative = try OrientationQuaternion(x: -q.vector.x, y: -q.vector.y, z: -q.vector.z, w: -q.scalar)
                #expect(q.separationDegrees(from: negative) < 1e-10)
                #expect(try q.interpolated(to: negative, fraction: 0.5).separationDegrees(from: q) < 1e-10)
            }
        }
        let a = try OrientationQuaternion(axis: SIMD3(0,0,1), radians: 359 * .pi/180)
        let b = try OrientationQuaternion(axis: SIMD3(0,0,1), radians: .pi/180)
        #expect(try a.interpolated(to: b, fraction: 0.5).separationDegrees(from: .identity) < 1e-10)
        #expect(throws: OrientationError.invalidRotation) { try a.interpolated(to: b, fraction: .nan) }
    }

    @Test func coreMotionGravityAndKnownRearCameraAxes() throws {
        let faceUp = try DevicePose(coreMotionReferenceToDevice: .identity, gravity: SIMD3(0,0,-1), frame: .trueNorth)
        #expect(faceUp.pointing.altitudeDegrees == -90 && faceUp.pointing.azimuthDegrees == nil)
        try expectVector(faceUp.screenNormal, SIMD3(0,0,1))
        let faceDown = try DevicePose(coreMotionReferenceToDevice: OrientationQuaternion(axis: SIMD3(1,0,0), radians: .pi),
                                      gravity: SIMD3(0,0,1), frame: .magneticNorth)
        #expect(faceDown.pointing.altitudeDegrees == 90 && faceDown.pointing.azimuthDegrees == nil)
        let e = try OrientationQuaternion(axis: SIMD3(1,0,0), radians: .pi/2)
        let east = try DevicePose(coreMotionReferenceToDevice: e, gravity: SIMD3(0,1,0), frame: .trueNorth)
        #expect(abs((east.pointing.azimuthDegrees ?? 0) - 90) < 1e-10)
        #expect(abs(east.pointing.altitudeDegrees) < 1e-10)
        let n = try OrientationQuaternion(axis: SIMD3(0,1,0), radians: .pi/2)
        let north = try DevicePose(coreMotionReferenceToDevice: n, gravity: SIMD3(-1,0,0), frame: .trueNorth)
        try expectVector(north.rearAxis, SIMD3(0,1,0))
        #expect(throws: OrientationError.invalidRotation) {
            try DevicePose(coreMotionReferenceToDevice: e, gravity: SIMD3(0,-1,0), frame: .trueNorth)
        }
    }

    @Test func screenAxesKeepPhysicalRearAxisAndDoNotMirror() throws {
        let north = ManualOrientation.initial.pose
        for (orientation, top) in [(ScreenOrientation.portrait, SIMD3<Double>(0,0,1)),
                                    (.landscapeLeft, SIMD3(-1,0,0)), (.landscapeRight, SIMD3(1,0,0)),
                                    (.portraitUpsideDown, SIMD3(0,0,-1))] {
            try expectVector(north.screenTop(orientation), top)
            try expectVector(north.screenDirection(of: north.pointing, orientation: orientation), SIMD3(0,0,-1))
        }
        let east = try HorizonDirection(altitudeDegrees: 0, azimuthDegrees: 90)
        try expectVector(north.screenDirection(of: east, orientation: .portrait), SIMD3(1,0,0))
        try expectVector(north.screenDirection(of: east, orientation: .landscapeLeft), SIMD3(0,-1,0))
        #expect(throws: OrientationError.incompatibleReference) {
            try DevicePose(deviceToLocal: .identity, reference: .magneticNorth)
                .screenDirection(of: east, orientation: .portrait)
        }
    }

    @Test func manualDirectionsAndAstronomyDoNotChangeEachOther() throws {
        let wrapped = try ManualOrientation(azimuthDegrees: -1, altitudeDegrees: 89).moving(azimuth: 2, altitude: 10)
        #expect(wrapped.azimuthDegrees == 1 && wrapped.altitudeDegrees == 90)
        #expect(wrapped.pose.pointing.azimuthDegrees == nil)
        #expect(throws: OrientationError.invalidDirection) { try ManualOrientation(azimuthDegrees: 0, altitudeDegrees: 91) }
        let time = try AstronomyTime.utc(year: 2026, month: 6, day: 21, hour: 2)
        let observer = try ObserverLocation(latitudeDegrees: 35, longitudeDegrees: 139)
        let result = try OfflineAstronomy.position(of: .sun, at: time, observer: observer)
        let horizon = try #require(result.airlessHorizon)
        let manual = try ManualOrientation(azimuthDegrees: #require(horizon.azimuthDegrees),
                                           altitudeDegrees: horizon.altitudeDegrees)
        try expectVector(manual.pose.screenDirection(of: horizon, orientation: .portrait), SIMD3(0,0,-1))
        #expect(try OfflineAstronomy.position(of: .sun, at: time, observer: observer) == result)
        #expect(SolarPointingState.evaluate(pose: manual.pose, sun: horizon, independentBoundDegrees: nil) == .directOrNearSun)
        let away = try ManualOrientation(azimuthDegrees: manual.azimuthDegrees + 180, altitudeDegrees: -manual.altitudeDegrees)
        #expect(SolarPointingState.evaluate(pose: away.pose, sun: horizon, independentBoundDegrees: nil) == .uncertain)
        #expect(SolarPointingState.evaluate(pose: away.pose, sun: horizon, independentBoundDegrees: 1) == .outsideReviewCone)
    }

    @Test func manualDirectionPreferenceUsesOneValidatedRecord() throws {
        let direction = try ManualOrientation(azimuthDegrees: 359.75, altitudeDegrees: -22.125)
        #expect(ManualOrientation(rawValue: direction.rawValue) == direction)
        #expect(ManualOrientation(rawValue: "1|10|90.1") == nil)
        #expect(ManualOrientation(rawValue: "1|nan|0") == nil)
        #expect(ManualOrientation(rawValue: "2|10|3") == nil)
        #expect(ManualOrientation(rawValue: "1|10") == nil)
    }

    @Test func alignmentExpiresAcrossContextAndQualityChanges() throws {
        let original = DevicePose(deviceToLocal: ManualOrientation.initial.pose.deviceToLocal, reference: .relative)
        let east = try ManualOrientation(azimuthDegrees: 90, altitudeDegrees: 10)
        let context = CalibrationContext(generation: UUID(), frame: .relative, orientation: .portrait, observerRevision: UUID())
        let calibration = try DirectionCalibration(pose: original, alignedWith: east, context: context, uptime: 4)
        let alignment = try #require(calibration.applying(to: original, context: context, now: 5, quality: .unknownReference))
        try expectVector(alignment.rearAxis, east.pose.rearAxis)
        #expect(alignment.reference == .manuallyAligned)
        let turned = CalibrationContext(generation: context.generation, frame: .relative, orientation: .landscapeLeft,
                                        observerRevision: context.observerRevision)
        #expect(calibration.applying(to: original, context: turned, now: 5, quality: .good) == nil)
        #expect(calibration.applying(to: original, context: context, now: 5, quality: .suspectedInterference) == nil)
        #expect(calibration.applying(to: original, context: context, now: 305, quality: .good) == nil)
        let opposite = try OrientationQuaternion.aligning(SIMD3(1,0,0), to: SIMD3(-1,0,0))
        try expectVector(opposite.rotate(SIMD3(1,0,0)), SIMD3(-1,0,0))
    }

    private func expectVector(_ value: SIMD3<Double>, _ reference: SIMD3<Double>) throws {
        #expect(norm(value - reference) < 1e-10)
    }
}

@Suite("DEV-06 synthetic sensor state and filtering")
struct OrientationSensorTests {
    @Test func selectsOnlySupportedReferencesAndKeepsPermissionSeparate() {
        let supported = SensorAvailability(motion: true, gyroscope: true, accelerometer: true, magnetometer: true,
            heading: true, frames: Set(MotionReferenceFrame.allCases))
        #expect(supported.frame(locationAccess: .full, hasFreshTrueHeading: true) == .trueNorth)
        #expect(supported.frame(locationAccess: .reduced, hasFreshTrueHeading: true) == .trueNorth)
        #expect(supported.frame(locationAccess: .denied, hasFreshTrueHeading: true) == .magneticNorth)
        #expect(supported.frame(locationAccess: .full, hasFreshTrueHeading: false) == .magneticNorth)
        let relative = SensorAvailability(motion: true, gyroscope: true, accelerometer: true, magnetometer: false,
            heading: false, frames: [.relative, .trueNorth, .correctedRelative])
        #expect(relative.frame(locationAccess: .full, hasFreshTrueHeading: true) == .relative)
        let unavailable = SensorAvailability(motion: false, gyroscope: false, accelerometer: false, magnetometer: false,
            heading: false, frames: [.relative])
        #expect(unavailable.frame(locationAccess: .full, hasFreshTrueHeading: true) == nil)
    }

    @Test func rejectsNegativeOrStaleHeadingAndPreservesUncertainty() throws {
        let now = Date(timeIntervalSince1970: 100)
        #expect(HeadingObservation(magneticDegrees: 80, trueDegrees: 90, accuracyDegrees: -1, timestamp: now) == nil)
        let magnetic = try #require(HeadingObservation(magneticDegrees: 80, trueDegrees: -1, accuracyDegrees: 20, timestamp: now))
        #expect(magnetic.trueDegrees == nil)
        #expect(!magnetic.isFresh(at: now.addingTimeInterval(16)))
        var filter = OrientationFilter()
        let resultValue = try filter.ingest(sample(0, 1), now: 1, heading: magnetic)
        let result = try #require(resultValue)
        #expect(result.quality == .limited)
        #expect(result.uncertainty.operatingSystemHeadingDegrees == 20)
        #expect(result.uncertainty.independentPointingBoundDegrees == nil)
    }

    @Test func oldFutureReorderedAndInvalidInputDoesNotReplacePose() throws {
        var filter = OrientationFilter()
        #expect(filter.status(now: 1) == .waiting)
        let expired = try filter.ingest(sample(0, 1), now: 2.1)
        #expect(expired == nil)
        let future = try filter.ingest(sample(0, 2), now: 1.9)
        #expect(future == nil)
        let initialValue = try filter.ingest(sample(0, 2), now: 2)
        let initial = try #require(initialValue)
        let reordered = try filter.ingest(sample(15, 1.99), now: 2)
        #expect(reordered == nil)
        let invalidRate = try filter.ingest(sample(15, 2.1, rate: .infinity), now: 2.1)
        #expect(invalidRate == nil)
        let invalidField = try filter.ingest(sample(15, 2.1, field: .nan), now: 2.1)
        #expect(invalidField == nil)
        let wrongFrame = try filter.ingest(sample(15, 2.1, reference: .relative), now: 2.1)
        #expect(wrongFrame == nil)
        #expect(filter.last == initial && filter.status(now: 3.1) == .stale)
        let resumedAzimuth = try filter.ingest(sample(30, 3.2), now: 3.2)?.pose.pointing.azimuthDegrees
        #expect(abs((resumedAzimuth ?? 0) - 30) < 1e-10)
    }

    @Test func movingFilterRespondsAndRejectsSingleJump() throws {
        var filter = OrientationFilter()
        let initialValue = try filter.ingest(sample(359, 0), now: 0)
        let initial = try #require(initialValue)
        let wrapValue = try filter.ingest(sample(1, 1.0/30), now: 1.0/30)
        let wrap = try #require(wrapValue)
        #expect(wrap.pose.deviceToLocal.separationDegrees(from: initial.pose.deviceToLocal) < 2)
        let spike = try filter.ingest(sample(130, 0.06), now: 0.06)
        #expect(spike == nil)
        let nextValue = try filter.ingest(sample(1, 0.09), now: 0.09)
        let next = try #require(nextValue)
        #expect(next.pose.deviceToLocal.separationDegrees(from: initial.pose.deviceToLocal) < 2)
        for step in 1...18 {
            let time = 0.1 + Double(step)/60
            _ = try filter.ingest(sample(min(90, Double(step)*10), time, rate: 10), now: time)
        }
        let last = try #require(filter.last)
        let target = try sample(90, 1).pose.deviceToLocal
        #expect(last.pose.deviceToLocal.separationDegrees(from: target) < 2)
    }

    @Test func interferenceRequiresMoreThanFieldMagnitudeAndKeepsLastPose() throws {
        var filter = OrientationFilter()
        let initialValue = try filter.ingest(sample(0, 0, field: 40), now: 0)
        let initial = try #require(initialValue)
        let strongValue = try filter.ingest(sample(1, 0.05, field: 100), now: 0.05)
        let strong = try #require(strongValue)
        #expect(strong.quality == .good)
        let heading = try #require(HeadingObservation(magneticDegrees: 50, trueDegrees: -1, accuracyDegrees: 40,
                                                       timestamp: Date()))
        let interferenceValue = try filter.ingest(sample(5, 0.1, field: 100), now: 0.1, heading: heading)
        let interference = try #require(interferenceValue)
        #expect(interference.quality == .suspectedInterference)
        #expect(interference.pose == strong.pose)
        for step in 1...12 {
            let time = 0.1 + Double(step)/30
            _ = try filter.ingest(sample(0, time, field: 41), now: time)
        }
        #expect(filter.last?.quality == .good)
        #expect(initial.pose.deviceToLocal.separationDegrees(from: try #require(filter.last?.pose.deviceToLocal)) < 1)
    }

    @Test func calibrationRelativeAndEnvironmentalQuality() throws {
        var filter = OrientationFilter()
        let uncalibrated = try filter.ingest(sample(0, 0, calibration: .low), now: 0)?.quality
        #expect(uncalibrated == .calibrationRecommended)
        let partiallyCalibrated = try filter.ingest(sample(1, 0.05, calibration: .medium), now: 0.05)?.quality
        #expect(partiallyCalibrated == .limited)
        var relative = OrientationFilter()
        let relativeReading = try relative.ingest(sample(0, 0, reference: .relative), now: 0)?.quality
        #expect(relativeReading == .unknownReference)
    }

    @Test func lifecycleIsIdempotentAndRejectsStaleGenerationAfterRestart() throws {
        var session = SensorSession()
        let firstValue = session.reconcile(visible: true, foreground: true, manual: false, desiredFrame: .magneticNorth)
        let first = try #require(firstValue)
        let duplicate = session.reconcile(visible: true, foreground: true, manual: false, desiredFrame: .magneticNorth)
        #expect(duplicate == first)
        let accepted = try session.ingest(sample(0, 0), generation: first, now: 0)
        #expect(accepted != nil)
        let suspended = session.reconcile(visible: true, foreground: false, manual: false, desiredFrame: .magneticNorth)
        #expect(suspended == nil)
        let late = try session.ingest(sample(1, 1), generation: first, now: 1)
        #expect(late == nil)
        let resumedValue = session.reconcile(visible: true, foreground: true, manual: false, desiredFrame: .trueNorth)
        let resumed = try #require(resumedValue)
        #expect(resumed != first && session.filter.last == nil)
        let wrongReference = try session.ingest(sample(1, 1), generation: resumed, now: 1)
        #expect(wrongReference == nil)
        let fresh = try session.ingest(sample(1, 1, reference: .trueNorth), generation: resumed, now: 1)
        #expect(fresh != nil)
        let manualStop = session.reconcile(visible: true, foreground: true, manual: true, desiredFrame: .trueNorth)
        #expect(manualStop == nil)
        let hiddenStop = session.reconcile(visible: false, foreground: true, manual: false, desiredFrame: .trueNorth)
        #expect(hiddenStop == nil)
    }

    @Test func stationaryNoiseAndGradualDriftAreDistinct() throws {
        var filter = OrientationFilter()
        var peak = 0.0
        for i in 0...600 {
            let time = Double(i)/60
            let valueValue = try filter.ingest(sample(i.isMultiple(of: 2) ? 1 : -1, time), now: time)
            let value = try #require(valueValue)
            if i > 60 {
                peak = max(peak, abs(sin((value.pose.pointing.azimuthDegrees ?? 0) * .pi/180)))
            }
        }
        #expect(peak < 0.002)
        for i in 601...1_200 {
            let time = Double(i)/60
            _ = try filter.ingest(sample(Double(i-600) / 30, time), now: time)
        }
        let azimuth = try #require(filter.last?.pose.pointing.azimuthDegrees)
        #expect((19...20).contains(azimuth))
    }

    private func sample(_ azimuth: Double, _ time: TimeInterval, rate: Double = 0, field: Double? = 40,
                        calibration: MagneticCalibration = .high, reference: HeadingReference = .magneticNorth) throws
        -> OrientationSample {
        let manual = try ManualOrientation(azimuthDegrees: azimuth, altitudeDegrees: 0)
        return OrientationSample(pose: DevicePose(deviceToLocal: manual.pose.deviceToLocal, reference: reference),
            timestamp: time, angularSpeedRadians: rate, userAccelerationG: 0, magneticMicrotesla: field, calibration: calibration)
    }
}
