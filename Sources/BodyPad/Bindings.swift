import Foundation
import CoreGraphics

/// One threshold test on a body readout, with hysteresis:
/// ">" turns on above `on` and stays on while above `off` (off < on).
/// "<" turns on below `on` and stays on while below `off` (off > on).
struct Condition: Codable {
    var feature: String
    var op: String
    var on: Double
    var off: Double
}

struct Binding: Codable, Identifiable {
    var name: String
    var key: String
    var mode: String            // "hold" or "tap"
    var cooldown: Double?       // tap only, seconds
    var enabled: Bool?
    var conditions: [Condition] // all must pass

    var id: String { name }
    var isEnabled: Bool { enabled ?? true }
    var isTap: Bool { mode.lowercased() == "tap" }
}

struct BindingConfig: Codable {
    var bindings: [Binding]
}

extension BodyFeatures {
    static let featureNames = ["leanRight", "leanForward", "hipRise", "leftArmRaise", "rightArmRaise",
                               "leftArmOut", "rightArmOut", "handsApart", "legLift", "stepRate", "walking"]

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
        case "legLift": return legLift
        case "stepRate": return stepRate
        case "walking": return walking
        default: return nil
        }
    }
}

enum BindingStore {
    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BodyPad", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("bindings.json")
    }

    /// Loads bindings.json, writing the defaults first if it doesn't exist.
    static func load() -> Result<[Binding], Error> {
        let url = fileURL
        if !FileManager.default.fileExists(atPath: url.path) {
            writeDefaults()
        }
        do {
            let data = try Data(contentsOf: url)
            return .success(try JSONDecoder().decode(BindingConfig.self, from: data).bindings)
        } catch {
            return .failure(error)
        }
    }

    static func writeDefaults() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(BindingConfig(bindings: defaults)) {
            try? data.write(to: fileURL)
        }
    }

    static let defaults: [Binding] = [
        Binding(name: "Forward", key: "W", mode: "hold", cooldown: nil, enabled: true,
                conditions: [Condition(feature: "leanForward", op: ">", on: 0.12, off: 0.08)]),
        Binding(name: "Walk in place", key: "W", mode: "hold", cooldown: nil, enabled: true,
                conditions: [Condition(feature: "walking", op: ">", on: 0.5, off: 0.5)]),
        Binding(name: "Back", key: "S", mode: "hold", cooldown: nil, enabled: true,
                conditions: [Condition(feature: "leanForward", op: "<", on: -0.12, off: -0.08)]),
        Binding(name: "Turn left", key: "A", mode: "hold", cooldown: nil, enabled: true,
                conditions: [Condition(feature: "leanRight", op: "<", on: -0.15, off: -0.10)]),
        Binding(name: "Turn right", key: "D", mode: "hold", cooldown: nil, enabled: true,
                conditions: [Condition(feature: "leanRight", op: ">", on: 0.15, off: 0.10)]),
        Binding(name: "Jump", key: "SPACE", mode: "tap", cooldown: 0.6, enabled: true,
                conditions: [Condition(feature: "hipRise", op: ">", on: 0.15, off: 0.08)]),
        Binding(name: "Right arm up", key: "1", mode: "tap", cooldown: 0.8, enabled: true,
                conditions: [Condition(feature: "rightArmRaise", op: ">", on: 0.3, off: 0.15),
                             Condition(feature: "leftArmRaise", op: "<", on: 0.0, off: 0.15)]),
        Binding(name: "Left arm up", key: "2", mode: "tap", cooldown: 0.8, enabled: true,
                conditions: [Condition(feature: "leftArmRaise", op: ">", on: 0.3, off: 0.15),
                             Condition(feature: "rightArmRaise", op: "<", on: 0.0, off: 0.15)]),
        Binding(name: "Right arm out", key: "3", mode: "tap", cooldown: 0.8, enabled: true,
                conditions: [Condition(feature: "rightArmOut", op: ">", on: 0.8, off: 0.6),
                             Condition(feature: "rightArmRaise", op: "<", on: 0.3, off: 0.4)]),
        Binding(name: "Left arm out", key: "4", mode: "tap", cooldown: 0.8, enabled: true,
                conditions: [Condition(feature: "leftArmOut", op: ">", on: 0.8, off: 0.6),
                             Condition(feature: "leftArmRaise", op: "<", on: 0.3, off: 0.4)]),
        Binding(name: "Both arms up", key: "5", mode: "tap", cooldown: 1.0, enabled: true,
                conditions: [Condition(feature: "leftArmRaise", op: ">", on: 0.3, off: 0.15),
                             Condition(feature: "rightArmRaise", op: ">", on: 0.3, off: 0.15)]),
        Binding(name: "Hands together", key: "TAB", mode: "tap", cooldown: 0.6, enabled: true,
                conditions: [Condition(feature: "handsApart", op: "<", on: 0.25, off: 0.4)]),
        Binding(name: "Crouch (interact/loot)", key: "CTRL+A", mode: "tap", cooldown: 1.0, enabled: true,
                conditions: [Condition(feature: "hipRise", op: "<", on: -0.2, off: -0.1)]),
    ]
}

/// Turns body readouts into key presses.
/// Several hold bindings may share a key (e.g. lean forward and walk in place both hold W):
/// the key stays down while any of them is active.
final class BindingEngine {
    var bindings: [Binding] = [] {
        didSet { releaseAll() }
    }
    private(set) var active: Set<String> = []
    private var lastFired: [String: Double] = [:]
    private var heldByEngine: Set<KeyCombo> = []
    private let output: KeyOutput

    init(output: KeyOutput = .shared) {
        self.output = output
    }

    func update(features: BodyFeatures, time: Double) {
        var wantedHolds: Set<KeyCombo> = []

        for binding in bindings where binding.isEnabled {
            guard let combo = KeyCombo(binding.key) else { continue }
            let wasActive = active.contains(binding.name)
            let isActive = Self.passes(binding.conditions, features: features, wasActive: wasActive)

            if isActive { active.insert(binding.name) } else { active.remove(binding.name) }

            if binding.isTap {
                if isActive && !wasActive {
                    let last = lastFired[binding.name] ?? -Double.infinity
                    if time - last >= (binding.cooldown ?? 0.5) {
                        output.tap(combo)
                        lastFired[binding.name] = time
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

    private static func passes(_ conditions: [Condition], features: BodyFeatures, wasActive: Bool) -> Bool {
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
