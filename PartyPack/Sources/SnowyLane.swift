import SpriteKit

/// The depth used by Snowball Dodge: z = 1 is where things appear, z = 0 is where the players stand.
struct LanePerspective {
    let vanishingPoint: CGPoint

    func scale(at z: CGFloat) -> CGFloat {
        1 / (1 + max(z, -0.1) * 4)    // clamped so nothing flips past the camera
    }

    /// Where a point on the players' plane appears when it's pushed back to depth z.
    func project(_ point: CGPoint, z: CGFloat) -> CGPoint {
        let s = scale(at: z)
        return CGPoint(x: vanishingPoint.x + (point.x - vanishingPoint.x) * s,
                       y: vanishingPoint.y + (point.y - vanishingPoint.y) * s)
    }
}

/// Night-time snowy lane running into the distance, lined with candy canes and pines that rush past.
/// Purely scenery. Everything sits between z positions -40 and -21, behind the players.
final class SnowyLane: SKNode {
    private struct Prop {
        let node: SKSpriteNode
        let x: CGFloat        // on the players' plane
        var z: CGFloat
    }

    private let perspective: LanePerspective
    private let groundY: CGFloat = 60      // on the players' plane
    private let farZ: CGFloat = 2.4
    private let nearZ: CGFloat = -0.1
    private var props: [Prop] = []

