import Foundation
import CoreGraphics

/// One threshold test on a body readout, with hysteresis:
/// ">" turns on above `on` and stays on while above `off` (off < on).
/// "<" turns on below `on` and stays on while below `off` (off > on).
struct Condition: Codable, Identifiable {
    var id: UUID
    var feature: String
    var op: String
    var on: Double
    var off: Double

    init(id: UUID = UUID(), feature: String, op: String, on: Double, off: Double) {
        self.id = id
        self.feature = feature
        self.op = op
        self.on = on
        self.off = off
    }

    enum CodingKeys: String, CodingKey { case id, feature, op, on, off }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        feature = try c.decode(String.self, forKey: .feature)
        op = try c.decodeIfPresent(String.self, forKey: .op) ?? ">"
        on = try c.decode(Double.self, forKey: .on)
        off = try c.decodeIfPresent(Double.self, forKey: .off) ?? on
    }
}

/// A gesture → key mapping. (Named KeyBinding to stay clear of SwiftUI.Binding.)
struct KeyBinding: Codable, Identifiable {
    var id: UUID
    var name: String
    var key: String             // "W", "SPACE", "CTRL+A", …
    var mode: String            // "hold", "tap" or "timed"
    var cooldown: Double?       // tap/timed, seconds
    var holdDuration: Double?   // timed only: how long the key is held, seconds
    var enabled: Bool?
    var conditions: [Condition] // all must pass

    var isEnabled: Bool { enabled ?? true }
    var isTap: Bool { mode.lowercased() == "tap" }
    var isTimed: Bool { mode.lowercased() == "timed" }
    var isHold: Bool { !isTap && !isTimed }

    var modeLabel: String {
        if isTap { return "tap" }
        if isTimed { return String(format: "timed %.1fs", holdDuration ?? 1.0) }
        return "hold"
    }

    init(id: UUID = UUID(), name: String, key: String, mode: String, cooldown: Double?, enabled: Bool?,
         holdDuration: Double? = nil, conditions: [Condition]) {
        self.id = id
        self.holdDuration = holdDuration
        self.name = name
        self.key = key
        self.mode = mode
        self.cooldown = cooldown
        self.enabled = enabled
        self.conditions = conditions
    }

    enum CodingKeys: String, CodingKey { case id, name, key, mode, cooldown, enabled, holdDuration, conditions }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        key = try c.decode(String.self, forKey: .key)
        mode = try c.decodeIfPresent(String.self, forKey: .mode) ?? "hold"
        cooldown = try c.decodeIfPresent(Double.self, forKey: .cooldown)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled)
        holdDuration = try c.decodeIfPresent(Double.self, forKey: .holdDuration)
        conditions = try c.decodeIfPresent([Condition].self, forKey: .conditions) ?? []
    }
}

/// Continuous mouse movement driven by a body measurement (mouse look / camera control).
/// The measurement is taken relative to your calibrated neutral stance.
struct AxisBinding: Codable, Identifiable {
    var id: UUID
    var name: String
    var enabled: Bool
    var feature: String
    var axis: String          // "x" (+ moves right) or "y" (+ moves up)
    var invert: Bool
    var deadZone: Double      // no movement within this distance of neutral
    var saturation: Double    // full speed at this distance from neutral
    var speed: Double         // pixels per second at full speed
    var holdButton: String    // "", "RMB", "LMB" – held while this axis is moving

    init(id: UUID = UUID(), name: String, enabled: Bool, feature: String, axis: String, invert: Bool = false,
         deadZone: Double, saturation: Double, speed: Double, holdButton: String) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.feature = feature
        self.axis = axis
        self.invert = invert
        self.deadZone = deadZone
        self.saturation = saturation
        self.speed = speed
        self.holdButton = holdButton
    }

    enum CodingKeys: String, CodingKey {
        case id, name, enabled, feature, axis, invert, deadZone, saturation, speed, holdButton
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Mouse look"
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        feature = try c.decode(String.self, forKey: .feature)
        axis = try c.decodeIfPresent(String.self, forKey: .axis) ?? "x"
        invert = try c.decodeIfPresent(Bool.self, forKey: .invert) ?? false
        deadZone = try c.decodeIfPresent(Double.self, forKey: .deadZone) ?? 0.05
        saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 0.2
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? 800
        holdButton = try c.decodeIfPresent(String.self, forKey: .holdButton) ?? ""
    }
}

