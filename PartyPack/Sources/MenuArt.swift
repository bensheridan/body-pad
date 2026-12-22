import SpriteKit
import BodyKit

/// The pictures on the menu cards, put together from the games' own characters and scenery so they always match.
/// Each is rendered once, the first time the menu appears.
@MainActor
enum MenuArt {
    private static let stage = CGSize(width: 1920, height: 1080)
    private static var cache: [Screen: UIImage] = [:]

    static func picture(for screen: Screen) -> UIImage {
        if let made = cache[screen] { return made }
        let root = SKNode()
        switch screen {
        case .presents: presentCatch(root)
        case .santa: santaMirror(root)
        case .shapes: shapes(root)
        case .dodge: snowballDodge(root)
        case .race: reindeerRace(root)
        case .pong: pong(root)
        case .home, .players: break
        }
        let image = render(root, size: CGSize(width: 1040, height: 585))
        cache[screen] = image
        return image
    }

    /// Night sky with pines along the bottom, behind the whole menu.
    static let background: UIImage = {
        let root = SKNode()
        root.addChild(sky(top: SKColor(red: 0.04, green: 0.05, blue: 0.16, alpha: 1), bottom: SKColor(red: 0.2, green: 0.2, blue: 0.45, alpha: 1)))
        snowyGround(root, height: 90)
        for (i, x) in stride(from: CGFloat(-10), through: 1930, by: 97).enumerated() {
            sprite(Art.pine, root, x: x, y: 60 + CGFloat(i % 3) * 14, height: 230 + CGFloat((i * 53) % 130), z: -5)
        }
        return render(root, size: stage)
    }()

    // MARK: Cards

    private static func presentCatch(_ root: SKNode) {
        root.addChild(sky(top: SKColor(red: 0.05, green: 0.08, blue: 0.24, alpha: 1), bottom: SKColor(red: 0.2, green: 0.34, blue: 0.62, alpha: 1)))
        snowyGround(root, height: 150)
        for (x, h) in [(CGFloat(150), CGFloat(620)), (430, 430), (1500, 460), (1790, 660)] { sprite(Art.pine, root, x: x, y: 110, height: h, z: -5) }
        elf(root, color: .orange, hip: CGPoint(x: 960, y: 430), torso: 270, leftArm: (150, 115), rightArm: (35, 70), leftLeg: (-105, -95), rightLeg: (-70, -100))
        for (x, y, angle, slot) in [(CGFloat(500), CGFloat(800), CGFloat(0.3), 0), (1330, 850, -0.25, 1), (1560, 560, 0.2, 0), (330, 480, -0.3, 1)] {
            sprite(Art.present(rim: slot == 0 ? .orange : .cyan), root, x: x, y: y, height: 300, z: 5, centred: true).zRotation = angle
        }
    }

    private static func santaMirror(_ root: SKNode) {
        root.addChild(sky(top: SKColor(red: 0.12, green: 0.2, blue: 0.4, alpha: 1), bottom: SKColor(red: 0.4, green: 0.55, blue: 0.78, alpha: 1), stars: false))
        elf(root, color: .cyan, hip: CGPoint(x: 960, y: -130), torso: 540, leftArm: (-150, 100), rightArm: (20, 85), leftLeg: (-90, -90), rightLeg: (-90, -90))
        // Wallpaper with a round hole in it, and a gold frame round the hole.
        let wall = Art.texture(stage, scale: 1) { c in
            let hole = CGRect(x: 960 - 470, y: 540 - 470, width: 940, height: 940)
            c.saveGState()
            c.addRect(CGRect(origin: .zero, size: stage))
            c.addEllipse(in: hole)
            c.clip(using: .evenOdd)
            for i in 0..<16 {
                c.setFillColor((i % 2 == 0 ? SKColor(red: 0.6, green: 0.09, blue: 0.14, alpha: 1) : SKColor(red: 0.68, green: 0.13, blue: 0.18, alpha: 1)).cgColor)
                c.fill(CGRect(x: CGFloat(i) * 120, y: 0, width: 120, height: 1080))
            }
            c.restoreGState()
            let ring = CGPath(ellipseIn: hole, transform: nil)
            Art.line(c, ring, Art.ink, 74)
            Art.line(c, ring, SKColor(red: 0.85, green: 0.6, blue: 0.16, alpha: 1), 60)
            Art.line(c, ring, SKColor(red: 1, green: 0.85, blue: 0.42, alpha: 1), 22)
        }
        let front = SKSpriteNode(texture: wall, size: stage)
        front.anchorPoint = .zero
        front.zPosition = 10
        root.addChild(front)
    }

