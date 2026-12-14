import AVFoundation
import BodyKit

/// Owns the capture session. Frames are run through the pose estimator on a background queue
/// and the result is handed to `onPose`.
final class CameraManager: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    lazy var previewLayer: AVCaptureVideoPreviewLayer = {
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspect
        return layer
    }()

    /// Called on the video queue for every processed frame.
    var onPose: ((Pose?, CGSize) -> Void)?

    private let sessionQueue = DispatchQueue(label: "bodypad.session")
    private let videoQueue = DispatchQueue(label: "bodypad.video", qos: .userInteractive)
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

    static func availableDevices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .continuityCamera, .external],
            mediaType: .video,
            position: .unspecified
        ).devices
    }

    /// Prefer an iPhone (Continuity Camera) – better for full-body framing from a distance.
    static func preferredDevice(from devices: [AVCaptureDevice]) -> AVCaptureDevice? {
        devices.first { $0.deviceType == .continuityCamera } ?? devices.first
    }

    func switchTo(deviceID: String) {
        sessionQueue.async { [self] in
            guard let device = AVCaptureDevice(uniqueID: deviceID) else { return }

            session.beginConfiguration()
            if let currentInput { session.removeInput(currentInput) }
            if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
                currentInput = input
            }
            if session.canSetSessionPreset(.hd1280x720) {
                session.sessionPreset = .hd1280x720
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

    /// Show the preview like a mirror. The skeleton overlay mirrors to match.
    private func applyPreviewMirroring() {
        guard let connection = previewLayer.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
        let pose = estimator.estimate(pixelBuffer: pixelBuffer)
        onPose?(pose, size)
    }
}