struct BindingConfig: Codable {
    var bindings: [KeyBinding]
    var axes: [AxisBinding]?
}

extension BodyFeatures {
    static let featureNames = ["leanRight", "leanForward", "hipRise", "leftArmRaise", "rightArmRaise",
                               "leftArmOut", "rightArmOut", "handsApart", "armsCrossed", "headYaw", "headPitch", "facingAway", "legLift", "stepRate", "walking"]

    /// Display name and a sensible range for each feature, for the editor.
    static let featureInfo: [String: (label: String, range: ClosedRange<Double>)] = [
        "leanRight": ("Lean right (+) / left (−)", -0.5...0.5),
        "leanForward": ("Lean forward (+) / back (−)", -0.3...0.3),
        "hipRise": ("Jump (+) / crouch (−)", -0.5...0.5),
        "leftArmRaise": ("Left arm raise", -1.5...1.5),
        "rightArmRaise": ("Right arm raise", -1.5...1.5),
        "leftArmOut": ("Left arm out", -0.5...1.5),
        "rightArmOut": ("Right arm out", -0.5...1.5),
        "handsApart": ("Hands apart", 0...2.5),
        "armsCrossed": ("Arms crossed", -1...1),
        "headYaw": ("Head turn right (+) / left (−)", -0.3...0.3),
        "headPitch": ("Head height (up +)", 0...0.8),
        "facingAway": ("Facing away (0/1)", 0...1),
        "legLift": ("Leg lift left (+) / right (−)", -0.5...0.5),
        "stepRate": ("Steps per second", 0...4),
        "walking": ("Walking (0/1)", 0...1),
    ]

    func value(named name: String) -> Double? {
        switch name {
        case "leanRight": return leanRight
        case "leanForward": return leanForward
        case "hipRise": return hipRise
        case "leftArmRaise": return leftArmRaise
        case "rightArmRaise": return rightArmRaise
        case "leftArmOut": return leftArmOut
        case "rightArmOut": return rightArmOut
        case "handsApart": return handsApart
        case "armsCrossed": return armsCrossed
        case "headYaw": return headYaw
        case "headPitch": return headPitch
        case "facingAway": return facingAway
        case "legLift": return legLift
        case "stepRate": return stepRate
        case "walking": return walking
        default: return nil
        }
    }
}

/// Profiles are JSON files in ~/Library/Application Support/BodyPad/profiles/<name>.json.
enum ProfileStore {
    private static let activeKey = "BodyPad.activeProfile"