    private static func shapes(_ root: SKNode) {
        root.addChild(sky(top: SKColor(red: 0.03, green: 0.2, blue: 0.16, alpha: 1), bottom: SKColor(red: 0.1, green: 0.42, blue: 0.3, alpha: 1)))
        let star = CGMutablePath()
        for i in 0..<10 {
            let angle = CGFloat(i) * .pi / 5 + .pi / 2, r: CGFloat = i % 2 == 0 ? 640 : 330
            let p = CGPoint(x: 960 + cos(angle) * r, y: 500 + sin(angle) * r)
            if i == 0 { star.move(to: p) } else { star.addLine(to: p) }
        }
        star.closeSubpath()
        let node = SKShapeNode(path: star)
        node.fillColor = SKColor(red: 1, green: 0.8, blue: 0.25, alpha: 1)
        node.strokeColor = SKColor(red: 1, green: 0.93, blue: 0.65, alpha: 1)
        node.lineWidth = 26
        node.lineJoin = .round
        node.zPosition = -5
        root.addChild(node)
        elf(root, color: .orange, hip: CGPoint(x: 960, y: 420), torso: 250, leftArm: (150, 150), rightArm: (30, 30), leftLeg: (-118, -118), rightLeg: (-62, -62))
    }

    private static func snowballDodge(_ root: SKNode) {
        let perspective = LanePerspective(vanishingPoint: CGPoint(x: 960, y: 648))
        root.addChild(SnowyLane(size: stage, perspective: perspective))
        elf(root, color: .cyan, hip: CGPoint(x: 1180, y: 420), torso: 260, lean: 16, leftArm: (165, 130), rightArm: (-10, 40), leftLeg: (-105, -90), rightLeg: (-65, -100))
        sprite(Art.snowball(rim: .cyan), root, x: 640, y: 720, height: 400, z: 5, centred: true)
        sprite(Art.snowball(rim: .orange), root, x: 260, y: 380, height: 200, z: 5, centred: true)
        sprite(Art.iceBlock(rim: .orange), root, x: 1650, y: 850, height: 230, z: 5, centred: true)
    }

    private static func reindeerRace(_ root: SKNode) {
        // The lane is shorter than the card, so show it larger.
        let lane = RooftopLane(width: stage.width, color: .orange, chimneys: [10, 24], raceLength: 120)
        lane.setScale(stage.height / RooftopLane.height)
        lane.position.x = -430
        lane.show(distance: 9.9, speed: 8, jump: 0.2, stumbling: false, time: 0, active: true, name: "", info: "")
        lane.deer.isRudolph = true
        root.addChild(lane)
    }

    private static func pong(_ root: SKNode) {
        root.addChild(IcyCourt(size: stage))
        elf(root, color: .orange, hip: CGPoint(x: 620, y: 420), torso: 250, leftArm: (160, 120), rightArm: (20, 60), leftLeg: (-105, -95), rightLeg: (-75, -85))
        let size = CGSize(width: 34, height: 240)
        for (x, y, color) in [(CGFloat(200), CGFloat(700), SKColor.orange), (1740, 480, .cyan)] {
            let stick = SKSpriteNode(texture: Art.candyStick(color, size: size), size: CGSize(width: size.width * 2.2, height: size.height * 2.2))
            stick.position = CGPoint(x: x, y: y)
            stick.zPosition = 5
            root.addChild(stick)
        }
        for i in 1..<9 {
            let puff = sprite(Art.flake, root, x: 1400 - CGFloat(i) * 52, y: 600 + CGFloat(i) * 26, height: 92 - CGFloat(i) * 9, z: 4, centred: true)
            puff.alpha = 0.75 - CGFloat(i) * 0.08
        }
        sprite(Art.snowball(rim: .white), root, x: 1400, y: 600, height: 170, z: 5, centred: true)
    }

    // MARK: Building blocks

