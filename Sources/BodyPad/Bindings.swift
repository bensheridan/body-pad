import Foundation
import CoreGraphics
import BodyKit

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
    /// character turns at a speed proportional to the lean. Arrow-key turning is kept but switched
    /// off so the two don't fight.
    static var analogConfig: BindingConfig {
        let bindings = defaults.map { binding -> KeyBinding in
            var b = binding
            b.id = UUID()
            b.conditions = b.conditions.map { c -> Condition in
                var copy = c
                copy.id = UUID()
                return copy
            }
            if b.isHold && b.conditions.contains(where: { $0.feature == "leanRight" })
                && (b.key == "LEFT" || b.key == "RIGHT") { b.enabled = false }
            return b
        }
        let turn = AxisBinding(name: "Turn (lean, analog)", enabled: true, feature: "leanRight", axis: "x",
                               deadZone: 0.06, saturation: 0.25, speed: 1200, holdButton: "RMB")
        return BindingConfig(bindings: bindings, axes: [turn] + defaultAxes)
    }

    /// One-time fix-ups for profiles saved by older versions:
    /// turning moves from A/D to the arrow keys, and the crouch → CTRL+A (interact/loot) binding is
    /// added to profiles that predate it.
    static func upgradeSavedProfilesIfNeeded() {
        let key = "BodyPad.upgrade.arrowTurnAndLoot"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let turnKeys: [String: (old: String, new: String)] = [
            "Turn left": ("A", "LEFT"), "Turn right": ("D", "RIGHT"), "Turn around (180°)": ("D", "RIGHT"),
        ]
        let loot = defaults.first { $0.key == "CTRL+A" }
        for name in list() {
            guard case .success(var config) = load(name) else { continue }
            var changed = false
            for i in config.bindings.indices {
                if let swap = turnKeys[config.bindings[i].name], config.bindings[i].key.uppercased() == swap.old {
                    config.bindings[i].key = swap.new
                    changed = true
                }
            }
            if let loot, !config.bindings.contains(where: { $0.key.uppercased() == "CTRL+A" }) {
                var b = loot
                b.id = UUID()
                b.conditions = b.conditions.map { var c = $0; c.id = UUID(); return c }
                config.bindings.append(b)
                changed = true
            }
            if changed { try? save(config, as: name) }
        }
        UserDefaults.standard.set(true, forKey: key)
    }

    /// One-time fix-up: saved "Back" bindings that only test leanForward also get the
    /// not-leaning-sideways conditions, so turning doesn't walk you backwards.
    static func upgradeBackBindingIfNeeded() {
        let key = "BodyPad.upgrade.backNotWhileTurning"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        for name in list() {
            guard case .success(var config) = load(name) else { continue }
            var changed = false
            for i in config.bindings.indices where config.bindings[i].name == "Back" {
                let features = Set(config.bindings[i].conditions.map(\.feature))
                if features == ["leanForward"] {
                    config.bindings[i].conditions += backConditions.filter { $0.feature == "leanRight" }
                    changed = true
                }
            }
            if changed { try? save(config, as: name) }
        }
        UserDefaults.standard.set(true, forKey: key)
    }

    /// One-time fix-up: turning moves from leaning to knee lifts. Saved lean turns are renamed
    /// "(lean)" and switched off (kept so they can be switched back on); knee turns are added.
    static func upgradeKneeTurnsIfNeeded() {
        let key = "BodyPad.upgrade.kneeTurns"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        for name in list() {
            guard case .success(var config) = load(name) else { continue }
            var changed = false
            for i in config.bindings.indices
            where ["Turn left", "Turn right"].contains(config.bindings[i].name)
                && config.bindings[i].conditions.map(\.feature) == ["leanRight"] {
                config.bindings[i].name += " (lean)"
                config.bindings[i].enabled = false
                changed = true
            }
            if !config.bindings.contains(where: { $0.conditions.contains { $0.feature == "legLift" } }) {
                let at = (config.bindings.lastIndex { $0.name.hasPrefix("Turn ") && $0.name.hasSuffix("(lean)") } ?? -1) + 1
                config.bindings.insert(contentsOf: kneeTurns, at: at == 0 ? config.bindings.count : at)
                changed = true
            }
            if changed { try? save(config, as: name) }
        }
        UserDefaults.standard.set(true, forKey: key)
    }

    /// One-time fix-up: walking in place holds W (added where missing), lean-forward is switched
    /// off, and both arms up becomes the auto-run toggle instead of key 5.
    static func upgradeWalkAndAutoRunIfNeeded() {
        let key = "BodyPad.upgrade.walkAndAutoRun"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let walk = defaults.first { $0.name == "Walk in place" }
        for name in list() {
            guard case .success(var config) = load(name) else { continue }
            var changed = false
            if let walk, !config.bindings.contains(where: { $0.conditions.contains { $0.feature == "walking" && $0.op == ">" } }) {
                var b = walk
                b.id = UUID()
                b.conditions = b.conditions.map { var c = $0; c.id = UUID(); return c }
                config.bindings.insert(b, at: 0)
                changed = true
            }
            for i in config.bindings.indices {
                let b = config.bindings[i]
                if b.name == "Forward" && b.key.uppercased() == "W" && b.conditions.map(\.feature) == ["leanForward"] {
                    config.bindings[i].name = "Forward (lean)"
                    config.bindings[i].enabled = false
                    changed = true
                }
                if b.name == "Both arms up" && b.key == "5" {
                    config.bindings[i].name = "Auto-run (both arms up)"
                    config.bindings[i].key = autoRunKey
                    changed = true
                }
            }
            if changed { try? save(config, as: name) }
        }
        UserDefaults.standard.set(true, forKey: key)
    }

    /// One-time fix-up: adds the side-kick quick turns after the knee turns.
    static func upgradeKickTurnsIfNeeded() {
        let key = "BodyPad.upgrade.kickTurns"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        for name in list() {
            guard case .success(var config) = load(name) else { continue }
            guard !config.bindings.contains(where: { $0.conditions.contains { $0.feature.hasSuffix("LegOut") } }) else { continue }
            let at = config.bindings.lastIndex { $0.conditions.contains { $0.feature == "legLift" } }
                .map { $0 + 1 } ?? config.bindings.count
            config.bindings.insert(contentsOf: kickTurns, at: at)
            try? save(config, as: name)
        }
        UserDefaults.standard.set(true, forKey: key)
    }

    /// One-time fix-up: arm-out bindings still on the old 0.8 threshold, which a widescreen camera
    /// hardly ever reaches, move to the new one.
    static func upgradeArmOutIfNeeded() {
        let key = "BodyPad.upgrade.armOutThreshold"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        for name in list() {
            guard case .success(var config) = load(name) else { continue }
            var changed = false
            for i in config.bindings.indices {
                for j in config.bindings[i].conditions.indices {
                    let c = config.bindings[i].conditions[j]
                    if c.feature.hasSuffix("ArmOut") && c.op == ">" && c.on == 0.8 && c.off == 0.6 {
                        config.bindings[i].conditions[j].on = armOutOn
                        config.bindings[i].conditions[j].off = armOutOff
                        changed = true
                    }
                }
            }
            if changed { try? save(config, as: name) }
        }
        UserDefaults.standard.set(true, forKey: key)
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

    /// Lean back, but not while clearly leaning sideways to turn (a sideways lean can also read as back).
    static var backConditions: [Condition] {
        [Condition(feature: "leanForward", op: "<", on: -0.12, off: -0.08),
         Condition(feature: "leanRight", op: "<", on: 0.12, off: 0.12),
         Condition(feature: "leanRight", op: ">", on: -0.12, off: -0.12)]
    }

    /// Hold a knee up to turn that way. A clearly high knee, and not while stepping in place,
    /// so walk-in-place steps don't turn you.
    static var kneeTurns: [KeyBinding] {
        [KeyBinding(name: "Turn left (raise left knee)", key: "LEFT", mode: "hold", cooldown: nil, enabled: true,
                    conditions: [Condition(feature: "legLift", op: ">", on: 0.3, off: 0.2),
                                 Condition(feature: "walking", op: "<", on: 0.5, off: 0.5)]),
         KeyBinding(name: "Turn right (raise right knee)", key: "RIGHT", mode: "hold", cooldown: nil, enabled: true,
                    conditions: [Condition(feature: "legLift", op: "<", on: -0.3, off: -0.2),
                                 Condition(feature: "walking", op: "<", on: 0.5, off: 0.5)])]
    }

    /// Bind WoW's "Toggle Autorun" to this key (BodyPad can't send Num Lock, WoW's default).
    static let autoRunKey = "`"

    /// Kick a leg out to the side for a quick turn that way: the arrow is held 0.5 s (≈ 90° in WoW).
    static var kickTurns: [KeyBinding] {
        [KeyBinding(name: "Quick turn left (kick left leg out)", key: "LEFT", mode: "timed", cooldown: 0.6, enabled: true,
                    holdDuration: 0.5,
                    conditions: [Condition(feature: "leftLegOut", op: ">", on: 0.45, off: 0.3)]),
         KeyBinding(name: "Quick turn right (kick right leg out)", key: "RIGHT", mode: "timed", cooldown: 0.6, enabled: true,
                    holdDuration: 0.5,
                    conditions: [Condition(feature: "rightLegOut", op: ">", on: 0.45, off: 0.3)])]
    }

    /// Arm straight out to the side reads about 0.6: sideways distances come in frame widths, and a
    /// 16:9 camera is wider than tall, so they read smaller than the torso-length unit suggests.
    static let armOutOn = 0.45, armOutOff = 0.35

    static let defaults: [KeyBinding] = [
        KeyBinding(name: "Walk in place", key: "W", mode: "hold", cooldown: nil, enabled: true,
                   conditions: [Condition(feature: "walking", op: ">", on: 0.5, off: 0.5)]),
        KeyBinding(name: "Forward (lean)", key: "W", mode: "hold", cooldown: nil, enabled: false,
                   conditions: [Condition(feature: "leanForward", op: ">", on: 0.12, off: 0.08)]),
        KeyBinding(name: "Back", key: "S", mode: "hold", cooldown: nil, enabled: true,
                   conditions: backConditions),
        KeyBinding(name: "Turn left (lean)", key: "LEFT", mode: "hold", cooldown: nil, enabled: false,
                   conditions: [Condition(feature: "leanRight", op: "<", on: -0.15, off: -0.10)]),
        KeyBinding(name: "Turn right (lean)", key: "RIGHT", mode: "hold", cooldown: nil, enabled: false,
                   conditions: [Condition(feature: "leanRight", op: ">", on: 0.15, off: 0.10)]),
    ] + kneeTurns + kickTurns + [
        KeyBinding(name: "Jump", key: "SPACE", mode: "tap", cooldown: 0.6, enabled: true,
                   conditions: [Condition(feature: "hipRise", op: ">", on: 0.15, off: 0.08)]),
        KeyBinding(name: "Right arm up", key: "1", mode: "tap", cooldown: 0.8, enabled: true,
                   conditions: [Condition(feature: "rightArmRaise", op: ">", on: 0.3, off: 0.15),
                                Condition(feature: "leftArmRaise", op: "<", on: 0.0, off: 0.15)]),
        KeyBinding(name: "Left arm up", key: "2", mode: "tap", cooldown: 0.8, enabled: true,
                   conditions: [Condition(feature: "leftArmRaise", op: ">", on: 0.3, off: 0.15),
                                Condition(feature: "rightArmRaise", op: "<", on: 0.0, off: 0.15)]),
        KeyBinding(name: "Right arm out", key: "3", mode: "tap", cooldown: 0.8, enabled: true,
                   conditions: [Condition(feature: "rightArmOut", op: ">", on: armOutOn, off: armOutOff),
                                Condition(feature: "rightArmRaise", op: "<", on: 0.3, off: 0.4)]),
        KeyBinding(name: "Left arm out", key: "4", mode: "tap", cooldown: 0.8, enabled: true,
                   conditions: [Condition(feature: "leftArmOut", op: ">", on: armOutOn, off: armOutOff),
                                Condition(feature: "leftArmRaise", op: "<", on: 0.3, off: 0.4)]),
        KeyBinding(name: "Auto-run (both arms up)", key: autoRunKey, mode: "tap", cooldown: 1.0, enabled: true,
                   conditions: [Condition(feature: "leftArmRaise", op: ">", on: 0.3, off: 0.15),
                                Condition(feature: "rightArmRaise", op: ">", on: 0.3, off: 0.15)]),
        KeyBinding(name: "Hands together", key: "TAB", mode: "tap", cooldown: 0.6, enabled: true,
                   conditions: [Condition(feature: "handsApart", op: "<", on: 0.25, off: 0.4)]),
        KeyBinding(name: "Turn around (180°)", key: "RIGHT", mode: "timed", cooldown: 1.5, enabled: true,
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