    static var baseDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BodyPad", isDirectory: true)
    }

    static var directory: URL {
        let dir = baseDirectory.appendingPathComponent("profiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var activeName: String {
        get { UserDefaults.standard.string(forKey: activeKey) ?? "Default" }
        set { UserDefaults.standard.set(newValue, forKey: activeKey) }
    }

    static func url(for name: String) -> URL {
        directory.appendingPathComponent(name).appendingPathExtension("json")
    }

    static func list() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Makes sure at least one profile exists, carrying over the old single bindings.json.
    static func migrateIfNeeded() {
        guard list().isEmpty else { return }
        let legacy = baseDirectory.appendingPathComponent("bindings.json")
        if FileManager.default.fileExists(atPath: legacy.path) {
            try? FileManager.default.copyItem(at: legacy, to: url(for: "Default"))
        } else {
            try? save(defaultConfig, as: "Default")
        }
    }

    static func load(_ name: String) -> Result<BindingConfig, Error> {
        do {
            let data = try Data(contentsOf: url(for: name))
            return .success(try JSONDecoder().decode(BindingConfig.self, from: data))
        } catch {
            return .failure(error)
        }
    }

    static func save(_ config: BindingConfig, as name: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: url(for: name), options: .atomic)
    }

    static func delete(_ name: String) {
        try? FileManager.default.removeItem(at: url(for: name))
    }

    static func rename(_ old: String, to new: String) throws {
        try FileManager.default.moveItem(at: url(for: old), to: url(for: new))
    }

    /// Strips characters that can't go in a file name and makes the name unique.
    static func uniqueName(_ proposed: String) -> String {
        let cleaned = proposed
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "Profile" : cleaned
        let existing = Set(list().map { $0.lowercased() })
        if !existing.contains(base.lowercased()) { return base }
        var n = 2
        while existing.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }

    static var defaultConfig: BindingConfig {
        BindingConfig(bindings: defaults, axes: defaultAxes)
    }

    /// Ready-made profiles. Each is added once (on first launch after it appears);
    /// deleting one doesn't bring it back, but it can be re-created from the template menu.
    static let templateNames = ["Default", "Analog"]

    static func template(named name: String) -> BindingConfig? {
        switch name {
        case "Default": return defaultConfig
        case "Analog": return analogConfig
        default: return nil
        }
    }

    /// Analog turning: leaning drives the mouse with the right button held, so in WoW your
    /// character turns at a speed proportional to the lean. A/D turning is kept but switched off
    /// (with the right button held, WoW makes A/D strafe instead).
    static var analogConfig: BindingConfig {
        let bindings = defaults.map { binding -> KeyBinding in
            var b = binding
            b.id = UUID()
            b.conditions = b.conditions.map { c -> Condition in
                var copy = c
                copy.id = UUID()
                return copy
            }
            if (b.key == "A" || b.key == "D") && b.isHold { b.enabled = false }
            return b
        }
        let turn = AxisBinding(name: "Turn (lean, analog)", enabled: true, feature: "leanRight", axis: "x",
                               deadZone: 0.06, saturation: 0.25, speed: 1200, holdButton: "RMB")
        return BindingConfig(bindings: bindings, axes: [turn] + defaultAxes)
    }

    static func seedTemplatesIfNeeded() {
        for name in templateNames {
            let key = "BodyPad.seededTemplate.\(name)"
            guard !UserDefaults.standard.bool(forKey: key) else { continue }
            if !FileManager.default.fileExists(atPath: url(for: name).path), let config = template(named: name) {
                try? save(config, as: name)
            }
            UserDefaults.standard.set(true, forKey: key)
        }
    }

    /// Head look, off by default. With "RMB" held, WoW turns your character with the mouse.
    static let defaultAxes: [AxisBinding] = [
        AxisBinding(name: "Look left/right (head turn)", enabled: false, feature: "headYaw", axis: "x",
                    deadZone: 0.04, saturation: 0.15, speed: 900, holdButton: "RMB"),
        AxisBinding(name: "Look up/down (head tilt)", enabled: false, feature: "headPitch", axis: "y",
                    deadZone: 0.03, saturation: 0.10, speed: 500, holdButton: "RMB"),
    ]

    static let defaults: [KeyBinding] = [
        KeyBinding(name: "Walk in place", key: "W", mode: "hold", cooldown: nil, enabled: true,
                   conditions: [Condition(feature: "walking", op: ">", on: 0.5, off: 0.5)]),
        KeyBinding(name: "Forward", key: "W", mode: "hold", cooldown: nil, enabled: true,
                   conditions: [Condition(feature: "leanForward", op: ">", on: 0.12, off: 0.08)]),
        KeyBinding(name: "Back", key: "S", mode: "hold", cooldown: nil, enabled: true,
                   conditions: [Condition(feature: "leanForward", op: "<", on: -0.12, off: -0.08)]),
        KeyBinding(name: "Turn left", key: "A", mode: "hold", cooldown: nil, enabled: true,
                   conditions: [Condition(feature: "leanRight", op: "<", on: -0.15, off: -0.10)]),
        KeyBinding(name: "Turn right", key: "D", mode: "hold", cooldown: nil, enabled: true,
                   conditions: [Condition(feature: "leanRight", op: ">", on: 0.15, off: 0.10)]),
        KeyBinding(name: "Jump", key: "SPACE", mode: "tap", cooldown: 0.6, enabled: true,
                   conditions: [Condition(feature: "hipRise", op: ">", on: 0.15, off: 0.08)]),
        KeyBinding(name: "Right arm up", key: "1", mode: "tap", cooldown: 0.8, enabled: true,
                   conditions: [Condition(feature: "rightArmRaise", op: ">", on: 0.3, off: 0.15),
                                Condition(feature: "leftArmRaise", op: "<", on: 0.0, off: 0.15)]),
        KeyBinding(name: "Left arm up", key: "2", mode: "tap", cooldown: 0.8, enabled: true,
                   conditions: [Condition(feature: "leftArmRaise", op: ">", on: 0.3, off: 0.15),
                                Condition(feature: "rightArmRaise", op: "<", on: 0.0, off: 0.15)]),
        KeyBinding(name: "Right arm out", key: "3", mode: "tap", cooldown: 0.8, enabled: true,
                   conditions: [Condition(feature: "rightArmOut", op: ">", on: 0.8, off: 0.6),
                                Condition(feature: "rightArmRaise", op: "<", on: 0.3, off: 0.4)]),
        KeyBinding(name: "Left arm out", key: "4", mode: "tap", cooldown: 0.8, enabled: true,
                   conditions: [Condition(feature: "leftArmOut", op: ">", on: 0.8, off: 0.6),
                                Condition(feature: "leftArmRaise", op: "<", on: 0.3, off: 0.4)]),
        KeyBinding(name: "Both arms up", key: "5", mode: "tap", cooldown: 1.0, enabled: true,
                   conditions: [Condition(feature: "leftArmRaise", op: ">", on: 0.3, off: 0.15),
                                Condition(feature: "rightArmRaise", op: ">", on: 0.3, off: 0.15)]),
        KeyBinding(name: "Hands together", key: "TAB", mode: "tap", cooldown: 0.6, enabled: true,
                   conditions: [Condition(feature: "handsApart", op: "<", on: 0.25, off: 0.4)]),
        KeyBinding(name: "Turn around (180°)", key: "D", mode: "timed", cooldown: 1.5, enabled: true,
                   holdDuration: 1.0,
                   conditions: [Condition(feature: "facingAway", op: ">", on: 0.5, off: 0.5)]),
        KeyBinding(name: "Crouch (interact/loot)", key: "CTRL+A", mode: "tap", cooldown: 1.0, enabled: true,
                   conditions: [Condition(feature: "hipRise", op: "<", on: -0.2, off: -0.1)]),
    ]
}

