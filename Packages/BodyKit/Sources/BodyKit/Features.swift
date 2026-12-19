import Foundation

/// Your neutral stance, captured by the 3-second calibration.
public struct Calibration: Codable {
    public var hipMidY: Double
    public var torsoLength: Double           // shoulder-mid to hip-mid, used as the unit for everything
    public var shoulderHipWidthRatio: Double
    public var leanXOffset: Double           // shoulder-mid x minus hip-mid x when standing straight
    public var neutral: [String: Double]? = nil  // each feature's value in the neutral stance (for pose capture)

    private static let defaultsKey = "BodyPad.calibration"

    public static func load() -> Calibration? {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(Calibration.self, from: data)
    }

    public func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }

    /// Average feature values over the calibration samples, measured against this calibration.
    public func withNeutral(from samples: [Pose]) -> Calibration {
        var sums: [String: Double] = [:], counts: [String: Int] = [:]
        for pose in samples {
            let f = FeatureExtractor.compute(pose, calibration: self)
            for name in BodyFeatures.featureNames {
                if let v = f.value(named: name) {
                    sums[name, default: 0] += v
                    counts[name, default: 0] += 1
                }
            }
        }
        var copy = self
        copy.neutral = sums.reduce(into: [:]) { result, item in
            result[item.key] = item.value / Double(counts[item.key] ?? 1)
        }
        return copy
    }

    public static func clear() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    /// Averages the samples captured while you stood still.
    public static func from(samples: [Pose]) -> Calibration? {
        var hipYs: [Double] = [], torsos: [Double] = [], ratios: [Double] = [], offsets: [Double] = []
        for pose in samples {
            guard let ls = pose[.leftShoulder], let rs = pose[.rightShoulder],
                  let lh = pose[.leftHip], let rh = pose[.rightHip] else { continue }
            let s = Geometry.mid(ls, rs), h = Geometry.mid(lh, rh)
            let hipWidth = Geometry.distance(lh, rh)
            guard hipWidth > 0.001 else { continue }
            hipYs.append(h.y)
            torsos.append(Geometry.distance(s, h))
            ratios.append(Geometry.distance(ls, rs) / hipWidth)
            offsets.append(s.x - h.x)
        }
        guard hipYs.count >= 10 else { return nil }
        return Calibration(
            hipMidY: Geometry.mean(hipYs),
            torsoLength: Geometry.mean(torsos),
            shoulderHipWidthRatio: Geometry.mean(ratios),
            leanXOffset: Geometry.mean(offsets)
        )
    }
}

/// Body measurements in "torso lengths", relative to your calibrated neutral stance.
/// Left/right are YOUR left/right. Nil means the joints needed weren't visible.
public struct BodyFeatures {
    public var leanRight: Double?      // + leaning to your right, - to your left
    public var leanForward: Double?    // + toward the camera, - away (experimental: twisting also reads as negative)
    public var hipRise: Double?        // + jumping, - crouching
    public var leftArmRaise: Double?   // + wrist above shoulder
    public var rightArmRaise: Double?
    public var leftArmOut: Double?     // + wrist out to the side, away from the body
    public var rightArmOut: Double?
    public var handsApart: Double?     // distance between wrists; small = hands together
    public var armsCrossed: Double?    // + wrists crossed over in front of the body, -1 when not in front
    public var headYaw: Double?        // + head turned to your right, - to your left
    public var facingAway: Double?     // 1 while your back is to the camera (face hidden, body visible), else 0
    public var headPitch: Double?      // nose height above the shoulders; rises when you look up
    public var legLift: Double?        // + left leg higher, - right leg higher (ankles, falling back to knees)
    public var leftLegOut: Double?     // + left foot out to your left, away from the hip (side kick)
    public var rightLegOut: Double?    // + right foot out to your right
    public var stepRate: Double?       // alternating steps per second, from the step detector
    public var walking: Double?        // 1 while stepping in place, else 0

    public init() {}

