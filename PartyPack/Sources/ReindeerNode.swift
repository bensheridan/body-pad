import SpriteKit

/// A galloping reindeer facing right, wearing a scarf in its player's colour. The origin is on the ground
/// between its feet.
final class ReindeerNode: SKNode {
    /// Rudolph has the famous nose.
    var isRudolph = false {
        didSet {
            redNose.isHidden = !isRudolph
        }
    }

    private struct Leg {
        let hip = SKNode()
        let knee = SKNode()
        let isFront: Bool
        let phase: CGFloat
    }

    private static let coat = SKColor(red: 0.6, green: 0.38, blue: 0.22, alpha: 1)
    private static let darkCoat = SKColor(red: 0.42, green: 0.25, blue: 0.15, alpha: 1)
    private let body = SKNode()
    private let redNose = SKNode()
    private var legs: [Leg] = []

    init(color: SKColor) {
        super.init()
        addChild(body)
        // Far legs behind the body, near legs in front.
        for (x, front, far, phase) in [(CGFloat(48), true, true, CGFloat(0.7)), (-40, false, true, 3.6), (38, true, false, 0), (-50, false, false, 2.9)] {
            addLeg(x: x, front: front, far: far, phase: phase)
        }
        let picture = SKSpriteNode(texture: Self.bodyTexture(scarf: color), size: CGSize(width: 260, height: 220))
        picture.anchorPoint = CGPoint(x: 0.5, y: 0)
        picture.position.y = 40
        picture.zPosition = 0.3
        body.addChild(picture)

        let glow = SKSpriteNode(texture: Art.flake, size: CGSize(width: 58, height: 58))
        glow.color = .red
        glow.colorBlendFactor = 1
        glow.alpha = 0.35
        glow.run(.repeatForever(.sequence([.scale(to: 1.3, duration: 0.5), .scale(to: 0.9, duration: 0.5)])))
        let nose = SKShapeNode(circleOfRadius: 11)
        nose.fillColor = SKColor(red: 1, green: 0.12, blue: 0.12, alpha: 1)
        nose.strokeColor = Art.ink
        nose.lineWidth = 2
        nose.zPosition = 0.01
        redNose.addChild(glow)
        redNose.addChild(nose)
        redNose.position = CGPoint(x: 122, y: 146)
        redNose.zPosition = 0.4
        redNose.isHidden = true
        body.addChild(redNose)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `distance` in metres drives the gallop, so feet keep pace with the ground. `jump` is 0…1 through a jump.
    func animate(distance: CGFloat, speed: CGFloat, jump: CGFloat?, stumble: CGFloat) {
        let stride = distance * 2 * .pi / 2.6
        let effort = min(speed / 4, 1)
        for leg in legs {
            if let jump {
                // Tuck, then reach for the landing.
                leg.hip.zRotation = leg.isFront ? 1.1 - 0.5 * jump : -0.9 + 0.9 * jump
                leg.knee.zRotation = leg.isFront ? -1.4 * (1 - jump) : -0.5
            } else {
                let p = stride + leg.phase
                leg.hip.zRotation = sin(p) * 0.75 * effort
                leg.knee.zRotation = -max(0, cos(p)) * 1.1 * effort
            }
        }
        if let jump {
            body.zRotation = cos(jump * .pi) * 0.28
            body.position.y = 0
        } else {
            body.zRotation = sin(stride) * 0.07 * effort + stumble
            body.position.y = abs(sin(stride)) * 9 * effort
        }
    }

    private func addLeg(x: CGFloat, front: Bool, far: Bool, phase: CGFloat) {
        let leg = Leg(isFront: front, phase: phase)
        let color = far ? Self.darkCoat : Self.coat
        leg.hip.position = CGPoint(x: x, y: 78)
        leg.hip.zPosition = far ? 0.1 : 0.35
        leg.knee.position.y = -38
        leg.hip.addChild(bone(length: 38, width: 19, color: color))
        leg.knee.addChild(bone(length: 34, width: 13, color: color))
        let hoof = SKShapeNode(rect: CGRect(x: -9, y: -42, width: 21, height: 12), cornerRadius: 4)
        hoof.fillColor = SKColor(red: 0.16, green: 0.1, blue: 0.1, alpha: 1)
        hoof.strokeColor = Art.ink
        hoof.lineWidth = 2
        hoof.zPosition = 0.02
        leg.knee.addChild(hoof)
        leg.hip.addChild(leg.knee)
        body.addChild(leg.hip)
        legs.append(leg)
    }

    private func bone(length: CGFloat, width: CGFloat, color: SKColor) -> SKNode {
        let node = SKShapeNode(rect: CGRect(x: -width / 2, y: -length - width / 3, width: width, height: length + width * 0.66), cornerRadius: width / 2)
        node.fillColor = color
        node.strokeColor = Art.ink
        node.lineWidth = 2.5
        return node
    }

    /// Everything but the legs. 260 × 220, y down; the picture's bottom edge is 40 above the ground.
    private static func bodyTexture(scarf: SKColor) -> SKTexture {
        Art.texture(CGSize(width: 260, height: 220), scale: 2) { c in
            // x: 130 is the middle. y: 220 is 40 above the ground.
            let antlers = CGMutablePath()
            for (dx, dy) in [(CGFloat(0), CGFloat(0)), (-16, 3)] {
                antlers.move(to: CGPoint(x: 212 + dx, y: 86 + dy))
                antlers.addQuadCurve(to: CGPoint(x: 196 + dx, y: 12 + dy), control: CGPoint(x: 172 + dx, y: 52 + dy))
                antlers.move(to: CGPoint(x: 192 + dx, y: 58 + dy))
                antlers.addLine(to: CGPoint(x: 216 + dx, y: 34 + dy))
                antlers.move(to: CGPoint(x: 189 + dx, y: 42 + dy))
                antlers.addLine(to: CGPoint(x: 166 + dx, y: 26 + dy))
            }
            Art.line(c, antlers, Art.ink, 14, cap: .round)
            Art.line(c, antlers, SKColor(red: 0.87, green: 0.74, blue: 0.54, alpha: 1), 8, cap: .round)

            let tail = CGPath(ellipseIn: CGRect(x: 40, y: 118, width: 34, height: 24), transform: nil)
            Art.fill(c, tail, .white)
            Art.line(c, tail, Art.ink, 4)

            // Body and neck in one shape.
            let shape = CGMutablePath()
            shape.move(to: CGPoint(x: 60, y: 150))
            shape.addCurve(to: CGPoint(x: 150, y: 124), control1: CGPoint(x: 58, y: 112), control2: CGPoint(x: 110, y: 126))
            shape.addQuadCurve(to: CGPoint(x: 192, y: 84), control: CGPoint(x: 176, y: 118))
            shape.addLine(to: CGPoint(x: 222, y: 112))
            shape.addQuadCurve(to: CGPoint(x: 190, y: 178), control: CGPoint(x: 202, y: 136))
            shape.addQuadCurve(to: CGPoint(x: 80, y: 188), control: CGPoint(x: 130, y: 196))
            shape.addQuadCurve(to: CGPoint(x: 60, y: 150), control: CGPoint(x: 58, y: 184))
            shape.closeSubpath()
            Art.fill(c, shape, coat)
            c.saveGState()
            c.addPath(shape)
            c.clip()
            Art.fill(c, CGPath(ellipseIn: CGRect(x: 78, y: 172, width: 120, height: 40), transform: nil), SKColor(red: 0.86, green: 0.7, blue: 0.52, alpha: 1))
            c.setFillColor(SKColor(red: 0.9, green: 0.78, blue: 0.62, alpha: 0.9).cgColor)
            for (x, y) in [(84.0, 140.0), (104, 134), (96, 154), (122, 142)] { c.fillEllipse(in: CGRect(x: x, y: y, width: 8, height: 7)) }
            c.restoreGState()
            Art.line(c, shape, Art.ink, 4)

            // Ear, head and muzzle.
            let ear = CGMutablePath()
            ear.move(to: CGPoint(x: 196, y: 92))
            ear.addQuadCurve(to: CGPoint(x: 164, y: 84), control: CGPoint(x: 180, y: 76))
            ear.addQuadCurve(to: CGPoint(x: 198, y: 104), control: CGPoint(x: 176, y: 106))
            Art.fill(c, ear, darkCoat)
            Art.line(c, ear, Art.ink, 4)
            let head = CGMutablePath()
            head.move(to: CGPoint(x: 192, y: 98))
            head.addCurve(to: CGPoint(x: 248, y: 104), control1: CGPoint(x: 198, y: 72), control2: CGPoint(x: 232, y: 78))
            head.addCurve(to: CGPoint(x: 236, y: 130), control1: CGPoint(x: 260, y: 116), control2: CGPoint(x: 252, y: 130))
            head.addCurve(to: CGPoint(x: 192, y: 98), control1: CGPoint(x: 210, y: 134), control2: CGPoint(x: 188, y: 124))
            head.closeSubpath()
            Art.fill(c, head, coat)
            Art.line(c, head, Art.ink, 4)
            c.setFillColor(Art.ink.cgColor)
            c.fillEllipse(in: CGRect(x: 214, y: 94, width: 9, height: 12))
            c.fillEllipse(in: CGRect(x: 242, y: 106, width: 14, height: 12))
            c.setFillColor(SKColor.white.cgColor)
            c.fillEllipse(in: CGRect(x: 218, y: 96, width: 3.5, height: 4))
            let mouth = CGMutablePath()
            mouth.move(to: CGPoint(x: 246, y: 121))
            mouth.addQuadCurve(to: CGPoint(x: 226, y: 118), control: CGPoint(x: 235, y: 127))
            Art.line(c, mouth, Art.ink, 3, cap: .round)

            // Scarf, streaming behind.
            let ends = CGMutablePath()
            ends.move(to: CGPoint(x: 178, y: 118))
            ends.addCurve(to: CGPoint(x: 104, y: 98), control1: CGPoint(x: 156, y: 92), control2: CGPoint(x: 132, y: 118))
            let wrap = CGMutablePath()
            wrap.move(to: CGPoint(x: 178, y: 112))
            wrap.addQuadCurve(to: CGPoint(x: 212, y: 134), control: CGPoint(x: 192, y: 132))
            for path in [ends, wrap] {
                Art.line(c, path, Art.ink, 25, cap: .round)
                Art.line(c, path, scarf, 18, cap: .round)
                Art.line(c, path.copy(dashingWithPhase: 6, lengths: [7, 15]), SKColor(white: 1, alpha: 0.85), 18)
            }
        }
    }
}
