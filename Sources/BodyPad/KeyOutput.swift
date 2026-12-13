import CoreGraphics
import Foundation

/// A key plus optional modifiers, parsed from strings like "W", "SPACE", "CTRL+A", "SHIFT+1".
struct KeyCombo: Hashable {
    var key: CGKeyCode
    var modifiers: [Modifier]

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
        guard let last = parts.last, let code = KeyOutput.keyCodes[last.uppercased()] else { return nil }
        var mods: [Modifier] = []
        for part in parts.dropLast() {
            guard let m = Modifier(name: part) else { return nil }
            mods.append(m)
        }
        key = code
        modifiers = mods
    }
}

/// Posts synthetic key events to whatever app is frontmost. Needs Accessibility permission.
final class KeyOutput {
    static let shared = KeyOutput()

    private let source = CGEventSource(stateID: .hidSystemState)
    private(set) var held: Set<KeyCombo> = []

    func down(_ combo: KeyCombo) {
        guard !held.contains(combo) else { return }
        press(combo)
        held.insert(combo)
    }

    func up(_ combo: KeyCombo) {
        guard held.contains(combo) else { return }
        release(combo)
        held.remove(combo)
    }

    func tap(_ combo: KeyCombo) {
        press(combo)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.release(combo)
        }
    }

    func releaseAll() {
        for combo in held { release(combo) }
        held.removeAll()
    }

    private func press(_ combo: KeyCombo) {
        var flags = CGEventFlags()
        for m in combo.modifiers {
            flags.insert(m.flag)
            post(m.keyCode, down: true, flags: flags)
        }
        post(combo.key, down: true, flags: flags)
    }

    private func release(_ combo: KeyCombo) {
        var flags = combo.flags
        post(combo.key, down: false, flags: flags)
        for m in combo.modifiers.reversed() {
            flags.remove(m.flag)
            post(m.keyCode, down: false, flags: flags)
        }
    }

    private func post(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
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
    ]
}