/// Turns body readouts into key presses.
/// Several hold bindings may share a key (e.g. lean forward and walk in place both hold W):
/// the key stays down while any of them is active.
final class BindingEngine {
    var bindings: [KeyBinding] = [] {
        didSet { releaseAll() }
    }
    private(set) var active: Set<UUID> = []
    private var lastFired: [UUID: Double] = [:]
    private var heldByEngine: Set<KeyCombo> = []
    private let output: KeyOutput

    init(output: KeyOutput = .shared) {
        self.output = output
    }

    /// Which bindings would fire right now, without sending keys (for practising while disarmed).
    func preview(features: BodyFeatures) -> Set<UUID> {
        var result: Set<UUID> = []
        for binding in bindings where binding.isEnabled {
            if Self.passes(binding.conditions, features: features, wasActive: active.contains(binding.id)) {
                result.insert(binding.id)
            }
        }
        return result
    }

    func update(features: BodyFeatures, time: Double) {
        var wantedHolds: Set<KeyCombo> = []

        for binding in bindings where binding.isEnabled {
            guard let combo = KeyCombo(binding.key) else { continue }
            let wasActive = active.contains(binding.id)
            let isActive = Self.passes(binding.conditions, features: features, wasActive: wasActive)

            if isActive { active.insert(binding.id) } else { active.remove(binding.id) }

            if binding.isTap || binding.isTimed {
                if isActive && !wasActive {
                    let last = lastFired[binding.id] ?? -Double.infinity
                    if time - last >= (binding.cooldown ?? 0.5) {
                        if binding.isTimed {
                            output.hold(combo, for: binding.holdDuration ?? 1.0)
                        } else {
                            output.tap(combo)
                        }
                        lastFired[binding.id] = time
                    }
                }
            } else if isActive {
                wantedHolds.insert(combo)
            }
        }

        for combo in heldByEngine.subtracting(wantedHolds) { output.up(combo) }
        for combo in wantedHolds.subtracting(heldByEngine) { output.down(combo) }
        heldByEngine = wantedHolds
    }

    func releaseAll() {
        output.releaseAll()
        active.removeAll()
        heldByEngine.removeAll()
    }

    static func passes(_ conditions: [Condition], features: BodyFeatures, wasActive: Bool) -> Bool {
        guard !conditions.isEmpty else { return false }
        for c in conditions {
            guard let v = features.value(named: c.feature) else { return false }
            let threshold = wasActive ? c.off : c.on
            let ok = c.op == "<" ? v < threshold : v > threshold
            if !ok { return false }
        }
        return true
    }
}
