import AVFoundation
import CoreMedia
import CoreImage
import Vision
import BodyKit

/// iPhone camera (Continuity Camera) → Vision poses for everyone in frame.
final class CaptureManager: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    lazy var previewLayer: AVCaptureVideoPreviewLayer = {
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspect
        return layer
    }()

    /// Called on the video queue: every detected person, the frame size, and capture-to-result latency (s).
    var onPoses: (([Pose], CGSize, Double) -> Void)?

    /// When on, everyone in view is cut out of the background each frame (Vision person segmentation)
    /// and delivered, mirrored, with a transparent background. Costs extra processing, so off by default.
    var segmentationEnabled = false
    var onCutout: ((CGImage) -> Void)?
    /// Width of the delivered cut-out image (height follows the camera's aspect ratio).
    var cutoutWidth: CGFloat = 960

    private let segmentation: VNGeneratePersonSegmentationRequest = {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return request
    }()
    private let ciContext = CIContext(options: [.cacheIntermediates: false])

    private(set) var activeDevice: AVCaptureDevice?
    private let sessionQueue = DispatchQueue(label: "partypack.session")
    private let videoQueue = DispatchQueue(label: "partypack.video", qos: .userInteractive)
    private let output = AVCaptureVideoDataOutput()
    private let estimator = PoseEstimator()
    private var currentInput: AVCaptureDeviceInput?

    static func requestAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }

    /// Center Stage crops and pans to follow faces, which would move the frame under the tracker.
    static func disableCenterStage() {
        AVCaptureDevice.centerStageControlMode = .app
        AVCaptureDevice.isCenterStageEnabled = false
    }

    /// Prefer the ultra-wide lens so two players fit side by side.
    static func preferredCamera(from devices: [AVCaptureDevice]) -> AVCaptureDevice? {
        devices.first { $0.localizedName.localizedCaseInsensitiveContains("ultra wide") } ?? devices.first
    }

    func use(_ device: AVCaptureDevice) {
        activeDevice = device
        sessionQueue.async { [self] in
            session.beginConfiguration()
            // Continuity Cameras on tvOS can claim to support the standard presets but have no
            // matching format, which crashes. Take the format from the device instead.
            if session.sessionPreset != .inputPriority, session.canSetSessionPreset(.inputPriority) {
                session.sessionPreset = .inputPriority
            }
            if let currentInput { session.removeInput(currentInput) }
            if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
                currentInput = input
                configureFormat(of: device)
            }
            if !session.outputs.contains(output) {
                output.alwaysDiscardsLateVideoFrames = true
                output.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                ]
                output.setSampleBufferDelegate(self, queue: videoQueue)
                if session.canAddOutput(output) { session.addOutput(output) }
            }
            session.commitConfiguration()
            if !session.isRunning { session.startRunning() }
            DispatchQueue.main.async { self.applyPreviewMirroring() }
        }
    }

    /// Picks a ~720p, roughly 16:9 format at 30 fps from what the camera actually offers.
    /// Plenty for pose tracking and cheap to process; logs the options to help debugging.
    private func configureFormat(of device: AVCaptureDevice) {
        let formats = device.formats
        guard !formats.isEmpty else {
            print("[PartyPack] \(device.localizedName) reports no formats; using its default")
            return
        }

        func size(_ format: AVCaptureDevice.Format) -> CMVideoDimensions {
            CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        }
        func supports30(_ format: AVCaptureDevice.Format) -> Bool {
            format.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= 30 && $0.maxFrameRate >= 30 }
        }
        func score(_ format: AVCaptureDevice.Format) -> Double {
            let d = size(format)
            guard d.width > 0, d.height > 0 else { return .infinity }
            let widthPenalty = abs(Double(d.width) - 1280) / 1280
            let aspectPenalty = abs(Double(d.width) / Double(d.height) - 16.0 / 9.0)
            let fpsPenalty = supports30(format) ? 0 : 1.0
            return widthPenalty + aspectPenalty + fpsPenalty
        }

        for format in formats {
            let d = size(format)
            let rates = format.videoSupportedFrameRateRanges.map { "\(Int($0.minFrameRate))-\(Int($0.maxFrameRate))" }
            print("[PartyPack] format \(d.width)x\(d.height) fps \(rates.joined(separator: ","))")
        }

        guard let best = formats.min(by: { score($0) < score($1) }) else { return }
        do {
            try device.lockForConfiguration()
            device.activeFormat = best
            if supports30(best) {
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
                device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
            }
            device.unlockForConfiguration()
            let d = size(best)
            print("[PartyPack] using \(d.width)x\(d.height)")
        } catch {
            print("[PartyPack] couldn't configure \(device.localizedName): \(error)")
        }
    }

    /// Players see themselves like a mirror; skeletons are mirrored to match.
    private func applyPreviewMirroring() {
        guard let connection = previewLayer.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
        let poses = estimator.estimateAll(pixelBuffer: pixelBuffer)

        let captured = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let now = CMClockGetTime(CMClockGetHostTimeClock())
        let latency = CMTimeGetSeconds(CMTimeSubtract(now, captured))
        onPoses?(poses, size, latency.isFinite ? latency : 0)

        if segmentationEnabled, let cutout = makeCutout(from: pixelBuffer) {
            onCutout?(cutout)
        }
    }

    /// Everyone in the frame on a transparent background, mirrored to match the games, scaled to `cutoutWidth`.
    private func makeCutout(from pixelBuffer: CVPixelBuffer) -> CGImage? {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        do {
            try handler.perform([segmentation])
        } catch {
            return nil
        }
        guard let maskBuffer = segmentation.results?.first?.pixelBuffer else { return nil }

        let camera = CIImage(cvPixelBuffer: pixelBuffer)
        var mask = CIImage(cvPixelBuffer: maskBuffer)
        let width = camera.extent.width, height = camera.extent.height
        guard width > 0, height > 0, mask.extent.width > 0, mask.extent.height > 0 else { return nil }
        mask = mask.transformed(by: CGAffineTransform(scaleX: width / mask.extent.width,
                                                      y: height / mask.extent.height))

        let cut = camera.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage.empty(),
            kCIInputMaskImageKey: mask,
        ])
        let scale = min(1, cutoutWidth / width)
        let output = cut
            .transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -width, y: 0))   // mirror
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .cropped(to: CGRect(x: 0, y: 0, width: width * scale, height: height * scale))
        return ciContext.createCGImage(output, from: output.extent)
    }
}
