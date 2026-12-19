import Foundation

/// Feature names for configuration files and editors.
extension BodyFeatures {
    public static let featureNames = ["leanRight", "leanForward", "hipRise", "leftArmRaise", "rightArmRaise",
                               "leftArmOut", "rightArmOut", "handsApart", "armsCrossed", "headYaw", "headPitch", "facingAway", "legLift", "leftLegOut", "rightLegOut", "stepRate", "walking"]

    /// Display name and a sensible range for each feature, for the editor.
    public static let featureInfo: [String: (label: String, range: ClosedRange<Double>)] = [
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
        "leftLegOut": ("Left leg out to the side (kick)", -0.3...1.2),
        "rightLegOut": ("Right leg out to the side (kick)", -0.3...1.2),
        "stepRate": ("Steps per second", 0...4),
        "walking": ("Walking (0/1)", 0...1),
    ]

    public func value(named name: String) -> Double? {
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
        case "leftLegOut": return leftLegOut
        case "rightLegOut": return rightLegOut
        case "stepRate": return stepRate
        case "walking": return walking
        default: return nil
        }
    }
}
