import Combine
import CoreLocation
import CoreMotion
import Foundation
import StarryCore

@MainActor
final class DeviceSensorCoordinator: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var availability: SensorAvailability?
    @Published private(set) var locationAccess: LocationAccess = .notDetermined
    @Published private(set) var quality: SensorQuality = .waiting
    @Published private(set) var reading: SensorReading?
    @Published private(set) var displayedPose: DevicePose?
    @Published private(set) var manualSelected = false
    @Published private(set) var alignmentActive = false
    @Published private(set) var frame: MotionReferenceFrame?
    @Published private(set) var findingNorth = false
    @Published private(set) var locationError = false
    @Published private(set) var motionError = false
    @Published private(set) var manualObserver: ObserverLocation?
    @Published private(set) var deviceSkyObserver: ObserverLocation?
    @Published private(set) var screen = ScreenOrientation.portrait

    private lazy var motion = CMMotionManager()
    private var location: CLLocationManager?
    private var session = SensorSession()
    private var polling: Task<Void, Never>?
    private var locationAvailabilityTask: Task<Void, Never>?
    private var visible = false
    private var foreground = false
    private var powerSaving = false
    private var wantsLocation = false
    private var lastLocationFix: CLLocation?
    private var lastHeading: HeadingObservation?
    private var locationServices: Bool?
    private var frameStarted: TimeInterval = 0
    private var lastPublished: TimeInterval = 0
    private var calibration: DirectionCalibration?
    private var observerRevision = UUID()
    private var explicitCalibration = false
    private var deviceDeclination: Double?
    private var trueNorthUnavailable = false

    func configure(visible: Bool, foreground: Bool, powerSaving: Bool) {
        self.visible = visible
        self.foreground = foreground
        self.powerSaving = powerSaving
        if visible && foreground {
            if wantsLocation && (location == nil || locationServices == nil) { prepareLocation(allowPrompt: false) }
            if availability == nil { refreshAvailability() }
            if !manualSelected { startPolling() }
        } else {
            stopPolling()
            if !visible { wantsLocation = false }
            trueNorthUnavailable = false
            locationServices = nil
        }
        reconcileLocation()
        reconcileMotion()
    }

    func chooseManual(_ value: Bool) {
        guard value != manualSelected else { return }
        manualSelected = value
        resetAlignment()
        if value {
            stopPolling()
            wantsLocation = false
        } else if visible && foreground {
            motionError = false
            trueNorthUnavailable = false
            refreshAvailability()
            startPolling()
        }
        reconcileLocation()
        reconcileMotion()
    }

    func requestLocationForNorth() {
        guard visible, foreground, !manualSelected, availability?.heading == true else { return }
        wantsLocation = true
        locationError = false
        trueNorthUnavailable = false
        prepareLocation(allowPrompt: true)
    }

    private func prepareLocation(allowPrompt: Bool) {
        locationAvailabilityTask?.cancel()
        let manager = location ?? CLLocationManager()
        location = manager
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.headingFilter = kCLHeadingFilterNone
        updateAuthorization()
        locationAvailabilityTask = Task {
            let enabled = await Task.detached(priority: .utility) { CLLocationManager.locationServicesEnabled() }.value
            guard !Task.isCancelled, visible, foreground, wantsLocation else { return }
            locationServices = enabled
            updateAuthorization()
            if allowPrompt && enabled && locationAccess == .notDetermined { manager.requestWhenInUseAuthorization() }
            reconcileLocation()
            reconcileMotion()
        }
    }

    func stopLocationRequest() {
        wantsLocation = false
        locationError = false
        reconcileLocation()
        reconcileMotion()
    }

    func requestCalibrationGuide() {
        guard visible, foreground, !manualSelected, frame == .magneticNorth || frame == .trueNorth else { return }
        explicitCalibration = true
        motion.showsDeviceMovementDisplay = true
    }

    func retryOrientation() {
        guard visible, foreground, !manualSelected else { return }
        motionError = false
        trueNorthUnavailable = false
        _ = session.reconcile(visible: false, foreground: false, manual: true, desiredFrame: nil)
        motion.stopDeviceMotionUpdates()
        refreshAvailability()
        reconcileMotion()
    }

    func updateContext(screen: ScreenOrientation) {
        guard self.screen != screen else { return }
        self.screen = screen
        resetAlignment()
    }

    func setManualObserver(_ observer: ObserverLocation?) {
        guard observer != manualObserver else { return }
        manualObserver = observer
        observerRevision = UUID()
        resetAlignment()
    }

    func align(to manual: ManualOrientation) {
        guard let pose = reading?.pose, let context, quality.permitsAlignment,
              session.filter.status(now: ProcessInfo.processInfo.systemUptime).permitsAlignment else { return }
        calibration = try? DirectionCalibration(pose: pose, alignedWith: manual, context: context,
                                                uptime: ProcessInfo.processInfo.systemUptime)
        alignmentActive = calibration != nil
        if let calibration {
            displayedPose = calibration.applying(to: pose, context: context, now: ProcessInfo.processInfo.systemUptime,
                                                quality: quality)
        }
    }

    func resetAlignment() {
        calibration = nil
        if alignmentActive {
            alignmentActive = false
            displayedPose = quality.permitsAlignment ? reading?.pose : nil
        }
    }

    private var context: CalibrationContext? {
        guard let generation = session.generation, let frame = session.frame else { return nil }
        return CalibrationContext(generation: generation, frame: frame, orientation: screen, observerRevision: observerRevision)
    }

    private func refreshAvailability() {
        let available = CMMotionManager.availableAttitudeReferenceFrames()
        availability = SensorAvailability(motion: motion.isDeviceMotionAvailable, gyroscope: motion.isGyroAvailable,
            accelerometer: motion.isAccelerometerAvailable, magnetometer: motion.isMagnetometerAvailable,
            heading: CLLocationManager.headingAvailable(),
            frames: Set(MotionReferenceFrame.allCases.filter { available.contains($0.appleFrame) }))
    }

    private func updateAuthorization() {
        guard let location else { return }
        if locationServices == false { locationAccess = .unavailable; return }
        switch location.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            locationAccess = location.accuracyAuthorization == .fullAccuracy ? .full : .reduced
        case .denied, .restricted: locationAccess = .denied
        case .notDetermined: locationAccess = .notDetermined
        @unknown default: locationAccess = .unavailable
        }
    }

    private func reconcileLocation() {
        let shouldRun = wantsLocation && visible && foreground && !manualSelected &&
            locationAccess.authorized && locationServices == true && !locationError
        guard findingNorth != shouldRun else { return }
        findingNorth = shouldRun
        if shouldRun {
            // Dedicated manager per stream. A callback from a stopped session cannot affect another.
            let manager = CLLocationManager()
            manager.desiredAccuracy = kCLLocationAccuracyKilometer
            manager.headingFilter = kCLHeadingFilterNone
            manager.delegate = self
            location = manager
            manager.startUpdatingLocation()
            manager.startUpdatingHeading()
        } else {
            location?.stopUpdatingHeading()
            location?.stopUpdatingLocation()
            location?.delegate = nil
            location = nil
            lastHeading = nil
            lastLocationFix = nil
            deviceSkyObserver = nil
            deviceDeclination = nil
            resetAlignment()
        }
    }

    private func reconcileMotion() {
        guard visible && foreground || session.generation != nil else { return }
        let now = Date()
        let northReady = findingNorth && !trueNorthUnavailable &&
            (lastLocationFix.map { (-1...300).contains(now.timeIntervalSince($0.timestamp)) } ?? false) &&
            (lastHeading.map { $0.trueDegrees != nil && $0.accuracyDegrees <= 30 && $0.isFresh(at: now) } ?? false)
        let requested = motionError ? nil : availability?.frame(locationAccess: locationAccess, hasFreshTrueHeading: northReady)
        let previous = session.generation
        let active = session.reconcile(visible: visible, foreground: foreground, manual: manualSelected, desiredFrame: requested)
        if previous != active {
            motion.stopDeviceMotionUpdates()
            motion.showsDeviceMovementDisplay = false
            explicitCalibration = false
            resetAlignment()
            reading = nil
            displayedPose = nil
            lastPublished = 0
            moving = false
            frame = session.frame
            frameStarted = ProcessInfo.processInfo.systemUptime
            if let frame = session.frame {
                motion.deviceMotionUpdateInterval = reducedUpdateRate ? 1.0/15 : 1.0/30
                motion.startDeviceMotionUpdates(using: frame.appleFrame)
            }
        }
        if active == nil && visible && foreground {
            if manualSelected { setQuality(.manual) }
            else if motionError { setQuality(.error) }
            else if requested == nil { setQuality(.unsupported) }
        } else if previous != active { setQuality(.waiting) }
    }

    private func startPolling() {
        guard polling == nil, availability?.motion == true else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                guard let interval = self?.tick() else { return }
                try? await Task.sleep(for: interval)
            }
        }
    }

    private func stopPolling() {
        polling?.cancel()
        polling = nil
        locationAvailabilityTask?.cancel()
        locationAvailabilityTask = nil
    }

    private func tick() -> Duration {
        reconcileMotion()
        guard let generation = session.generation, let frame = session.frame else { return .milliseconds(250) }
        let uptime = ProcessInfo.processInfo.systemUptime
        let wallTime = Date()
        let heading = lastHeading.flatMap { $0.isFresh(at: wallTime) ? $0 : nil }
        let interval = reducedUpdateRate ? 1.0/15 : (moving ? 1.0/60 : 1.0/30)
        if motion.deviceMotionUpdateInterval != interval { motion.deviceMotionUpdateInterval = interval }
        if let data = motion.deviceMotion, data.timestamp >= frameStarted,
           data.timestamp > (session.filter.last?.timestamp ?? -1) {
            do {
                let sample = try Self.sample(from: data, frame: frame)
                moving = sample.angularSpeedRadians > 0.5
                if let result = session.ingest(sample, generation: generation, now: uptime, heading: heading) {
                    if !result.quality.permitsAlignment { resetAlignment() }
                    if uptime - lastPublished >= 0.095 || result.quality != quality {
                        publish(result, uptime: uptime)
                    }
                }
            } catch {
                // One malformed reading cannot replace the last accepted pose.
                resetAlignment()
            }
        }
        let status = session.filter.status(now: uptime)
        if status == .stale || (status == .waiting && uptime - frameStarted > 2) {
            resetAlignment()
            reading = nil
            displayedPose = nil
            if frame == .trueNorth && uptime - frameStarted > 2 {
                trueNorthUnavailable = true
                reconcileMotion()
            } else if uptime - frameStarted > 4 && !motion.isDeviceMotionActive {
                motionError = true
                reconcileMotion()
            } else {
                setQuality(status == .waiting ? .stale : status)
            }
        }
        return .seconds(interval)
    }

    private var moving = false
    private var reducedUpdateRate: Bool { powerSaving || ProcessInfo.processInfo.isLowPowerModeEnabled }

    private func publish(_ result: SensorReading, uptime: TimeInterval) {
        lastPublished = uptime
        reading = result
        setQuality(result.quality)
        if let calibration, let context {
            if let aligned = calibration.applying(to: result.pose, context: context, now: uptime, quality: result.quality) {
                displayedPose = aligned
                return
            }
            resetAlignment()
        }
        displayedPose = result.quality.permitsAlignment ? result.pose : nil
    }

    private func setQuality(_ value: SensorQuality) {
        if quality != value { quality = value }
    }

    private static func sample(from data: CMDeviceMotion, frame: MotionReferenceFrame) throws -> OrientationSample {
        let q = data.attitude.quaternion
        let gravity = data.gravity, rate = data.rotationRate, acceleration = data.userAcceleration
        let field = data.magneticField
        let calibration: MagneticCalibration
        switch field.accuracy {
        case .high: calibration = .high
        case .medium: calibration = .medium
        case .low: calibration = .low
        default: calibration = .unavailable
        }
        return try OrientationSample(pose: DevicePose(
            coreMotionReferenceToDevice: OrientationQuaternion(x: q.x, y: q.y, z: q.z, w: q.w),
            gravity: SIMD3(gravity.x,gravity.y,gravity.z), frame: frame), timestamp: data.timestamp,
            angularSpeedRadians: hypot(hypot(rate.x,rate.y),rate.z),
            userAccelerationG: hypot(hypot(acceleration.x,acceleration.y),acceleration.z),
            magneticMicrotesla: calibration == .unavailable ? nil : hypot(hypot(field.field.x,field.field.y),field.field.z),
            calibration: calibration)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager === location else { return }
        updateAuthorization()
        reconcileLocation()
        reconcileMotion()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === location, findingNorth, locationAccess.authorized, let latest = locations.last,
              latest.horizontalAccuracy >= 0, (-1...300).contains(Date().timeIntervalSince(latest.timestamp)) else { return }
        if let prior = lastLocationFix,
           latest.distance(from: prior) > max(1_000, latest.horizontalAccuracy + prior.horizontalAccuracy) {
            observerRevision = UUID()
            resetAlignment()
        }
        lastLocationFix = latest
        if let current = deviceSkyObserver,
           let previous = current.measuredAt,
           latest.timestamp.timeIntervalSince(previous) < 30 {
            reconcileMotion()
            return
        }
        let height = latest.ellipsoidalAltitude
        let altitude = latest.verticalAccuracy > 0 && (-500...100_000).contains(height) ? height : 0
        deviceSkyObserver = try? ObserverLocation(latitudeDegrees: latest.coordinate.latitude,
            longitudeDegrees: latest.coordinate.longitude, ellipsoidalHeightMeters: altitude, source: .device,
            horizontalAccuracyMeters: latest.horizontalAccuracy, measuredAt: latest.timestamp)
        reconcileMotion()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard manager === location, findingNorth else { return }
        guard (-1...15).contains(Date().timeIntervalSince(newHeading.timestamp)),
              lastHeading.map({ newHeading.timestamp > $0.timestamp }) ?? true else { return }
        guard let next = HeadingObservation(magneticDegrees: newHeading.magneticHeading, trueDegrees: newHeading.trueHeading,
            accuracyDegrees: newHeading.headingAccuracy, timestamp: newHeading.timestamp) else {
            lastHeading = nil
            resetAlignment()
            reconcileMotion()
            return
        }
        lastHeading = next
        if let truth = next.trueDegrees {
            let delta = (truth - next.magneticDegrees).truncatingRemainder(dividingBy: 360)
            if let deviceDeclination, abs(sin((delta - deviceDeclination) * .pi/360)) > sin(2 * .pi/360) {
                resetAlignment()
            }
            deviceDeclination = delta
        }
        reconcileMotion()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        guard manager === location else { return }
        if (error as? CLError)?.code == .locationUnknown { return }
        locationError = true
        reconcileLocation()
        reconcileMotion()
    }

    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
        manager === location && findingNorth && explicitCalibration
    }
}

private extension MotionReferenceFrame {
    var appleFrame: CMAttitudeReferenceFrame {
        switch self {
        case .trueNorth: .xTrueNorthZVertical
        case .magneticNorth: .xMagneticNorthZVertical
        case .correctedRelative: .xArbitraryCorrectedZVertical
        case .relative: .xArbitraryZVertical
        }
    }
}