    /// An elf in a chosen pose. Arm and leg angles are (upper, lower) in degrees on screen: 0 right, 90 up, -90 down.
    static func elf(_ root: SKNode, color: SKColor, hip: CGPoint, torso u: CGFloat, lean: CGFloat = 0,
                    leftArm: (CGFloat, CGFloat), rightArm: (CGFloat, CGFloat), leftLeg: (CGFloat, CGFloat), rightLeg: (CGFloat, CGFloat)) {
        func step(_ from: CGPoint, _ degrees: CGFloat, _ length: CGFloat) -> CGPoint {
            CGPoint(x: from.x + cos(degrees * .pi / 180) * length * u, y: from.y + sin(degrees * .pi / 180) * length * u)
        }
        let up = 90 - lean
        let chest = step(hip, up, 1), nose = step(chest, up, 0.46)
        var points: [Joint: CGPoint] = [.nose: nose, .root: hip]
        for (side, arm, leg, joints) in [
            (CGFloat(180), leftArm, leftLeg, [Joint.leftEar, .leftEye, .leftShoulder, .leftElbow, .leftWrist, .leftHip, .leftKnee, .leftAnkle]),
            (0, rightArm, rightLeg, [Joint.rightEar, .rightEye, .rightShoulder, .rightElbow, .rightWrist, .rightHip, .rightKnee, .rightAnkle]),
        ] {
            let out = side - lean
            let shoulder = step(chest, out, 0.4), elbow = step(shoulder, arm.0, 0.55)
            let hipJoint = step(hip, side, 0.24), knee = step(hipJoint, leg.0, 0.7)
            let all = [step(nose, out, 0.2), step(nose, out, 0.09), shoulder, elbow, step(elbow, arm.1, 0.5), hipJoint, knee, step(knee, leg.1, 0.7)]
            for (joint, point) in zip(joints, all) { points[joint] = point }
        }
        let pose = Pose(joints: points.mapValues {
            Pose.Point(x: 1 - Double($0.x / stage.width), y: 1 - Double($0.y / stage.height), confidence: 1)
        })
        let elf = ElfNode(color: color)
        elf.update(pose: pose, in: stage, time: 0)
        root.addChild(elf)
    }

    @discardableResult
    static func sprite(_ texture: SKTexture, _ root: SKNode, x: CGFloat, y: CGFloat, height: CGFloat, z: CGFloat, centred: Bool = false) -> SKSpriteNode {
        let ratio = texture.size().width / texture.size().height
        let node = SKSpriteNode(texture: texture, size: CGSize(width: height * ratio, height: height))
        node.anchorPoint = CGPoint(x: 0.5, y: centred ? 0.5 : 0)
        node.position = CGPoint(x: x, y: y)
        node.zPosition = z
        root.addChild(node)
        return node
    }

    static func sky(top: SKColor, bottom: SKColor, stars: Bool = true) -> SKNode {
        let texture = Art.texture(stage, scale: 1) { c in
            Art.gradient(c, CGRect(origin: .zero, size: stage), [top, bottom])
            for _ in 0..<(stars ? 110 : 0) {
                let r = CGFloat.random(in: 1.5...4)
                c.setFillColor(SKColor(white: 1, alpha: .random(in: 0.3...0.9)).cgColor)
                c.fillEllipse(in: CGRect(x: .random(in: 0...stage.width), y: .random(in: 0...stage.height * 0.85), width: r * 2, height: r * 2))
            }
        }
        let node = SKSpriteNode(texture: texture, size: stage)
        node.anchorPoint = .zero
        node.zPosition = -20
        return node
    }

    static func snowyGround(_ root: SKNode, height: CGFloat) {
        let path = CGMutablePath()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: 0, y: height * 0.8))
        path.addCurve(to: CGPoint(x: stage.width, y: height * 0.9), control1: CGPoint(x: 600, y: height * 1.4), control2: CGPoint(x: 1300, y: height * 0.6))
        path.addLine(to: CGPoint(x: stage.width, y: 0))
        path.closeSubpath()
        let ground = SKShapeNode(path: path)
        ground.fillColor = SKColor(red: 0.85, green: 0.91, blue: 1, alpha: 1)
        ground.strokeColor = .clear
        ground.zPosition = -4
        root.addChild(ground)
    }

    /// Draws a node built for the 1920 × 1080 stage into a picture of the given size.
    static func render(_ root: SKNode, size: CGSize) -> UIImage {
        let view = SKView(frame: CGRect(origin: .zero, size: size))
        let holder = SKNode()
        root.setScale(size.width / stage.width)
        holder.addChild(root)
        guard let texture = view.texture(from: holder, crop: CGRect(origin: .zero, size: size)) else { return UIImage() }
        let full = UIImage(cgImage: texture.cgImage())
        // One pixel per point is plenty for a card, and saves memory on a 4K screen.
        return Art.image(size, scale: 1) { _ in full.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
