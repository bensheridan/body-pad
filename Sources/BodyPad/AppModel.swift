import Foundation
import AVFoundation
import AppKit
import QuartzCore
import BodyKit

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
    case paused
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
    @Published var activeBindings: Set<UUID> = []
    @Published var bindingsError: String?
    @Published var testStatus: String?

    /// Crossing your arms for `pauseHold` seconds toggles pause while armed.
    @Published var pauseGestureEnabled: Bool = UserDefaults.standard.object(forKey: "BodyPad.pauseGesture") as? Bool ?? true {
        didSet { UserDefaults.standard.set(pauseGestureEnabled, forKey: "BodyPad.pauseGesture") }
    }
    /// Optional key sent to the game on pause and on resume (e.g. ESCAPE or P). Empty = none.
    @Published var pauseKey: String = UserDefaults.standard.string(forKey: "BodyPad.pauseKey") ?? "" {
        didSet { UserDefaults.standard.set(pauseKey, forKey: "BodyPad.pauseKey") }
    }
    /// 0…1 while the pause gesture is being held.
    @Published var pauseProgress: Double = 0

    /// The active profile's bindings. Every change is applied live and saved to the profile file.
    @Published var bindings: [KeyBinding] = [] {
        didSet {
            engine.bindings = bindings
            if !isLoadingProfile { saveActiveProfile() }
            activeBindings = []
        }
    }
    /// The active profile's mouse look axes. Saved with the profile like `bindings`.
    @Published var axes: [AxisBinding] = [] {
        didSet {
            axisEngine.axes = axes
            if !isLoadingProfile { saveActiveProfile() }
            activeAxes = []
        }
    }
    @Published var activeAxes: Set<UUID> = []
    @Published var profiles: [String] = []
    @Published var activeProfile: String = ProfileStore.activeName {
        didSet {
            guard activeProfile != oldValue else { return }
            ProfileStore.activeName = activeProfile
            loadActiveProfile()
        }
    }

    let camera = CameraManager()
    private let smoother = PoseSmoother()
    private let engine = BindingEngine()
    private let axisEngine = AxisEngine()
    private let steps = StepDetector()
    private let facing = FacingDetector()
    private var frameTimes: [CFTimeInterval] = []
    private var calibrationSamples: [Pose] = []
    private var lastPoseTime: CFTimeInterval = 0
    private var armTask: Task<Void, Never>?
    private var hotkeyMonitors: [Any] = []
    private var isLoadingProfile = false
    private var crossedSince: CFTimeInterval?
    private var pauseGestureLatched = false
    private let pauseHold: CFTimeInterval = 1.0
    private let pauseOn = 0.15
    private let pauseOff = 0.05

    /// Keep keys as they are through brief tracking dropouts shorter than this.
    private let dropoutGrace: CFTimeInterval = 0.3

    init() {
        camera.onPose = { [weak self] pose, size in
            let time = CACurrentMediaTime()
            Task { @MainActor in self?.handle(pose: pose, size: size, time: time) }
        }
        reloadProfiles()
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
        f.facingAway = facing.update(raw: f.facingAway, time: time)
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
        let live = armState == .armed || armState == .paused
        guard live, calibrationState == .idle else {
            if !engine.active.isEmpty { engine.releaseAll() }
            axisEngine.stop()
            resetPauseGesture()
            // Disarmed: still light up bindings so gestures can be practised without sending input.
            let preview = hasPose ? engine.preview(features: bindingInput) : []
            if activeBindings != preview { activeBindings = preview }
            let axisPreview = hasPose ? axisEngine.preview(features: bindingInput, neutral: calibration?.neutral) : []
            if activeAxes != axisPreview { activeAxes = axisPreview }
            return
        }

        updatePauseGesture(hasPose: hasPose, time: time)

        // Paused, or partway through the pause gesture: nothing is sent.
        if armState == .paused || crossedSince != nil {
            if !engine.active.isEmpty { engine.releaseAll() }
            axisEngine.halt()
            if !activeBindings.isEmpty { activeBindings = [] }
            if !activeAxes.isEmpty { activeAxes = [] }
            return
        }

        axisEngine.start()
        if hasPose {
            lastPoseTime = time
            engine.update(features: bindingInput, time: time)
            axisEngine.update(features: bindingInput, neutral: calibration?.neutral, time: time)
        } else {
            axisEngine.halt()   // never keep turning without a pose
            if time - lastPoseTime > dropoutGrace { engine.releaseAll() }
        }
        if activeBindings != engine.active { activeBindings = engine.active }
        if activeAxes != axisEngine.active { activeAxes = axisEngine.active }
    }

    /// What bindings see: everything normally, only the facing-away signal while your back is turned.
    private var bindingInput: BodyFeatures {
        features.facingAway == 1 ? .facingAwayOnly : features
    }

    // MARK: Pause

    private func updatePauseGesture(hasPose: Bool, time: CFTimeInterval) {
        guard pauseGestureEnabled, hasPose else {
            resetPauseGesture()
            return
        }
        // With your back turned, left/right swap and relaxed arms can read as crossed.
        let crossed = features.facingAway == 1 ? -1 : (features.armsCrossed ?? -1)

        // After a toggle, uncross before the gesture can fire again.
        if pauseGestureLatched {
            if crossed < pauseOff { pauseGestureLatched = false }
            crossedSince = nil
            pauseProgress = 0
            return
        }

        if crossed > pauseOn {
            let since = crossedSince ?? time
            crossedSince = since
            let held = time - since
            pauseProgress = min(held / pauseHold, 1)
            if held >= pauseHold {
                pauseGestureLatched = true
                crossedSince = nil
                pauseProgress = 0
                togglePause()
            }
        } else if crossed < pauseOff {
            crossedSince = nil
            pauseProgress = 0
        }
    }

    private func resetPauseGesture() {
        crossedSince = nil
        pauseGestureLatched = false
        if pauseProgress != 0 { pauseProgress = 0 }
    }

    func togglePause() {
        switch armState {
        case .armed:
            engine.releaseAll()
            axisEngine.halt()
            activeBindings = []
            activeAxes = []
            armState = .paused
            sendPauseKey()
            NSSound(named: "Submarine")?.play()
        case .paused:
            armState = .armed
            sendPauseKey()
            NSSound(named: "Pop")?.play()
        default:
            break
        }
    }

    private func sendPauseKey() {
        guard let combo = KeyCombo(pauseKey) else { return }
        KeyOutput.shared.tap(combo)
    }

    // MARK: Arming

    var canArm: Bool { accessibilityTrusted && calibration != nil }

    func toggleArmed() {
        switch armState {
        case .disarmed: arm()
        case .countdown, .armed, .paused: disarm()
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
        resetPauseGesture()
        engine.releaseAll()
        axisEngine.stop()
        activeBindings = []
        activeAxes = []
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

    // MARK: Test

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

    // MARK: Profiles

    /// Re-reads the profile list and the active profile's file from disk.
    func reloadProfiles() {
        ProfileStore.migrateIfNeeded()
        ProfileStore.seedTemplatesIfNeeded()
        ProfileStore.upgradeSavedProfilesIfNeeded()
        ProfileStore.upgradeBackBindingIfNeeded()
        ProfileStore.upgradeKneeTurnsIfNeeded()
        ProfileStore.upgradeWalkAndAutoRunIfNeeded()
        ProfileStore.upgradeKickTurnsIfNeeded()
        ProfileStore.upgradeArmOutIfNeeded()
        profiles = ProfileStore.list()
        if !profiles.contains(activeProfile), let first = profiles.first {
            activeProfile = first
            ProfileStore.activeName = first
        }
        // Load explicitly: property observers don't run when this is called from init.
        loadActiveProfile()
    }

    private func loadActiveProfile() {
        switch ProfileStore.load(activeProfile) {
        case .success(let config):
            isLoadingProfile = true
            bindings = config.bindings
            engine.bindings = config.bindings
            axes = config.axes ?? ProfileStore.defaultAxes
            axisEngine.axes = axes
            isLoadingProfile = false
            bindingsError = nil
        case .failure(let error):
            bindingsError = "Profile \"\(activeProfile)\" couldn't be read: \(error.localizedDescription)"
        }
    }

    private func saveActiveProfile() {
        do {
            try ProfileStore.save(BindingConfig(bindings: bindings, axes: axes), as: activeProfile)
            bindingsError = nil
        } catch {
            bindingsError = "Couldn't save profile: \(error.localizedDescription)"
        }
    }

    func createProfile(named proposed: String, copyingCurrent: Bool) {
        let name = ProfileStore.uniqueName(proposed)
        do {
            let config = copyingCurrent ? BindingConfig(bindings: bindings, axes: axes) : ProfileStore.defaultConfig
            try ProfileStore.save(config, as: name)
            profiles = ProfileStore.list()
            activeProfile = name
        } catch {
            bindingsError = "Couldn't create profile: \(error.localizedDescription)"
        }
    }

    func createProfile(fromTemplate template: String) {
        guard let config = ProfileStore.template(named: template) else { return }
        let name = ProfileStore.uniqueName(template)
        do {
            try ProfileStore.save(config, as: name)
            profiles = ProfileStore.list()
            activeProfile = name
        } catch {
            bindingsError = "Couldn't create profile: \(error.localizedDescription)"
        }
    }

    func renameActiveProfile(to proposed: String) {
        let trimmed = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != activeProfile else { return }
        let name = ProfileStore.uniqueName(trimmed)
        do {
            try ProfileStore.rename(activeProfile, to: name)
            profiles = ProfileStore.list()
            activeProfile = name
        } catch {
            bindingsError = "Couldn't rename profile: \(error.localizedDescription)"
        }
    }

    func deleteActiveProfile() {
        guard profiles.count > 1 else { return }
        ProfileStore.delete(activeProfile)
        profiles = ProfileStore.list()
        if let first = profiles.first { activeProfile = first }
    }

    func resetActiveProfileToDefaults() {
        bindings = ProfileStore.defaults
        axes = ProfileStore.defaultAxes
    }

    func revealProfileInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([ProfileStore.url(for: activeProfile)])
    }

    func openActiveProfileFile() {
        NSWorkspace.shared.open(ProfileStore.url(for: activeProfile))
    }

    // MARK: Binding edits

    @discardableResult
    func addBinding() -> UUID {
        let binding = KeyBinding(name: "New binding", key: "1", mode: "tap", cooldown: 0.8, enabled: true,
                                 conditions: [Condition(feature: "rightArmRaise", op: ">", on: 0.3, off: 0.15)])
        bindings.append(binding)
        return binding.id
    }

    @discardableResult
    func duplicateBinding(_ id: UUID) -> UUID? {
        guard let index = bindings.firstIndex(where: { $0.id == id }) else { return nil }
        var copy = bindings[index]
        copy.id = UUID()
        copy.name += " copy"
        copy.conditions = copy.conditions.map { var c = $0; c.id = UUID(); return c }
        bindings.insert(copy, at: index + 1)
        return copy.id
    }

    func deleteBinding(_ id: UUID) {
        bindings.removeAll { $0.id == id }
    }

    @discardableResult
    func addAxis() -> UUID {
        let axis = AxisBinding(name: "New mouse look", enabled: true, feature: "headYaw", axis: "x",
                               deadZone: 0.04, saturation: 0.15, speed: 800, holdButton: "")
        axes.append(axis)
        return axis.id
    }

    @discardableResult
    func duplicateAxis(_ id: UUID) -> UUID? {
        guard let index = axes.firstIndex(where: { $0.id == id }) else { return nil }
        var copy = axes[index]
        copy.id = UUID()
        copy.name += " copy"
        axes.insert(copy, at: index + 1)
        return copy.id
    }

    func deleteAxis(_ id: UUID) {
        axes.removeAll { $0.id == id }
    }

    /// Distance of a feature from your calibrated neutral stance, if known.
    func offsetFromNeutral(_ feature: String) -> Double? {
        guard let value = features.value(named: feature), let center = calibration?.neutral?[feature] else { return nil }
        return value - center
    }

    /// Thresholds from a pose: `on` 70% and `off` 45% of the way from your neutral stance to the pose.
    func thresholds(forCapturedValue value: Double, feature: String) -> (op: String, on: Double, off: Double)? {
        let neutral = calibration?.neutral?[feature] ?? 0
        let delta = value - neutral
        guard abs(delta) > 0.02 else { return nil }
        func round2(_ x: Double) -> Double { (x * 100).rounded() / 100 }
        return (delta > 0 ? ">" : "<", round2(neutral + 0.7 * delta), round2(neutral + 0.45 * delta))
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
        if let result = Calibration.from(samples: calibrationSamples)?.withNeutral(from: calibrationSamples) {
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
