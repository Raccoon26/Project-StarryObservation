import StarryCore
import SwiftUI
import UIKit

struct DirectionControls: View {
    @ObservedObject var sensors: DeviceSensorCoordinator
    let language: AppLanguage
    let active: Bool

    @AppStorage("starry.direction.azimuth") private var savedAzimuth = 0.0
    @AppStorage("starry.direction.altitude") private var savedAltitude = 0.0
    @State private var azimuthInput = ""
    @State private var altitudeInput = ""
    @State private var latitudeInput = ""
    @State private var longitudeInput = ""
    @State private var showManualLocation = false
    @State private var showGuide = false
    @State private var directionError = false
    @State private var observerError = false
    @State private var sun: HorizonDirection?
    @Environment(\.designHitTarget) private var hitTarget
    @Environment(\.designColors) private var colors
    @Environment(\.locale) private var locale
    @FocusState private var focusedField: String?

    private var savedManual: ManualOrientation {
        (try? ManualOrientation(azimuthDegrees: savedAzimuth, altitudeDegrees: savedAltitude)) ?? .initial
    }

    private var manualVisible: Bool { sensors.manualSelected || sensors.displayedPose == nil }

    var body: some View {
        DesignCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                DesignSectionHeader(title: language.text(.directionTitle), symbol: "location.north.circle")
                DesignStatePanel(status: style, title: language.text(statusKey))
                    .accessibilityIdentifier("direction.status")
                Button(sensors.manualSelected ? language.text(.directionAutomatic) : language.text(.directionManual)) {
                    sensors.chooseManual(!sensors.manualSelected)
                }
                .buttonStyle(DesignActionStyle())
                .accessibilityIdentifier("direction.mode")
                if manualVisible {
                    manualFields
                } else if let pose = sensors.displayedPose {
                    poseInformation(pose)
                }
                if !sensors.manualSelected && sensors.availability?.motion == true { sensorActions }
                DisclosureGroup(language.text(.directionObserver), isExpanded: $showManualLocation) {
                    observerFields
                }
                .designFont(.body)
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--dev06-sensor-diagnostic") {
                    diagnostic
                }
                #endif
                if let sun {
                    let pointing = (manualVisible ? savedManual.pose : sensors.displayedPose)
                    if let pointing, SolarPointingState.evaluate(pose: pointing, sun: sun,
                                                         independentBoundDegrees: nil) == .directOrNearSun {
                        DesignStatePanel(status: .warning, title: language.text(.directionSunWarning))
                    }
                    directionValue(.directionSun, sun)
                }
            }
        }
        .background(ScreenOrientationReader(update: sensors.updateContext).allowsHitTesting(false).accessibilityHidden(true))
        .task(id: active ? sensors.manualObserver : nil) {
            sun = nil
            guard active, let observer = sensors.manualObserver else { return }
            while !Task.isCancelled {
                let result = await Task.detached(priority: .utility) {
                    guard let time = try? AstronomyTime(Date()) else { return nil as HorizonDirection? }
                    return try? OfflineAstronomy.position(of: .sun, at: time, observer: observer).airlessHorizon
                }.value
                guard !Task.isCancelled else { return }
                sun = result
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    #if DEBUG
    private var diagnostic: some View {
        DisclosureGroup("DEV06 sensor diagnostic") {
            VStack(alignment: .leading) {
                if let available = sensors.availability {
                    Text(verbatim: "Motion \(available.motion) · gyro \(available.gyroscope) · acceleration \(available.accelerometer)")
                    Text(verbatim: "Magnetometer \(available.magnetometer) · compass \(available.heading)")
                    Text("Available frames \(available.frames.map(\.rawValue).sorted().joined(separator: ", "))")
                }
                Text("Frame \(sensors.frame?.rawValue ?? "none") · location \(sensors.locationAccess.rawValue)")
                Text("State \(sensors.quality.rawValue)")
                if let reading = sensors.reading {
                    let q = reading.pose.deviceToLocal
                    Text("Quaternion \(q.vector.x), \(q.vector.y), \(q.vector.z), \(q.scalar)")
                    Text("Heading accuracy \(reading.uncertainty.operatingSystemHeadingDegrees.map { String($0) } ?? "unknown")")
                    Text("Calibration \(reading.uncertainty.magnetometerCalibration.rawValue)")
                    Text("Arrival age \(reading.sampleAgeSeconds) s · interval rate \(reading.sampleRateHz.map { String($0) } ?? "unknown") Hz")
                    Text("Sensor timestamp \(reading.timestamp) s")
                } else {
                    Text("No live sensor samples")
                }
            }
            .font(.caption.monospaced())
        }
        .accessibilityIdentifier("direction.debug")
    }
    #endif

    private var manualFields: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            if !sensors.manualSelected {
                Text(language.text(.directionManual)).designFont(.body, weight: .semibold)
            }
            directionValue(.directionTrueNorth, savedManual.pose.pointing, manual: savedManual)
            input(.directionAzimuth, text: $azimuthInput, id: "direction.azimuth")
            input(.directionAltitude, text: $altitudeInput, id: "direction.altitude")
            if directionError { DesignStatePanel(status: .error, title: language.text(.directionInvalid)) }
            Button(language.text(.directionApply)) {
                let az = number(azimuthInput) ?? (azimuthInput.isEmpty ? savedManual.azimuthDegrees : .nan)
                let alt = number(altitudeInput) ?? (altitudeInput.isEmpty ? savedManual.altitudeDegrees : .nan)
                guard let result = try? ManualOrientation(azimuthDegrees: az, altitudeDegrees: alt) else {
                    directionError = true
                    return
                }
                save(result)
            }
            .buttonStyle(DesignActionStyle(kind: .primary))
            .accessibilityIdentifier("direction.apply")
            adjustment(key: .directionAzimuth, azimuth: true)
            adjustment(key: .directionAltitude, azimuth: false)
            Button(language.text(.directionReset)) { save(.initial); sensors.resetAlignment() }
                .buttonStyle(DesignActionStyle())
                .accessibilityIdentifier("direction.reset")
        }
    }

    private var observerFields: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            input(.directionLatitude, text: $latitudeInput, id: "direction.latitude")
            input(.directionLongitude, text: $longitudeInput, id: "direction.longitude")
            if observerError { DesignStatePanel(status: .error, title: language.text(.directionInvalidObserver)) }
            Button(language.text(.directionApply)) {
                guard let lat = number(latitudeInput), let lon = number(longitudeInput),
                      (-180...180).contains(lon),
                      let observer = try? ObserverLocation(latitudeDegrees: lat, longitudeDegrees: lon) else {
                    observerError = true
                    return
                }
                observerError = false
                focusedField = nil
                sensors.setManualObserver(observer)
            }
            .buttonStyle(DesignActionStyle())
            .accessibilityIdentifier("direction.applyObserver")
            if sensors.manualObserver != nil {
                Button(language.text(.directionClearObserver)) {
                    sensors.setManualObserver(nil)
                    latitudeInput = ""
                    longitudeInput = ""
                }
                .buttonStyle(DesignActionStyle())
            }
        }
        .padding(.top, DesignTokens.Spacing.sm)
    }

    private var sensorActions: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            if sensors.quality == .stale || sensors.quality == .error {
                Button(language.text(.directionRetry), action: sensors.retryOrientation)
                    .buttonStyle(DesignActionStyle())
            }
            if sensors.availability?.heading == true {
                if sensors.findingNorth {
                    Button(language.text(.directionStopLocation), action: sensors.stopLocationRequest)
                        .buttonStyle(DesignActionStyle())
                } else {
                    Text(language.text(.directionLocationReason)).designFont(.secondary)
                    Button(language.text(.directionUseLocation), action: sensors.requestLocationForNorth)
                        .buttonStyle(DesignActionStyle())
                }
                if sensors.locationAccess == .denied || sensors.locationAccess == .unavailable {
                    DesignStatePanel(status: .permissionDenied, title: language.text(.directionLocationDenied))
                } else if sensors.locationError {
                    DesignStatePanel(status: .warning, title: language.text(.directionLocationUnavailable))
                }
            }
            DisclosureGroup(language.text(.directionCalibration), isExpanded: $showGuide) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    Text(language.text(.directionGuide)).designFont(.secondary)
                    if sensors.frame == .trueNorth || sensors.frame == .magneticNorth {
                        Button(language.text(.directionOSCalibration), action: sensors.requestCalibrationGuide)
                            .buttonStyle(DesignActionStyle())
                    }
                    if sensors.quality.permitsAlignment && sensors.reading != nil {
                        Text(language.text(.directionAlignInfo)).designFont(.secondary)
                        Button(language.text(.directionAlign)) { sensors.align(to: savedManual) }
                            .buttonStyle(DesignActionStyle())
                    }
                    if sensors.alignmentActive {
                        Button(language.text(.directionClearAlignment), action: sensors.resetAlignment)
                            .buttonStyle(DesignActionStyle())
                    }
                }
            }
            .designFont(.body)
        }
    }

    private func poseInformation(_ pose: DevicePose) -> some View {
        directionValue(referenceKey(pose.reference), pose.pointing)
    }

    private func directionValue(_ key: MessageKey, _ direction: HorizonDirection,
                                manual: ManualOrientation? = nil) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(language.text(key)).designFont(.body, weight: .semibold)
            labeledValue(.directionAzimuth, direction.azimuthDegrees, id: manual == nil ? "direction.azReading" : "direction.manualAz")
            labeledValue(.directionAltitude, direction.altitudeDegrees, id: "direction.altReading")
        }
    }

    private func labeledValue(_ key: MessageKey, _ value: Double?, id: String) -> some View {
        HStack {
            Text(language.text(key))
            Text(value.map { degrees($0) } ?? language.text(.directionUndefined))
                .monospacedDigit()
                .accessibilityIdentifier(id)
        }
        .designFont(.secondary)
    }

    private func input(_ key: MessageKey, text: Binding<String>, id: String) -> some View {
        let title = language.text(key)
        let outline = RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
        return TextField(title, text: text, prompt: Text(title).foregroundStyle(colors.textSecondary))
            .textFieldStyle(.plain)
            .keyboardType(.numbersAndPunctuation)
            .designFont(.body)
            .padding(.horizontal, DesignTokens.Spacing.sm)
            .frame(minHeight: hitTarget)
            .background(colors.surface, in: outline)
            .overlay { outline.strokeBorder(colors.border, lineWidth: DesignTokens.Controls.borderWidth) }
            .focused($focusedField, equals: id)
            .accessibilityLabel(Text(title))
            .accessibilityIdentifier(id)
    }

    private func adjustment(key: MessageKey, azimuth: Bool) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(language.text(key)).designFont(.secondary)
            HStack {
                ForEach([-5.0, 5.0], id: \.self) { step in
                    Button {
                        if let next = try? savedManual.moving(azimuth: azimuth ? step : 0, altitude: azimuth ? 0 : step) {
                            save(next)
                        }
                    } label: {
                        Text(degrees(step, signed: true))
                    }
                    .buttonStyle(DesignActionStyle())
                    .accessibilityLabel(Text(language.text(key) + " " + degrees(step, signed: true)))
                    .accessibilityIdentifier(azimuth ? (step < 0 ? "direction.azMinus" : "direction.azPlus")
                                                        : (step < 0 ? "direction.altMinus" : "direction.altPlus"))
                }
            }
        }
    }

    private var statusKey: MessageKey {
        switch sensors.quality {
        case .good: .directionLive
        case .calibrationRecommended: .directionCalibrate
        case .limited: .directionLimited
        case .suspectedInterference: .directionInterference
        case .unknownReference: .directionRelative
        case .waiting: .directionWaiting
        case .stale: .directionStale
        case .unsupported: .directionUnsupported
        case .permissionDenied: .directionLocationDenied
        case .error: .directionError
        case .manual: .directionManual
        }
    }

    private var style: DesignStatus {
        switch sensors.quality {
        case .good: .success
        case .unsupported: .unavailable
        case .error: .error
        case .permissionDenied: .permissionDenied
        case .calibrationRecommended, .limited, .suspectedInterference, .stale: .warning
        default: .info
        }
    }

    private func referenceKey(_ reference: HeadingReference) -> MessageKey {
        switch reference {
        case .trueNorth, .manual: .directionTrueNorth
        case .magneticNorth: .directionMagnetic
        case .relative, .unknown: .directionRelative
        case .manuallyAligned: .directionAligned
        }
    }

    private func number(_ value: String) -> Double? {
        let format = FloatingPointFormatStyle<Double>.number.locale(locale)
        let strategy = FloatingPointParseStrategy(format: format, lenient: false)
        return try? strategy.parse(value.trimmingCharacters(in: .whitespaces))
    }

    private func degrees(_ value: Double, signed: Bool = false) -> String {
        let number = value.formatted(.number.locale(locale).precision(.fractionLength(0...1)))
        return (signed && value > 0 ? "+" : "") + number + "°"
    }

    private func save(_ direction: ManualOrientation) {
        savedAzimuth = direction.azimuthDegrees
        savedAltitude = direction.altitudeDegrees
        azimuthInput = ""
        altitudeInput = ""
        directionError = false
        focusedField = nil
    }
}

private struct ScreenOrientationReader: UIViewControllerRepresentable {
    let update: (ScreenOrientation) -> Void

    func makeUIViewController(context: Context) -> Reader { Reader(update: update) }
    func updateUIViewController(_ controller: Reader, context: Context) { controller.update = update }

    final class Reader: UIViewController {
        var update: (ScreenOrientation) -> Void
        private var last: ScreenOrientation?

        init(update: @escaping (ScreenOrientation) -> Void) {
            self.update = update
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            guard let scene = view.window?.windowScene else { return }
            let orientation: UIInterfaceOrientation
            if #available(iOS 26.0, *) { orientation = scene.effectiveGeometry.interfaceOrientation }
            else { orientation = scene.interfaceOrientation }
            let value: ScreenOrientation
            switch orientation {
            case .landscapeLeft: value = .landscapeLeft
            case .landscapeRight: value = .landscapeRight
            case .portraitUpsideDown: value = .portraitUpsideDown
            default: value = .portrait
            }
            guard last != value else { return }
            last = value
            Task { @MainActor [weak self] in self?.update(value) }
        }
    }
}