    public struct Row {
        public let label: String
        public let key: KeyPath<BodyFeatures, Double?>
        public let range: ClosedRange<Double>
        public init(_ label: String, _ key: KeyPath<BodyFeatures, Double?>, _ range: ClosedRange<Double>) {
            self.label = label; self.key = key; self.range = range
        }
    }

    public static let rows: [Row] = [
        Row("Lean right/left", \.leanRight, -0.5...0.5),
        Row("Lean fwd/back", \.leanForward, -0.3...0.3),
        Row("Jump/crouch", \.hipRise, -0.5...0.5),
        Row("L arm raise", \.leftArmRaise, -1.5...1.5),
        Row("R arm raise", \.rightArmRaise, -1.5...1.5),
        Row("L arm out", \.leftArmOut, -0.5...1.5),
        Row("R arm out", \.rightArmOut, -0.5...1.5),
        Row("Hands apart", \.handsApart, 0...2.5),
        Row("Arms crossed", \.armsCrossed, -1...1),
        Row("Head turn R/L", \.headYaw, -0.3...0.3),
        Row("Facing away", \.facingAway, 0...1),
        Row("Head height", \.headPitch, 0...0.8),
        Row("Leg lift L/R", \.legLift, -0.5...0.5),
        Row("L leg out (kick)", \.leftLegOut, -0.3...1.2),
        Row("R leg out (kick)", \.rightLegOut, -0.3...1.2),
        Row("Steps/sec", \.stepRate, 0...4),
        Row("Walking", \.walking, 0...1),
    ]
}

public enum FeatureExtractor {
    public static func compute(_ pose: Pose, calibration: Calibration?) -> BodyFeatures {
        var f = BodyFeatures()
        let ls = pose[.leftShoulder], rs = pose[.rightShoulder]
        let lh = pose[.leftHip], rh = pose[.rightHip]

        let shoulderMid = (ls != nil && rs != nil) ? Geometry.mid(ls!, rs!) : nil
        let hipMid = (lh != nil && rh != nil) ? Geometry.mid(lh!, rh!) : nil

        // Unit of measurement: calibrated torso length, else the current one.
        var unit = calibration?.torsoLength
        if unit == nil, let s = shoulderMid, let h = hipMid { unit = Geometry.distance(s, h) }
        guard let unit, unit > 0.01 else { return f }

        // The camera image is NOT mirrored, so your right side has the smaller image x.
        if let s = shoulderMid, let h = hipMid {
            let dx = (s.x - h.x) - (calibration?.leanXOffset ?? 0)
            f.leanRight = -dx / unit
        }

        if let cal = calibration, let ls, let rs, let lh, let rh {
            // Full distances, not just the horizontal gap: leaning sideways tilts the shoulder line,
            // which shrinks the horizontal gap and would read as leaning back.
            let hipWidth = Geometry.distance(lh, rh)
            if hipWidth > 0.001 {
                let ratio = Geometry.distance(ls, rs) / hipWidth
                f.leanForward = ratio / cal.shoulderHipWidthRatio - 1
            }
        }

        if let cal = calibration, let h = hipMid {
            f.hipRise = (cal.hipMidY - h.y) / unit   // image y grows downward
        }

        if let ls, let lw = pose[.leftWrist] {
            f.leftArmRaise = (ls.y - lw.y) / unit
            f.leftArmOut = (lw.x - ls.x) / unit      // your left is image right
        }
        if let rs, let rw = pose[.rightWrist] {
            f.rightArmRaise = (rs.y - rw.y) / unit
            f.rightArmOut = (rs.x - rw.x) / unit
        }
        if let nose = pose[.nose], let s = shoulderMid {
            f.headYaw = -(nose.x - s.x) / unit       // your right is image left
            f.headPitch = (s.y - nose.y) / unit
        }

        // Back to the camera: body visible but no face. (Ears are ignored – they show from behind.)
        if shoulderMid != nil && hipMid != nil {
            let faceVisible = pose[.nose] != nil || pose[.leftEye] != nil || pose[.rightEye] != nil
            f.facingAway = faceVisible ? 0 : 1
        }

        // Arms crossed: your left wrist normally sits image-right of your right wrist; crossed, they swap.
        // Only counts with both wrists in front of the torso (shoulder height down to the hips).
        if let lw = pose[.leftWrist], let rw = pose[.rightWrist], let s = shoulderMid, let h = hipMid {
            let crossing = (rw.x - lw.x) / unit
            let top = s.y - 0.15 * unit
            let inFront = [lw.y, rw.y].allSatisfy { $0 > top && $0 < h.y }
            f.armsCrossed = inFront ? crossing : -1
        }
        if let lw = pose[.leftWrist], let rw = pose[.rightWrist] {
            f.handsApart = Geometry.distance(Geometry.P(x: lw.x, y: lw.y), Geometry.P(x: rw.x, y: rw.y)) / unit
        }
        if let la = pose[.leftAnkle], let ra = pose[.rightAnkle] {
            f.legLift = (ra.y - la.y) / unit
        } else if let lk = pose[.leftKnee], let rk = pose[.rightKnee] {
            f.legLift = (rk.y - lk.y) / unit
        }
        // Side kick: how far each foot (or knee) is out past its hip. Your left side has the larger image x.
        if let lh, let foot = pose[.leftAnkle] ?? pose[.leftKnee] {
            f.leftLegOut = (foot.x - lh.x) / unit
        }
        if let rh, let foot = pose[.rightAnkle] ?? pose[.rightKnee] {
            f.rightLegOut = (rh.x - foot.x) / unit
        }
        return f
    }
}

