#if DEBUG
import AVFoundation
import ImageIO
import StarryCore
import SwiftUI

private struct ProbeLens: Identifiable, Sendable {
    let id: String
    let name: String
    let isRear: Bool
}

private enum ProbeFormat: String, CaseIterable, Identifiable, Sendable {
    case processed, bayerRAW, proRAW
    var id: Self { self }
}

private struct ProbeCapability: Sendable {
    let dimensions: ImageDimensions
    let activeFormatDimensions: [ImageDimensions]
    let nativeVideo: ImageDimensions?
    let exposure: ClosedRange<Double>?
    let iso: ClosedRange<Float>?
    let shutter: ShutterSuppression
    let formats: [ProbeFormat]

    var report: String {
        let sizes = activeFormatDimensions.map { "\($0.width)×\($0.height)" }.joined(separator: ", ")
        let video = nativeVideo.map { "\($0.width)×\($0.height)" } ?? "unavailable"
        let exposureText = exposure.map { "\($0.lowerBound)…\($0.upperBound) s" } ?? "unavailable"
        let isoText = iso.map { "\($0.lowerBound)…\($0.upperBound)" } ?? "unavailable"
        return "Photo ceilings: \(sizes)\nActive video format: \(video)\nExposure: \(exposureText)\nISO: \(isoText)\nShutter suppression: \(shutter)\nFormats: \(formats.map(\.rawValue).joined(separator: ", "))"
    }
}

private enum ProbeError: LocalizedError {
    case permission, lens, configuration, unavailable, noPhoto

    var errorDescription: String? {
        switch self {
        case .permission: "Camera permission is unavailable."
        case .lens: "The selected camera is unavailable."
        case .configuration: "The camera session could not be configured."
        case .unavailable: "This capture combination is unavailable. Inspect the active configuration again."
        case .noPhoto: "The camera did not return an encoded image with dimensions."
        }
    }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private var result: Result<PhotoDelivery, Error>?
    private let finish: @Sendable (Result<PhotoDelivery, Error>) -> Void
    private let requested: ImageDimensions

    init(requested: ImageDimensions, finish: @escaping @Sendable (Result<PhotoDelivery, Error>) -> Void) {
        self.requested = requested
        self.finish = finish
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        if let error {
            result = .failure(error)
            return
        }
        guard let data = photo.fileDataRepresentation(),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let metadata = CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), nil) as? [CFString: Any],
              let width = metadata[kCGImagePropertyPixelWidth] as? Int,
              let height = metadata[kCGImagePropertyPixelHeight] as? Int,
              let dimensions = ImageDimensions(width: width, height: height) else {
            result = .failure(ProbeError.noPhoto)
            return
        }
        let settings = photo.resolvedSettings
        let resolved = photo.isRawPhoto ? settings.rawPhotoDimensions : settings.photoDimensions
        result = .success(PhotoDelivery(
            requestedMaximum: requested,
            encodedDimensions: dimensions,
            resolvedDimensions: ImageDimensions(width: Int(resolved.width), height: Int(resolved.height))
        ))
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {
        finish(error.map { .failure($0) } ?? result ?? .failure(ProbeError.noPhoto))
    }
}

// Mutable AVFoundation state is confined to the serial queue. The device IDs
// are used only for selecting hardware in memory.
private final class CameraProbe: @unchecked Sendable {
    private let queue = DispatchQueue(label: "starry.camera.probe")
    private var session: AVCaptureSession?
    private var output: AVCapturePhotoOutput?
    private var delegate: PhotoDelegate?
    private var capability: ProbeCapability?

