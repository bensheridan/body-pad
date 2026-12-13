import Foundation
import AVFoundation
import AppKit
import QuartzCore

enum CalibrationState: Equatable {
    case idle
    case countdown(Int)
    case capturing
    case failed(String)
}

enum ArmState: Equatable {
    case disarmed
    case countdown(Int)
    case armed
}

@MainActor
final class AppModel: ObservableObject {
    @Published var pose: Pose?
    @Published var features = BodyFeatures()
    @Published var fps: Double = 0
    @Published var cameraStatus = "Starting…"
    @Published var devices: [AVCaptureDevice] = []
    @Published var selectedDeviceID: String? {
        didSet {
            if let id = selectedDeviceID, id != oldValue { camera.switchTo(deviceID: id) }
        }
    }
    @Published var videoSize = CGSize(width: 16, height: 9)
    @Published var accessibilityTrusted = Permissions.isAccessibilityTrusted
    @Published var calibration: Calibration? = Calibration.load()
    @Published var calibrationState: CalibrationState = .idle

    @Published var armState: ArmState = .disarmed
    @Published var bindings: [Binding] = []
    @Published var activeBindings: Set<String> = []
    @Published var bindingsError: String?

    let camera = CameraManager()
    private let smoother = PoseSmoother()
    private let engine = BindingEngine()
    private let steps = StepDetector()
    private var frameTimes: [CFTimeInterval] = []
    private var calibrationSamples: [Pose] = []
    private var lastPoseTime: CFTimeInterval = 0
    private var armTask: Task<Void, Never>?
    private var hotkeyMonitors: [Any] = []

    /// Keep keys as they are through brief tracking dropouts shorter than this.
    private let dropoutGrace: CFTimeInterval = 0.3

    init() {
        camera.onPose = { [weak self] pose, size in
            let time = CACurrentMediaTime()
            Task { @MainActor in self?.handle(pose: pose, size: size, time: time) }
        }
        reloadBindings()
        installHotkey()
        Task { await start() }
    }

    private func start() async {
        guard await CameraManager.requestAccess() else {
            cameraStatus = "Camera access denied – enable BodyPad in System Settings › Privacy & Security › Camera"
            return
        }
        devices = CameraManager.availableDevices()
        guard let device = CameraManager.preferredDevice(from: devices) else {
            cameraStatus = "No camera found"
            return
        }
        selectedDeviceID = device.uniqueID
        cameraStatus = "Running"
    }

    private func handle(pose rawPose: Pose?, size: CGSize, time: CFTimeInterval) {
        let smoothed = smoother.smooth(rawPose, at: time)
        pose = smoothed
        var f = smoothed.map { FeatureExtractor.compute($0, calibration: calibration) } ?? BodyFeatures()
        let step = steps.update(legLift: f.legLift, time: time)
        f.walking = step.walking ? 1 : 0
        f.stepRate = step.stepRate
        features = f

        if calibrationState == .capturing, let smoothed {
            calibrationSamples.append(smoothed)
        }

        updateOutput(hasPose: smoothed != nil, time: time)

        if size != videoSize { videoSize = size }
        frameTimes.append(time)
        frameTimes.removeAll { time - $0 > 1.0 }
        fps = Double(frameTimes.count)
    }

    private func updateOutput(hasPose: Bool, time: CFTimeInterval) {
        guard armState == .armed, calibrationState == .idle else {
            if !engine.active.isEmpty { engine.releaseAll() }
            syncActive()
            return
        }
        if hasPose {
            lastPoseTime = time
            engine.update(features: features, time: time)
        } else if time - lastPoseTime > dropoutGrace {
            engine.releaseAll()
        }
        syncActive()
    }

    private func syncActive() {
        if activeBindings != engine.active { activeBindings = engine.active }
    }

    // MARK: Arming

    var canArm: Bool { accessibilityTrusted && calibration != nil }

    func toggleArmed() {
        switch armState {
        case .disarmed: arm()
        case .countdown, .armed: disarm()
        }
    }

    /// Gives you 3 seconds to switch to the game before keys start firing.
    func arm() {
        guard canArm, armState == .disarmed else { return }
        armTask?.cancel()
        armTask = Task {
            for n in stride(from: 3, through: 1, by: -1) {
                armState = .countdown(n)
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            armState = .armed
            NSSound(named: "Pop")?.play()
        }
    }

    func disarm() {
        armTask?.cancel()
        armTask = nil
        armState = .disarmed
        engine.releaseAll()
        syncActive()
        NSSound(named: "Bottle")?.play()
    }

    /// ⌃⌥Space toggles arming from anywhere, including from inside the game.
    private func installHotkey() {
        let isHotkey: (NSEvent) -> Bool = { event in
            event.keyCode == 49 &&
            event.modifierFlags.intersection(.deviceIndependentFlagsMask) == [.control, .option]
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard isHotkey(event) else { return }
            MainActor.assumeIsolated { self?.toggleArmed() }
        }) {
            hotkeyMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard isHotkey(event) else { return event }
            MainActor.assumeIsolated { self?.toggleArmed() }
            return nil
        }) {
            hotkeyMonitors.append(local)
        }
    }

    @Published var testStatus: String?

    /// Types "hello" into the frontmost app after 3 s – checks key output independently of gestures.
    func sendTestKeys() {
        Task {
            for n in stride(from: 3, through: 1, by: -1) {
                testStatus = "Click into TextEdit… typing in \(n)"
                try? await Task.sleep(for: .seconds(1))
            }
            let trusted = Permissions.isAccessibilityTrusted
            for ch in "hello" {
                if let combo = KeyCombo(String(ch)) { KeyOutput.shared.tap(combo) }
                try? await Task.sleep(for: .milliseconds(120))
            }
            testStatus = "Sent 'hello' (Accessibility trusted: \(trusted ? "yes" : "NO"))"
        }
    }

    // MARK: Bindings

    func reloadBindings() {
        switch BindingStore.load() {
        case .success(let loaded):
            bindings = loaded
            engine.bindings = loaded
            bindingsError = nil
        case .failure(let error):
            bindingsError = "bindings.json couldn't be read: \(error.localizedDescription)"
        }
        syncActive()
    }

    func openBindingsFile() {
        _ = BindingStore.load()
        NSWorkspace.shared.open(BindingStore.fileURL)
    }

    func resetBindingsToDefaults() {
        BindingStore.writeDefaults()
        reloadBindings()
    }

    // MARK: Calibration

    func startCalibration() {
        guard calibrationState == .idle || isFailed else { return }
        Task {
            for n in stride(from: 3, through: 1, by: -1) {
                calibrationState = .countdown(n)
                try? await Task.sleep(for: .seconds(1))
            }
            calibrationSamples = []
            calibrationState = .capturing
            try? await Task.sleep(for: .seconds(1.5))
            finishCalibration()
        }
    }

    private var isFailed: Bool {
        if case .failed = calibrationState { return true }
        return false
    }

    private func finishCalibration() {
        if let result = Calibration.from(samples: calibrationSamples) {
            calibration = result
            result.save()
            calibrationState = .idle
        } else {
            calibrationState = .failed("Couldn't see shoulders and hips – step back so your whole body is in frame")
        }
        calibrationSamples = []
    }

    func clearCalibration() {
        disarm()
        Calibration.clear()
        calibration = nil
        calibrationState = .idle
    }

    // MARK: Misc

    func refreshDevices() {
        devices = CameraManager.availableDevices()
    }

    func refreshAccessibility() {
        accessibilityTrusted = Permissions.isAccessibilityTrusted
    }
}
