import Vision
import CoreVideo

final class PoseEstimator {
    private let request = VNDetectHumanBodyPoseRequest()
    var minimumConfidence: Float = 0.3

    func estimate(pixelBuffer: CVPixelBuffer) -> Pose? {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        // If several people are visible, take the most confident one.
        guard let observation = request.results?.max(by: { $0.confidence < $1.confidence }),
              let points = try? observation.recognizedPoints(.all) else { return nil }

        var joints: [Joint: Pose.Point] = [:]
        for (name, point) in points where point.confidence >= minimumConfidence {
            guard let joint = Joint(visionName: name) else { continue }
            // Vision uses a bottom-left origin; flip to top-left for drawing.
            joints[joint] = Pose.Point(x: point.location.x, y: 1 - point.location.y, confidence: Double(point.confidence))
        }
        return joints.isEmpty ? nil : Pose(joints: joints)
    }
}