    static func devices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera],
            mediaType: .video, position: .unspecified
        ).devices
    }

    func inspect(lens: String) async throws -> ProbeCapability {
        try Task.checkCancellation()
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            throw ProbeError.permission
        }
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try self.configure(lens: lens) })
            }
        }
    }

    func stop() {
        queue.async { self.closeSession() }
    }

    private func closeSession() {
        session?.stopRunning()
        session = nil
        output = nil
        capability = nil
    }

    private func configure(lens: String) throws -> ProbeCapability {
        guard delegate == nil else { throw ProbeError.unavailable }
        closeSession()
        guard let device = Self.devices().first(where: { $0.uniqueID == lens }) else { throw ProbeError.lens }
        let session = AVCaptureSession()
        let output = AVCapturePhotoOutput()
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canSetSessionPreset(.photo), session.canAddInput(input) else { throw ProbeError.configuration }
        session.sessionPreset = .photo
        session.addInput(input)
        guard session.canAddOutput(output) else { throw ProbeError.configuration }
        session.addOutput(output)
        let sizes = device.activeFormat.supportedMaxPhotoDimensions
        guard let largest = ImageDimensions.largest(in: sizes.compactMap(Self.imageDimensions)) else {
            throw ProbeError.unavailable
        }
        output.maxPhotoDimensions = CMVideoDimensions(width: Int32(largest.width), height: Int32(largest.height))
        if output.isAppleProRAWSupported { output.isAppleProRAWEnabled = true }
        self.session = session
        self.output = output
        session.startRunning()
        guard session.isRunning, !session.isInterrupted,
              let connection = output.connection(with: .video), connection.isEnabled, connection.isActive,
              let maximum = Self.imageDimensions(output.maxPhotoDimensions) else {
            closeSession()
            throw ProbeError.unavailable
        }
        let active = device.activeFormat
        var formats: [ProbeFormat] = [.processed]
        if output.availableRawPhotoPixelFormatTypes.contains(where: AVCapturePhotoOutput.isBayerRAWPixelFormat) {
            formats.append(.bayerRAW)
        }
        if output.availableRawPhotoPixelFormatTypes.contains(where: AVCapturePhotoOutput.isAppleProRAWPixelFormat) {
            formats.append(.proRAW)
        }
        let shutter: ShutterSuppression
        if #available(iOS 18, *) {
            shutter = output.isShutterSoundSuppressionSupported ? .supported : .unsupported
        } else {
            shutter = .unavailableOnOS
        }
        let snapshot = ProbeCapability(
            dimensions: maximum,
            activeFormatDimensions: active.supportedMaxPhotoDimensions.compactMap(Self.imageDimensions),
            nativeVideo: Self.imageDimensions(CMVideoFormatDescriptionGetDimensions(active.formatDescription)),
            exposure: Self.validRange(active.minExposureDuration.seconds, active.maxExposureDuration.seconds),
            iso: Self.validRange(active.minISO, active.maxISO),
            shutter: shutter,
            formats: formats
        )
        capability = snapshot
        return snapshot
    }

    func capture(format: ProbeFormat, silent: Bool) async throws -> PhotoDelivery {
        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    try self.capture(format: format, silent: silent, continuation: continuation)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func capture(
        format: ProbeFormat,
        silent: Bool,
        continuation: CheckedContinuation<PhotoDelivery, Error>
    ) throws {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            throw ProbeError.permission
        }
        guard delegate == nil, let session, session.isRunning, !session.isInterrupted,
              let cap = capability, cap.formats.contains(format), let output,
              let connection = output.connection(with: .video), connection.isEnabled, connection.isActive,
              output.supportedFlashModes.contains(.off),
              let device = (session.inputs.first as? AVCaptureDeviceInput)?.device else {
            throw ProbeError.unavailable
        }
        let maximum = output.maxPhotoDimensions
        guard cap.dimensions == Self.imageDimensions(maximum),
              device.activeFormat.supportedMaxPhotoDimensions
                  .contains(where: { Self.imageDimensions($0) == cap.dimensions }) else {
            throw ProbeError.unavailable
        }
        let settings: AVCapturePhotoSettings
        switch format {
        case .processed:
            settings = AVCapturePhotoSettings()
        case .bayerRAW, .proRAW:
            guard let code = output.availableRawPhotoPixelFormatTypes.first(where: {
                format == .bayerRAW ? AVCapturePhotoOutput.isBayerRAWPixelFormat($0) : AVCapturePhotoOutput.isAppleProRAWPixelFormat($0)
            }) else { throw ProbeError.unavailable }
            settings = AVCapturePhotoSettings(rawPixelFormatType: code)
        }
        if silent {
            guard #available(iOS 18, *), output.isShutterSoundSuppressionSupported else {
                throw ProbeError.unavailable
            }
            settings.isShutterSoundSuppressionEnabled = true
        }
        settings.maxPhotoDimensions = maximum
        settings.flashMode = .off
        let captureDelegate = PhotoDelegate(requested: cap.dimensions) { result in
            self.queue.async {
                self.delegate = nil
                continuation.resume(with: result)
            }
        }
        self.delegate = captureDelegate
        output.capturePhoto(with: settings, delegate: captureDelegate)
    }

    private static func validRange<T: BinaryFloatingPoint>(_ lower: T, _ upper: T) -> ClosedRange<T>? {
        guard lower.isFinite, upper.isFinite, lower > 0, lower <= upper else { return nil }
        return lower...upper
    }

    private static func imageDimensions(_ dimensions: CMVideoDimensions) -> ImageDimensions? {
        ImageDimensions(width: Int(dimensions.width), height: Int(dimensions.height))
    }
}

struct CameraProbeView: View {
    var runDeviceReport = false
    var testPhotos = false

    @Environment(\.scenePhase) private var scenePhase
    @State private var probe = CameraProbe()
    @State private var lenses: [ProbeLens] = []
    @State private var lens = ""
    @State private var capability: ProbeCapability?
    @State private var format = ProbeFormat.processed
    @State private var silent = false
    @State private var busy = false
    @State private var message = ""
    @State private var hasReportPermission = false
    @State private var didRunReport = false
    @State private var isVisible = false