    init(size: CGSize, perspective: LanePerspective) {
        self.perspective = perspective
        super.init()
        buildBackdrop(size)
        buildProps(size)
        buildSnowfall(size)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Moves the scenery towards the players. `speed` is in depth units per second, the same as the obstacles.
    func advance(by dt: CGFloat, speed: CGFloat) {
        for index in props.indices {
            props[index].z -= speed * dt
            if props[index].z < nearZ { props[index].z += farZ - nearZ }
            place(props[index])
        }
    }

    private func place(_ prop: Prop) {
        prop.node.position = perspective.project(CGPoint(x: prop.x, y: groundY), z: prop.z)
        prop.node.setScale(perspective.scale(at: prop.z))
        prop.node.zPosition = -22 - prop.z * 3
        prop.node.alpha = min(1, (farZ - prop.z) * 2)    // fade in from the distance
    }

    private func buildBackdrop(_ size: CGSize) {
        let horizon = perspective.vanishingPoint.y
        let image = Art.image(size, scale: 1) { c in
            // Drawn with y downward.
            let h = size.height - horizon
            Art.gradient(c, CGRect(x: 0, y: 0, width: size.width, height: h + 2),
                         [SKColor(red: 0.03, green: 0.05, blue: 0.16, alpha: 1), SKColor(red: 0.17, green: 0.24, blue: 0.47, alpha: 1)])
            for _ in 0..<90 {
                let r = CGFloat.random(in: 1...2.6)
                c.setFillColor(SKColor(white: 1, alpha: .random(in: 0.3...0.9)).cgColor)
                c.fillEllipse(in: CGRect(x: .random(in: 0...size.width), y: .random(in: 0...(h * 0.8)), width: r * 2, height: r * 2))
            }
            // Moon with a soft glow.
            let moon = CGPoint(x: size.width * 0.62, y: 150)
            for (radius, alpha) in [(CGFloat(110), CGFloat(0.06)), (85, 0.1), (58, 1)] {
                c.setFillColor(SKColor(red: 1, green: 0.97, blue: 0.86, alpha: alpha).cgColor)
                c.fillEllipse(in: CGRect(x: moon.x - radius, y: moon.y - radius, width: radius * 2, height: radius * 2))
            }
            // Rolling hills on the horizon.
            for (height, shift, color) in [
                (CGFloat(95), CGFloat(0), SKColor(red: 0.2, green: 0.28, blue: 0.5, alpha: 1)),
                (55, 170, SKColor(red: 0.27, green: 0.36, blue: 0.6, alpha: 1)),
            ] {
                c.move(to: CGPoint(x: 0, y: h + 4))
                for x in stride(from: CGFloat(0), through: size.width, by: 12) {
                    let wave = 0.55 + 0.3 * sin((x + shift) / 210) + 0.15 * sin((x + shift) / 83)
                    c.addLine(to: CGPoint(x: x, y: h - height * wave))
                }
                c.addLine(to: CGPoint(x: size.width, y: h + 4))
                c.closePath()
                c.setFillColor(color.cgColor)
                c.fillPath()
            }
            // Snowy ground.
            Art.gradient(c, CGRect(x: 0, y: h, width: size.width, height: size.height - h),
                         [SKColor(red: 0.29, green: 0.38, blue: 0.62, alpha: 1), SKColor(red: 0.5, green: 0.61, blue: 0.82, alpha: 1)])
            // The lane, narrowing to the vanishing point, with two sled tracks.
            func strip(_ from: CGFloat, _ to: CGFloat, _ color: SKColor) {
                let vp = CGPoint(x: self.perspective.vanishingPoint.x, y: h)
                let reach: CGFloat = 1.3    // carry on past the bottom of the screen
                let bottom = h + (horizon - self.groundY) * reach
                c.move(to: vp)
                c.addLine(to: CGPoint(x: vp.x + from * reach, y: bottom))
                c.addLine(to: CGPoint(x: vp.x + to * reach, y: bottom))
                c.closePath()
                c.setFillColor(color.cgColor)
                c.fillPath()
            }
            strip(-860, 860, SKColor(red: 0.72, green: 0.81, blue: 0.96, alpha: 0.35))
            strip(-130, -100, SKColor(red: 0.2, green: 0.28, blue: 0.52, alpha: 0.35))
            strip(100, 130, SKColor(red: 0.2, green: 0.28, blue: 0.52, alpha: 0.35))
        }
        let backdrop = SKSpriteNode(texture: SKTexture(image: image), size: size)
        backdrop.anchorPoint = .zero
        backdrop.zPosition = -40
        addChild(backdrop)
    }

    private func buildProps(_ size: CGSize) {
        let center = perspective.vanishingPoint.x
        let span = farZ - nearZ
        let canes = 7, pines = 9
        for side in [CGFloat(-1), 1] {
            for i in 0..<canes {
                add(Art.candyCane, height: 330, x: center + side * 900, z: nearZ + span * CGFloat(i) / CGFloat(canes), flip: side < 0)
            }
            for i in 0..<pines {
                add(Art.pine, height: .random(in: 620...860), x: center + side * .random(in: 1180...1750),
                    z: nearZ + span * (CGFloat(i) + 0.5) / CGFloat(pines), flip: Bool.random())
            }
        }
    }

    private func add(_ texture: SKTexture, height: CGFloat, x: CGFloat, z: CGFloat, flip: Bool) {
        let ratio = texture.size().width / texture.size().height
        let sprite = SKSpriteNode(texture: texture, size: CGSize(width: height * ratio, height: height))
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.03)
        let holder = Prop(node: sprite, x: x, z: z)
        if flip { sprite.texture = texture === Art.candyCane ? Art.candyCaneFlipped : texture }
        addChild(sprite)
        place(holder)
        props.append(holder)
    }

    private func buildSnowfall(_ size: CGSize) {
        let snow = SKEmitterNode()
        snow.particleTexture = Art.flake
        snow.particleBirthRate = 14
        snow.particleLifetime = 11
        snow.particlePositionRange = CGVector(dx: size.width * 1.1, dy: 0)
        snow.emissionAngle = -.pi / 2
        snow.particleSpeed = 120
        snow.particleSpeedRange = 60
        snow.xAcceleration = 3
        snow.particleScale = 0.35
        snow.particleScaleRange = 0.25
        snow.particleAlpha = 0.7
        snow.particleAlphaRange = 0.3
        snow.position = CGPoint(x: size.width / 2, y: size.height + 20)
        snow.zPosition = -21
        snow.advanceSimulationTime(11)
        addChild(snow)
    }
}
