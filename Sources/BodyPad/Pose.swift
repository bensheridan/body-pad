import Vision

/// Body joints. "left"/"right" are the *person's* left and right, not the screen's.
enum Joint: String, CaseIterable, Hashable {
    case nose, leftEye, rightEye, leftEar, rightEar, neck
    case leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist, rightWrist
    case root, leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle

    var visionName: VNHumanBodyPoseObservation.JointName {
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

    init?(visionName: VNHumanBodyPoseObservation.JointName) {
        guard let match = Joint.allCases.first(where: { $0.visionName == visionName }) else { return nil }
        self = match
    }

    var isLeft: Bool { rawValue.hasPrefix("left") }
    var isRight: Bool { rawValue.hasPrefix("right") }

    static let bones: [(Joint, Joint)] = [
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
struct Pose {
    struct Point {
        var x: Double
        var y: Double
        var confidence: Double
    }

    var joints: [Joint: Point]

    subscript(joint: Joint) -> Point? { joints[joint] }
}
