import Vision

/// Body joints. "left"/"right" are the *person's* left and right, not the screen's.
public enum Joint: String, CaseIterable, Hashable {
    case nose, leftEye, rightEye, leftEar, rightEar, neck
    case leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist, rightWrist
    case root, leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle

    public var visionName: VNHumanBodyPoseObservation.JointName {
        switch self {
        case .nose: return .nose
        case .leftEye: return .leftEye
        case .rightEye: return .rightEye
        case .leftEar: return .leftEar
        case .rightEar: return .rightEar
        case .neck: return .neck
        case .leftShoulder: return .leftShoulder
        case .rightShoulder: return .rightShoulder
        case .leftElbow: return .leftElbow
        case .rightElbow: return .rightElbow
        case .leftWrist: return .leftWrist
        case .rightWrist: return .rightWrist
        case .root: return .root
        case .leftHip: return .leftHip
        case .rightHip: return .rightHip
        case .leftKnee: return .leftKnee
        case .rightKnee: return .rightKnee
        case .leftAnkle: return .leftAnkle
        case .rightAnkle: return .rightAnkle
        }
    }

    public init?(visionName: VNHumanBodyPoseObservation.JointName) {
        guard let match = Joint.allCases.first(where: { $0.visionName == visionName }) else { return nil }
        self = match
    }

    public var isLeft: Bool { rawValue.hasPrefix("left") }
    public var isRight: Bool { rawValue.hasPrefix("right") }

    public static let bones: [(Joint, Joint)] = [
        (.leftEar, .leftEye), (.leftEye, .nose), (.nose, .rightEye), (.rightEye, .rightEar),
        (.nose, .neck),
        (.neck, .leftShoulder), (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.neck, .rightShoulder), (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.neck, .root),
        (.root, .leftHip), (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.root, .rightHip), (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
    ]
}

/// One frame's pose. Coordinates are normalised 0…1 in the camera image, origin top-left, un-mirrored.
public struct Pose {
    public struct Point {
        public var x: Double
        public var y: Double
        public var confidence: Double

        public init(x: Double, y: Double, confidence: Double) {
            self.x = x
            self.y = y
            self.confidence = confidence
        }
    }

    public var joints: [Joint: Point]

    public init(joints: [Joint: Point]) {
        self.joints = joints
    }

    /// Mean x of the visible shoulders and hips (un-mirrored image coordinates).
    public var centerX: Double? {
        let xs = [Joint.leftShoulder, .rightShoulder, .leftHip, .rightHip].compactMap { joints[$0]?.x }
        guard !xs.isEmpty else { return nil }
        return xs.reduce(0, +) / Double(xs.count)
    }

    /// Vertical extent of the visible joints – a rough measure of how big (close) the person is.
    public var height: Double {
        let ys = joints.values.map(\.y)
        guard let lo = ys.min(), let hi = ys.max() else { return 0 }
        return hi - lo
    }

    public subscript(joint: Joint) -> Point? { joints[joint] }
}
