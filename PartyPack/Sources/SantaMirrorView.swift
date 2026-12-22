import SwiftUI
import BodyKit

/// The camera as a festive mirror: a Santa hat on everyone in view, falling snow and a frame.
/// Raise both hands to become a reindeer (antlers and a glowing red nose).
struct SantaMirrorView: View {
    @EnvironmentObject var model: GameModel

    var body: some View {
        ZStack {
            Color.black
            CameraPreview(previewLayer: model.capture.previewLayer)
            HatsOverlay(people: model.everyone, reindeer: model.reindeerIDs, videoSize: model.videoSize)
            SnowOverlay()
            FestiveFrame(count: model.everyone.count)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Hats and antlers

struct HatsOverlay: View {
    let people: [CrowdTracker.Person]
    let reindeer: Set<Int>
    let videoSize: CGSize

    var body: some View {
        Canvas { context, size in
            let rect = aspectFitRect(content: videoSize, in: size)
            for person in people {
                guard let head = Head(pose: person.pose, rect: rect) else { continue }
                if reindeer.contains(person.id) {
                    drawAntlers(in: &context, head: head)
                    drawNose(in: &context, head: head)
                } else {
                    drawHat(in: &context, head: head)
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Where a head is on screen: forehead point, width and tilt.
    struct Head {
        var forehead: CGPoint
        var nose: CGPoint?
        var width: CGFloat
        var angle: CGFloat   // radians, tilt of the line between the eyes/ears

        init?(pose: Pose, rect: CGRect) {
            func screen(_ p: Pose.Point) -> CGPoint {
                CGPoint(x: rect.minX + (1 - p.x) * rect.width, y: rect.minY + p.y * rect.height)
            }
            // Order each pair left-to-right on screen so the angle stays small.
            func pair(_ a: Pose.Point?, _ b: Pose.Point?) -> (CGPoint, CGPoint)? {
                guard let a, let b else { return nil }
                let pa = screen(a), pb = screen(b)
                return pa.x <= pb.x ? (pa, pb) : (pb, pa)
            }

            let ears = pair(pose[.leftEar], pose[.rightEar])
            let eyes = pair(pose[.leftEye], pose[.rightEye])
            let shoulders = pair(pose[.leftShoulder], pose[.rightShoulder])
            let nosePoint = pose[.nose].map(screen)

            let line: (CGPoint, CGPoint)
            let headWidth: CGFloat
            if let ears {
                line = ears
                headWidth = hypot(ears.1.x - ears.0.x, ears.1.y - ears.0.y) * 1.15
            } else if let eyes {
                line = eyes
                headWidth = hypot(eyes.1.x - eyes.0.x, eyes.1.y - eyes.0.y) * 2.6
            } else if let shoulders, nosePoint != nil {
                line = shoulders
                headWidth = hypot(shoulders.1.x - shoulders.0.x, shoulders.1.y - shoulders.0.y) * 0.5
            } else {
                return nil
            }
            guard headWidth > 8 else { return nil }

            let angle = atan2(line.1.y - line.0.y, line.1.x - line.0.x)
            // "Up" for this head, in screen coordinates (y grows downward).
            let up = CGPoint(x: sin(angle), y: -cos(angle))

            let base: CGPoint
            let lift: CGFloat
            if let eyes {
                base = CGPoint(x: (eyes.0.x + eyes.1.x) / 2, y: (eyes.0.y + eyes.1.y) / 2)
                lift = 0.38
            } else if let nosePoint {
                base = nosePoint
                lift = 0.58
            } else {
                base = CGPoint(x: (line.0.x + line.1.x) / 2, y: (line.0.y + line.1.y) / 2)
                lift = 0.33
            }

            forehead = CGPoint(x: base.x + up.x * headWidth * lift, y: base.y + up.y * headWidth * lift)
            nose = nosePoint
            width = headWidth
            self.angle = angle
        }
    }

    private func drawHat(in context: inout GraphicsContext, head: Head) {
        var ctx = context
        ctx.translateBy(x: head.forehead.x, y: head.forehead.y)
        ctx.rotate(by: .radians(head.angle))
        let w = head.width

        // Red cone, flopping over to the right with a pom-pom on the end.
        var cone = Path()
        cone.move(to: CGPoint(x: -w * 0.55, y: -w * 0.05))
        cone.addQuadCurve(to: CGPoint(x: w * 0.75, y: -w * 0.75), control: CGPoint(x: -w * 0.15, y: -w * 1.25))
        cone.addQuadCurve(to: CGPoint(x: w * 0.55, y: -w * 0.05), control: CGPoint(x: w * 0.45, y: -w * 0.45))
        cone.closeSubpath()
        ctx.fill(cone, with: .color(Color(red: 0.85, green: 0.08, blue: 0.1)))
        ctx.stroke(cone, with: .color(Color(red: 0.55, green: 0.02, blue: 0.05)), lineWidth: max(2, w * 0.02))

        // White fur band.
        let band = CGRect(x: -w * 0.65, y: -w * 0.16, width: w * 1.3, height: w * 0.28)
        ctx.fill(Path(roundedRect: band, cornerRadius: w * 0.14), with: .color(.white))

        // Pom-pom.
        let r = w * 0.15
        ctx.fill(Path(ellipseIn: CGRect(x: w * 0.75 - r, y: -w * 0.75 - r, width: r * 2, height: r * 2)), with: .color(.white))
    }

    private func drawAntlers(in context: inout GraphicsContext, head: Head) {
        var ctx = context
        ctx.translateBy(x: head.forehead.x, y: head.forehead.y)
        ctx.rotate(by: .radians(head.angle))
        let w = head.width
        let brown = Color(red: 0.45, green: 0.27, blue: 0.12)

        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            var antler = Path()
            // Main beam.
            antler.move(to: CGPoint(x: s * w * 0.25, y: 0))
            antler.addQuadCurve(to: CGPoint(x: s * w * 0.7, y: -w * 1.0), control: CGPoint(x: s * w * 0.65, y: -w * 0.35))
            // Tines.
            antler.move(to: CGPoint(x: s * w * 0.45, y: -w * 0.35))
            antler.addLine(to: CGPoint(x: s * w * 0.85, y: -w * 0.5))
            antler.move(to: CGPoint(x: s * w * 0.58, y: -w * 0.65))
            antler.addLine(to: CGPoint(x: s * w * 0.35, y: -w * 0.95))
            antler.move(to: CGPoint(x: s * w * 0.66, y: -w * 0.85))
            antler.addLine(to: CGPoint(x: s * w * 0.95, y: -w * 1.05))
            ctx.stroke(antler, with: .color(brown),
                       style: StrokeStyle(lineWidth: max(4, w * 0.09), lineCap: .round, lineJoin: .round))
        }
    }

    private func drawNose(in context: inout GraphicsContext, head: Head) {
        guard let nose = head.nose else { return }
        let r = head.width * 0.13
        var glow = context
        glow.addFilter(.shadow(color: .red, radius: r * 1.2))
        glow.fill(Path(ellipseIn: CGRect(x: nose.x - r, y: nose.y - r, width: r * 2, height: r * 2)),
                  with: .color(Color(red: 1, green: 0.1, blue: 0.1)))
        let shine = r * 0.35
        context.fill(Path(ellipseIn: CGRect(x: nose.x - r * 0.4, y: nose.y - r * 0.55, width: shine, height: shine)),
                     with: .color(.white.opacity(0.8)))
    }

    private func aspectFitRect(content: CGSize, in container: CGSize) -> CGRect {
        guard content.width > 0, content.height > 0 else { return CGRect(origin: .zero, size: container) }
        let scale = min(container.width / content.width, container.height / content.height)
        let size = CGSize(width: content.width * scale, height: content.height * scale)
        return CGRect(x: (container.width - size.width) / 2, y: (container.height - size.height) / 2,
                      width: size.width, height: size.height)
    }
}

// MARK: - Snow

struct SnowOverlay: View {
    private struct Flake {
        let x: Double, y: Double, speed: Double, size: Double, sway: Double
    }

    // Static so the flakes don't get re-randomised every time the view updates.
    private static let flakes: [Flake] = (0..<140).map { _ in
        Flake(x: .random(in: 0...1), y: .random(in: 0...1), speed: .random(in: 0.04...0.12),
              size: .random(in: 3...9), sway: .random(in: 0...(2 * .pi)))
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                for flake in Self.flakes {
                    let y = (flake.y + t * flake.speed).truncatingRemainder(dividingBy: 1)
                    let x = flake.x + sin(t * 0.8 + flake.sway) * 0.01
                    let point = CGPoint(x: x * size.width, y: y * size.height)
                    context.fill(Path(ellipseIn: CGRect(x: point.x, y: point.y, width: flake.size, height: flake.size)),
                                 with: .color(.white.opacity(0.75)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Frame

struct FestiveFrame: View {
    let count: Int

    var body: some View {
        VStack {
            Spacer()
            // At the bottom, where it can't cover anyone's face or hat.
            Text("🎄 Merry Christmas! 🎄")
                .font(.system(size: 72, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .red, radius: 12)
            HStack {
                Text(count == 0 ? "Come and stand in front of the camera" :
                     count == 1 ? "1 elf spotted 🧝" : "\(count) elves spotted 🧝")
                Spacer()
                Text("Raise both hands to become a reindeer 🦌")
            }
            .font(.title2.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 60)
            .padding(.vertical, 24)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
        }
        .overlay(alignment: .topLeading) { corner("🎁⭐️") }
        .overlay(alignment: .topTrailing) { corner("⭐️🎁") }
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .strokeBorder(
                    LinearGradient(colors: [.red, .green, .red, .green], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 18
                )
        )
        .allowsHitTesting(false)
    }

    private func corner(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 64))
            .padding(40)
    }
}
