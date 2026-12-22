import SpriteKit

/// Christmas Shapes' setting: a clearing in a snowy forest under green northern lights, with a spotlight
/// on the gingerbread figure in the middle.
final class ShapesStage: SKNode {
    init(size: CGSize) {
        super.init()
        let ground: CGFloat = 190
        let image = Art.image(size, scale: 1) { c in
            // Drawn with y downward.
            let snowLine = size.height - ground
            Art.gradient(c, CGRect(x: 0, y: 0, width: size.width, height: size.height),
                         [SKColor(red: 0.02, green: 0.09, blue: 0.12, alpha: 1), SKColor(red: 0.06, green: 0.33, blue: 0.29, alpha: 1)])
            for _ in 0..<80 {
                let r = CGFloat.random(in: 1...2.4)
                c.setFillColor(SKColor(white: 1, alpha: .random(in: 0.3...0.8)).cgColor)
                c.fillEllipse(in: CGRect(x: .random(in: 0...size.width), y: .random(in: 0...(snowLine * 0.7)), width: r * 2, height: r * 2))
            }
            Art.gradient(c, CGRect(x: 0, y: snowLine, width: size.width, height: ground),
                         [SKColor(red: 0.4, green: 0.62, blue: 0.64, alpha: 1), SKColor(red: 0.62, green: 0.8, blue: 0.82, alpha: 1)])
            // Spotlight and its pool on the snow.
            let beam = CGMutablePath()
            beam.addLines(between: [CGPoint(x: size.width / 2 - 70, y: 0), CGPoint(x: size.width / 2 + 70, y: 0),
                                    CGPoint(x: size.width / 2 + 370, y: size.height - 90), CGPoint(x: size.width / 2 - 370, y: size.height - 90)])
            beam.closeSubpath()
            Art.fill(c, beam, SKColor(red: 1, green: 0.95, blue: 0.7, alpha: 0.1))
            c.setFillColor(SKColor(red: 1, green: 0.96, blue: 0.75, alpha: 0.45).cgColor)
            c.fillEllipse(in: CGRect(x: size.width / 2 - 370, y: size.height - 145, width: 740, height: 110))
        }
        let backdrop = SKSpriteNode(texture: SKTexture(image: image), size: size)
        backdrop.anchorPoint = .zero
        backdrop.zPosition = -40
        addChild(backdrop)

        // Taller trees towards the edges, leaving the middle clear.
        for x in stride(from: CGFloat(20), through: size.width, by: 105) {
            let edge = abs(x - size.width / 2) / (size.width / 2)
            guard edge > 0.3 else { continue }
            let height = 180 + 330 * edge * edge + .random(in: -30...30)
            let pine = SKSpriteNode(texture: Art.pine, size: CGSize(width: height * 0.6, height: height))
            pine.anchorPoint = CGPoint(x: 0.5, y: 0)
            pine.position = CGPoint(x: x, y: ground - 18)
            pine.zPosition = -38
            pine.color = SKColor(red: 0.04, green: 0.2, blue: 0.2, alpha: 1)
            pine.colorBlendFactor = 0.35    // set back into the dusk
            addChild(pine)
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// The shape to copy, as a gingerbread figure with a glow that shows how well it was matched.
/// The origin is between the hips.
final class GingerbreadNode: SKNode {
    static let waitingGlow = SKColor(red: 1, green: 0.85, blue: 0.3, alpha: 1)
    private static let canvas = CGSize(width: 720, height: 840)
    private static let hips = CGPoint(x: 360, y: 335)    // from the bottom-left of the picture
    private let cookie = SKSpriteNode()
    private let glow = SKSpriteNode()

    override init() {
        super.init()
        for (node, z) in [(glow, CGFloat(0)), (cookie, 0.1)] {
            node.size = Self.canvas
            node.anchorPoint = CGPoint(x: Self.hips.x / Self.canvas.width, y: Self.hips.y / Self.canvas.height)
            node.zPosition = z
            addChild(node)
        }
        glow.colorBlendFactor = 1
        glow.alpha = 0.5
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setGlow(_ color: SKColor) { glow.color = color }

    func show(_ shape: ShapePose) {
        let u: CGFloat = 120
        func step(_ from: CGPoint, _ degrees: Double, _ length: CGFloat) -> CGPoint {
            let r = CGFloat(degrees * .pi / 180)
            return CGPoint(x: from.x + cos(r) * length * u, y: from.y + sin(r) * length * u)
        }
        let limbs = CGMutablePath(), icing = CGMutablePath()
        func limb(from start: CGPoint, _ upper: Double, _ upperLength: CGFloat, _ lower: Double, _ lowerLength: CGFloat) {
            let joint = step(start, upper, upperLength)
            limbs.addLines(between: [start, joint, step(joint, lower, lowerLength)])
            // A band of icing across the wrist or ankle.
            let band = step(joint, lower, lowerLength * 0.8)
            icing.move(to: step(band, lower + 90, 0.17))
            icing.addLine(to: step(band, lower - 90, 0.17))
        }
        let leftShoulder = CGPoint(x: -0.5 * u, y: 1.5 * u), rightShoulder = CGPoint(x: 0.5 * u, y: 1.5 * u)
        let leftHip = CGPoint(x: -0.32 * u, y: 0), rightHip = CGPoint(x: 0.32 * u, y: 0)
        limb(from: leftShoulder, shape.leftUpperArm, 1, shape.leftForearm, 0.9)
        limb(from: rightShoulder, shape.rightUpperArm, 1, shape.rightForearm, 0.9)
        limb(from: leftHip, shape.leftThigh, 1.2, shape.leftShin, 1.1)
        limb(from: rightHip, shape.rightThigh, 1.2, shape.rightShin, 1.1)
        limbs.addLines(between: [leftShoulder, rightShoulder, rightHip, leftHip])
        limbs.closeSubpath()
        let body = CGMutablePath()
        body.addLines(between: [leftShoulder, rightShoulder, rightHip, leftHip])
        body.closeSubpath()
        let headCenter = CGPoint(x: 0, y: 2.3 * u)
        func circle(_ center: CGPoint, _ r: CGFloat) -> CGPath {
            CGPath(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2), transform: nil)
        }

        func picture(_ draw: @escaping (CGContext) -> Void) -> SKTexture {
            Art.texture(Self.canvas) { c in
                c.translateBy(x: Self.hips.x, y: Self.canvas.height - Self.hips.y)
                c.scaleBy(x: 1, y: -1)    // y up, from the hips
                draw(c)
            }
        }
        glow.texture = picture { c in
            for width in [CGFloat(106), 92] {
                Art.line(c, limbs, SKColor(white: 1, alpha: 0.6), width, cap: .round)
                Art.fill(c, circle(headCenter, 50 + width / 2 - 18), SKColor(white: 1, alpha: 0.6))
            }
        }
        cookie.texture = picture { c in
            let brown = SKColor(red: 0.76, green: 0.47, blue: 0.24, alpha: 1)
            Art.line(c, limbs, Art.ink, 66, cap: .round)
            Art.fill(c, circle(headCenter, 63), Art.ink)
            Art.line(c, limbs, brown, 54, cap: .round)
            Art.fill(c, body, brown)
            Art.line(c, icing, .white, 9, cap: .round)
            Art.fill(c, circle(headCenter, 63), Art.ink)    // again, so raised arms don't melt into the head
            Art.fill(c, circle(headCenter, 57), brown)
            Art.line(c, circle(headCenter, 47), SKColor(white: 1, alpha: 0.9), 5)
            for x in [CGFloat(-17), 17] { Art.fill(c, circle(CGPoint(x: x, y: headCenter.y + 9), 7), Art.ink) }
            let smile = CGMutablePath()
            smile.move(to: CGPoint(x: -20, y: headCenter.y - 13))
            smile.addQuadCurve(to: CGPoint(x: 20, y: headCenter.y - 13), control: CGPoint(x: 0, y: headCenter.y - 34))
            Art.line(c, smile, .white, 6, cap: .round)
            for (i, color) in [SKColor(red: 0.86, green: 0.1, blue: 0.13, alpha: 1), SKColor(red: 0.25, green: 0.7, blue: 0.35, alpha: 1),
                               SKColor(red: 0.86, green: 0.1, blue: 0.13, alpha: 1)].enumerated() {
                Art.fill(c, circle(CGPoint(x: 0, y: 140 - CGFloat(i) * 52), 13), color)
            }
        }
    }
}