public enum Geometry {
    public struct P { var x: Double; var y: Double }

    public static func mid(_ a: Pose.Point, _ b: Pose.Point) -> P { P(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    public static func distance(_ a: P, _ b: P) -> Double { hypot(a.x - b.x, a.y - b.y) }
    public static func distance(_ a: Pose.Point, _ b: Pose.Point) -> Double { hypot(a.x - b.x, a.y - b.y) }
    public static func mean(_ values: [Double]) -> Double { values.reduce(0, +) / Double(values.count) }
}

/// Detects stepping in place: a step is counted each time the raised leg switches sides.
/// Walking needs at least two steps, and stops if no step has come for `walkTimeout`.
public final class StepDetector {
    public init() {}

    public var liftThreshold = 0.10
    public var walkTimeout = 0.8
    public var window = 2.0

    private var lastSide = 0
    private var stepTimes: [Double] = []

    public func reset() {
        lastSide = 0
        stepTimes.removeAll()
    }

    public func update(legLift: Double?, time: Double) -> (walking: Bool, stepRate: Double) {
        if let lift = legLift {
            let side = lift > liftThreshold ? 1 : (lift < -liftThreshold ? -1 : 0)
            if side != 0 && side != lastSide {
                stepTimes.append(time)
                lastSide = side
            }
        }
        stepTimes.removeAll { time - $0 > window }
        let recent = stepTimes.last.map { time - $0 < walkTimeout } ?? false
        let walking = recent && stepTimes.count >= 2
        if !walking && !recent { lastSide = 0 }
        return (walking, Double(stepTimes.count) / window)
    }
}

/// Only reports facing away once the face has been hidden for `confirm` seconds,
/// so a hand passing over your face doesn't spin you round.
public final class FacingDetector {
    public init() {}

    public var confirm = 0.2
    private var awaySince: Double?

    public func update(raw: Double?, time: Double) -> Double? {
        guard let raw else {
            awaySince = nil
            return nil
        }
        if raw > 0.5 {
            let since = awaySince ?? time
            awaySince = since
            return time - since >= confirm ? 1 : 0
        }
        awaySince = nil
        return 0
    }
}

extension BodyFeatures {
    /// While your back is to the camera, left and right are mirrored and most readouts are
    /// misleading, so bindings only see the facing-away signal.
    public static let facingAwayOnly: BodyFeatures = {
        var f = BodyFeatures()
        f.facingAway = 1
        return f
    }()
}