    var body: some View {
        Form {
            if lenses.isEmpty {
                Text("No physical camera available.")
            } else {
                Picker("Camera", selection: $lens) {
                    ForEach(lenses) { Text($0.name).tag($0.id) }
                }
                .onChange(of: lens) { _ in endSession() }
                Button("Inspect active photo configuration") {
                    Task { await inspect() }
                }
                if let capability {
                    Text(capability.report)
                    Picker("Format", selection: $format) {
                        ForEach(capability.formats) { Text($0.rawValue).tag($0) }
                    }
                    if capability.shutter == .supported {
                        Toggle("Request system shutter suppression", isOn: $silent)
                    }
                    if !silent { Text("The system shutter may be audible.") }
                    Button("Capture one test image") {
                        if scenePhase == .active {
                            Task { await capture() }
                        }
                    }
                }
            }
            if !message.isEmpty { Text(message) }
        }
        .disabled(busy)
        .navigationTitle("Camera probe")
        .task {
            lenses = CameraProbe.devices().map {
                ProbeLens(id: $0.uniqueID, name: $0.localizedName, isRear: $0.position == .back)
            }
            lens = lenses.first?.id ?? ""
            if runDeviceReport {
                hasReportPermission = await AVCaptureDevice.requestAccess(for: .video)
                if !hasReportPermission { emitReport("Camera permission unavailable.") }
            }
        }
        .task(id: hasReportPermission && isVisible && scenePhase == .active) {
            guard hasReportPermission, isVisible, scenePhase == .active, !didRunReport else { return }
            didRunReport = true
            await reportRearCameras()
        }
        .onAppear { isVisible = true }
        .onDisappear {
            isVisible = false
            endSession()
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { endSession() }
        }
    }

    private func inspect() async {
        busy = true
        message = ""
        defer { busy = false }
        do {
            guard await AVCaptureDevice.requestAccess(for: .video) else { throw ProbeError.permission }
            guard isVisible, scenePhase == .active else { return }
            let result = try await probe.inspect(lens: lens)
            if !isVisible || scenePhase != .active {
                endSession()
            } else {
                capability = result
                format = .processed
                silent = result.shutter == .supported
            }
        } catch {
            endSession()
            message = error.localizedDescription
        }
    }

    private func capture() async {
        guard isVisible, scenePhase == .active else { return }
        busy = true
        defer { busy = false }
        do {
            let result = try await probe.capture(format: format, silent: silent)
            message = deliveryReport(result)
        } catch {
            message = error.localizedDescription
        }
    }

    private func reportRearCameras() async {
        let rear = lenses.filter(\.isRear)
        guard !rear.isEmpty else {
            emitReport("No physical rear camera; no device measurements.")
            return
        }
        busy = true
        defer {
            endSession()
            busy = false
            emitReport("Finished.")
        }
        emitReport("Thermal state: \(ProcessInfo.processInfo.thermalState); Low Power Mode: \(ProcessInfo.processInfo.isLowPowerModeEnabled)")
        for camera in rear {
            guard isVisible, scenePhase == .active, !Task.isCancelled else { return }
            do {
                let current = try await probe.inspect(lens: camera.id)
                emitReport("\(camera.name)\n\(current.report)")
                if testPhotos {
                    for format in current.formats {
                        guard isVisible, scenePhase == .active, !Task.isCancelled else { return }
                        let quiet = current.shutter == .supported
                        do {
                            let photo = try await probe.capture(format: format, silent: quiet)
                            emitReport("\(camera.name) \(format.rawValue) suppression requested=\(quiet)\n\(deliveryReport(photo))")
                        } catch {
                            emitReport("\(camera.name) \(format.rawValue): \(error.localizedDescription)")
                        }
                    }
                }
            } catch {
                emitReport("\(camera.name): \(error.localizedDescription)")
            }
        }
    }

    private func deliveryReport(_ result: PhotoDelivery) -> String {
        let requested = result.requestedMaximum
        let actual = result.encodedDimensions
        let resolved = result.resolvedDimensions.map { "\($0.width)×\($0.height)" } ?? "unavailable"
        let difference = result.matchesRequest ? "" : "\nDelivered dimensions differ from request."
        return "Requested: \(requested.width)×\(requested.height)\nResolved: \(resolved)\nEncoded: \(actual.width)×\(actual.height)\(difference)"
    }

    private func emitReport(_ report: String) {
        message = report
        FileHandle.standardOutput.write(Data(("[Starry camera probe] " + report + "\n").utf8))
    }

    private func endSession() {
        capability = nil
        probe.stop()
    }
}
#endif
