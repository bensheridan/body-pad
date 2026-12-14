import Foundation
import AVFoundation
import QuartzCore
import BodyKit

/// Shared state for all mini-games: the camera and the two players' poses.
/// Updated on the main thread; games read `players` every frame.
final class GameModel: ObservableObject {
    static let playerCount = 2

    @Published var players: [Pose?] = Array(repeating: nil, count: GameModel.playerCount)
    @Published var fps: Double = 0
    @Published var latencyMs: Double = 0
    @Published var videoSize = CGSize(width: 16, height: 9)
    @Published var cameraName: String?
    @Published var status = "Starting…"
    @Published var showCameraPicker = false

    /// Everyone in view (any number), for effects like the Santa hat mirror.
    @Published var everyone: [CrowdTracker.Person] = []
    /// People currently in reindeer mode (raised both hands within the last 1.5 s).
    @Published var reindeerIDs: Set<Int> = []

    let capture = CaptureManager()

    /// Latest cut-out of everyone in view (see `wantsCutout`). Not @Published – games poll `cutoutVersion`
    /// every frame, which avoids redrawing SwiftUI 30 times a second.
    private(set) var cutout: CGImage?
    private(set) var cutoutVersion = 0

    /// Turn the people cut-out on for games that show the players inside the scene.
    var wantsCutout: Bool {
        get { capture.segmentationEnabled }
        set {
            capture.segmentationEnabled = newValue
            if !newValue {
                cutout = nil
                cutoutVersion += 1
            }
        }
    }
    let tracker = PlayerTracker(slots: GameModel.playerCount)
    let crowd = CrowdTracker()
    private var reindeerUntil: [Int: CFTimeInterval] = [:]
    private var frameTimes: [CFTimeInterval] = []
    private var disconnectObserver: NSObjectProtocol?

    var activePlayers: Int { players.compactMap { $0 }.count }

    init() {
        capture.onPoses = { [weak self] poses, size, latency in
            let time = CACurrentMediaTime()
            DispatchQueue.main.async { self?.handle(poses: poses, size: size, latency: latency, time: time) }
        }
        capture.onCutout = { [weak self] image in
            DispatchQueue.main.async {
                guard let self, self.wantsCutout else { return }
                self.cutout = image
                self.cutoutVersion += 1
            }
        }
        disconnectObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let device = note.object as? AVCaptureDevice,
                  device.uniqueID == self.capture.activeDevice?.uniqueID else { return }
            self.cameraName = nil
            self.status = "Camera disconnected"
            self.tracker.reset()
            self.crowd.reset()
            self.everyone = []
            self.players = Array(repeating: nil, count: GameModel.playerCount)
            self.showCameraPicker = true
        }
    }

    /// On the main actor so published state is only ever changed on the main thread.
    @MainActor
    func start() async {
        guard await CaptureManager.requestAccess() else {
            status = "Camera access is off – allow it in Settings › Apps › Party Pack"
            return
        }
        CaptureManager.disableCenterStage()
        if let camera = AVCaptureDevice.systemPreferredCamera {
            connect(camera)
        } else {
            status = "Choose your iPhone as the camera"
            showCameraPicker = true
        }
    }

    func chooseCamera() {
        showCameraPicker = true
    }

    func connect(continuityDevice device: AVContinuityDevice?) {
        guard let device else {
            status = "No camera connected"
            return
        }
        guard let camera = CaptureManager.preferredCamera(from: device.videoDevices) else {
            status = "That device has no camera"
            return
        }
        connect(camera)
    }

    private func connect(_ camera: AVCaptureDevice) {
        CaptureManager.disableCenterStage()
        capture.use(camera)
        cameraName = camera.localizedName
        status = "Camera: \(camera.localizedName)"
    }

    static func bothHandsUp(_ pose: Pose) -> Bool {
        let f = FeatureExtractor.compute(pose, calibration: nil)
        return (f.leftArmRaise ?? -1) > 0.3 && (f.rightArmRaise ?? -1) > 0.3
    }

    private func handle(poses: [Pose], size: CGSize, latency: Double, time: CFTimeInterval) {
        players = tracker.update(detected: poses, time: time)

        let people = crowd.update(detected: poses, time: time)
        everyone = people
        for person in people where GameModel.bothHandsUp(person.pose) {
            reindeerUntil[person.id] = time + 1.5
        }
        reindeerUntil = reindeerUntil.filter { $0.value > time }
        let reindeer = Set(reindeerUntil.keys)
        if reindeer != reindeerIDs { reindeerIDs = reindeer }
        if size != videoSize { videoSize = size }
        latencyMs = latencyMs == 0 ? latency * 1000 : latencyMs * 0.9 + latency * 100
        frameTimes.append(time)
        frameTimes.removeAll { time - $0 > 1.0 }
        fps = Double(frameTimes.count)
    }
}
