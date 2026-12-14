import ApplicationServices
import BodyKit

enum Permissions {
    /// Needed later (M3) to post keyboard events into other apps.
    static var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }

    static func promptForAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}
