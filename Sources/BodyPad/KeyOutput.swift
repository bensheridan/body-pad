import CoreGraphics
import Foundation
import BodyKit

/// A key plus optional modifiers, parsed from strings like "W", "SPACE", "LEFT", "CTRL+A", "SHIFT+1".
struct KeyCombo: Hashable {
    var key: CGKeyCode
    var modifiers: [Modifier]
    /// 0 left, 1 right, 2 middle – set for "LMB" / "RMB" / "MMB"; `key` is then unused.
    var mouseButton: Int? = nil

    enum Modifier: String, CaseIterable, Hashable {
        case ctrl, shift, alt, cmd

        var keyCode: CGKeyCode {
            switch self {
            case .ctrl: return 59
            case .shift: return 56
            case .alt: return 58
            case .cmd: return 55
            }
        }

        var flag: CGEventFlags {
            switch self {
            case .ctrl: return .maskControl
            case .shift: return .maskShift
            case .alt: return .maskAlternate
            case .cmd: return .maskCommand
            }
        }

        init?(name: String) {
            switch name.uppercased() {
            case "CTRL", "CONTROL": self = .ctrl
            case "SHIFT": self = .shift
            case "ALT", "OPT", "OPTION": self = .alt
            case "CMD", "COMMAND": self = .cmd
            default: return nil
            }
        }
    }

    var flags: CGEventFlags {
        modifiers.reduce(into: CGEventFlags()) { $0.insert($1.flag) }
    }

    init?(_ text: String) {
        let parts = text.split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let last = parts.last else { return nil }
        var mods: [Modifier] = []
        for part in parts.dropLast() {
            guard let m = Modifier(name: part) else { return nil }
            mods.append(m)
        }
        modifiers = mods
        if let button = KeyCombo.mouseButtons[last.uppercased()] {
            key = 0
            mouseButton = button
        } else if let code = KeyOutput.keyCodes[last.uppercased()] {
            key = code
        } else {
            return nil
        }
    }

    static let mouseButtons: [String: Int] = [
        "LMB": 0, "MOUSE1": 0, "RMB": 1, "MOUSE2": 1, "MMB": 2, "MOUSE3": 2,
    ]
}

/// Posts synthetic key events to whatever app is frontmost. Needs Accessibility permission.
final class KeyOutput {
    static let shared = KeyOutput()

    private let source = CGEventSource(stateID: .hidSystemState)
    /// Keys currently pressed by BodyPad.
    private(set) var held: Set<KeyCombo> = []
    /// Keys held with down() until up(), and running timed holds per key. A key is released only
    /// when nothing holds it any more, so a timed turn isn't cut short by a hold on the same key
    /// letting go (or the other way round).
    private var steady: Set<KeyCombo> = []
    private var timed: [KeyCombo: Int] = [:]
    private var generation = 0

    func down(_ combo: KeyCombo) {
        steady.insert(combo)
        pressIfNeeded(combo)
    }

    func up(_ combo: KeyCombo) {
        steady.remove(combo)
        releaseIfUnused(combo)
    }

    func tap(_ combo: KeyCombo) {
        press(combo)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.release(combo)
        }
    }

    /// Holds a key for a fixed time (e.g. D for 1 s ≈ a 180° turn in WoW).
    /// Released early if releaseAll() runs first (disarm, pause, tracking loss).
    func hold(_ combo: KeyCombo, for duration: Double) {
        timed[combo, default: 0] += 1
        pressIfNeeded(combo)
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.generation == gen else { return }
            let left = (self.timed[combo] ?? 1) - 1
            self.timed[combo] = left > 0 ? left : nil
            self.releaseIfUnused(combo)
        }
    }

    func releaseAll() {
        for combo in held { release(combo) }
        held.removeAll()
        steady.removeAll()
        timed.removeAll()
        generation += 1
    }

    private func pressIfNeeded(_ combo: KeyCombo) {
        guard !held.contains(combo) else { return }
        press(combo)
        held.insert(combo)
    }

    private func releaseIfUnused(_ combo: KeyCombo) {
        guard held.contains(combo), !steady.contains(combo), timed[combo] == nil else { return }
        release(combo)
        held.remove(combo)
    }

    private func press(_ combo: KeyCombo) {
        var flags = CGEventFlags()
        for m in combo.modifiers {
            flags.insert(m.flag)
            post(m.keyCode, down: true, flags: flags)
        }
        if let button = combo.mouseButton {
            postMouse(button, down: true, flags: flags)
        } else {
            post(combo.key, down: true, flags: flags)
        }
    }

    private func release(_ combo: KeyCombo) {
        var flags = combo.flags
        if let button = combo.mouseButton {
            postMouse(button, down: false, flags: flags)
        } else {
            post(combo.key, down: false, flags: flags)
        }
        for m in combo.modifiers.reversed() {
            flags.remove(m.flag)
            post(m.keyCode, down: false, flags: flags)
        }
    }

    /// Mouse buttons currently held by BodyPad (0 left, 1 right, 2 middle).
    var heldMouseButtons: Set<Int> {
        Set(held.compactMap { $0.mouseButton })
    }

    private func postMouse(_ button: Int, down: Bool, flags: CGEventFlags) {
        let location = CGEvent(source: nil)?.location ?? .zero
        let type: CGEventType
        let cgButton: CGMouseButton
        switch button {
        case 0:
            type = down ? .leftMouseDown : .leftMouseUp
            cgButton = .left
        case 1:
            type = down ? .rightMouseDown : .rightMouseUp
            cgButton = .right
        default:
            type = down ? .otherMouseDown : .otherMouseUp
            cgButton = .center
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                  mouseCursorPosition: location, mouseButton: cgButton) else { return }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    private func post(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
        var flags = flags
        if KeyOutput.arrowKeyCodes.contains(key) { flags.formUnion([.maskNumericPad, .maskSecondaryFn]) }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    /// US-layout virtual key codes (Carbon kVK_* values).
    static let keyCodes: [String: CGKeyCode] = [
        "A": 0, "S": 1, "D": 2, "F": 3, "H": 4, "G": 5, "Z": 6, "X": 7, "C": 8, "V": 9,
        "B": 11, "Q": 12, "W": 13, "E": 14, "R": 15, "Y": 16, "T": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
        "-": 27, "8": 28, "0": 29, "]": 30, "O": 31, "U": 32, "[": 33, "I": 34, "P": 35,
        "RETURN": 36, "L": 37, "J": 38, "'": 39, "K": 40, ";": 41, "\\": 42, ",": 43,
        "/": 44, "N": 45, "M": 46, ".": 47, "TAB": 48, "SPACE": 49, "`": 50, "ESCAPE": 53,
        "F1": 122, "F2": 120, "F3": 99, "F4": 118, "F5": 96, "F6": 97,
        "LEFT": 123, "RIGHT": 124, "DOWN": 125, "UP": 126,
    ]

    /// Arrow keys: real presses carry the numeric-pad and fn flags, and some apps expect them.
    static let arrowKeyCodes: Set<CGKeyCode> = [123, 124, 125, 126]
}
