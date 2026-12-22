import SpriteKit
import BodyKit

/// A cartoon elf that copies a player: every limb follows the tracked joints, dressed in the player's colour.
/// Add one per player to a scene and call `update` every frame.
final class ElfNode: SKNode {
    /// The fixed parts (head, boots, mittens…) are drawn at this torso length, then scaled to fit the player.
    private static let unit: CGFloat = 100
    /// Hold a joint this long when the camera briefly loses it, so limbs don't flicker.
    private static let holdJoints: TimeInterval = 0.35

    private struct Limb {
        let outline = SKShapeNode()
        let fill = SKShapeNode()
        let stripes: SKShapeNode?
    }

    private let color: SKColor
    private let ink: SKColor
    private let red = SKColor(red: 0.86, green: 0.1, blue: 0.13, alpha: 1)
    private let gold = SKColor(red: 1, green: 0.8, blue: 0.25, alpha: 1)
    private let skin = SKColor(red: 0.93, green: 0.71, blue: 0.55, alpha: 1)

    private var legs: [Limb] = []
    private var arms: [Limb] = []
    private var boots: [SKNode] = []
    private var mittens: [SKNode] = []
    private let tunic = SKShapeNode()
    private let belt = SKShapeNode()
    private let buckle = SKShapeNode()
    private let collar = SKShapeNode()
    private let head = SKNode()
    /// Shadow on the ground, for scenes that have one.
    private let shadow = SKSpriteNode(texture: Art.shadow)
    private let face = SKNode()

    private var held: [Joint: (point: CGPoint, time: TimeInterval)] = [:]
    /// Torso length on screen, smoothed so the elf doesn't pulse.
    private var torso: CGFloat?
    private var headAngle: CGFloat = 0

    init(color: SKColor, castsShadow: Bool = false) {
        self.color = color
        ink = color.darkened(0.7)
        super.init()
        isHidden = true
        shadow.zPosition = -0.5
        if castsShadow { addChild(shadow) }
        buildLimbs()
        buildTunic()
        buildHead()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Following the player

    /// `pose` is nil when the player is out of view. `size` is the scene's size.
    func update(pose: Pose?, in size: CGSize, time: TimeInterval) {
        guard let pose else {
            isHidden = true
            held.removeAll()
            torso = nil
            return
        }
        for (joint, p) in pose.joints {
            held[joint] = (CGPoint(x: (1 - p.x) * size.width, y: (1 - p.y) * size.height), time)
        }
        held = held.filter { time - $0.value.time <= Self.holdJoints }
        func at(_ joint: Joint) -> CGPoint? { held[joint]?.point }

        // The player's own left is on the left of the screen, like a mirror.
        guard let leftShoulder = at(.leftShoulder), let rightShoulder = at(.rightShoulder) else {
            isHidden = true
            return
        }
        isHidden = false
        let shoulders = leftShoulder.mid(rightShoulder)
        let hipJoints = at(.leftHip).flatMap { l in at(.rightHip).map { (l, $0) } }
        if let hipJoints {
            let length = max(shoulders.distance(to: hipJoints.0.mid(hipJoints.1)), 20)
            torso = torso.map { $0 + (length - $0) * 0.15 } ?? length
        }
        let u = torso ?? max(leftShoulder.distance(to: rightShoulder) * 1.2, 20)
        torso = u
        let leftHip = hipJoints?.0 ?? CGPoint(x: shoulders.x - u * 0.25, y: shoulders.y - u)
        let rightHip = hipJoints?.1 ?? CGPoint(x: shoulders.x + u * 0.25, y: shoulders.y - u)
        let hips = leftHip.mid(rightHip)

        drawTunic(shoulders: (leftShoulder, rightShoulder), hips: hips, u: u)
        drawLeg(0, hip: leftHip, knee: at(.leftKnee), ankle: at(.leftAnkle), u: u)
        drawLeg(1, hip: rightHip, knee: at(.rightKnee), ankle: at(.rightAnkle), u: u)
        drawArm(0, shoulder: leftShoulder, elbow: at(.leftElbow), wrist: at(.leftWrist), u: u)
        drawArm(1, shoulder: rightShoulder, elbow: at(.rightElbow), wrist: at(.rightWrist), u: u)
        placeHead(shoulders: shoulders, hips: hips, u: u, at: at)

        let foot = [at(.leftAnkle), at(.rightAnkle)].compactMap { $0?.y }.min()
        shadow.isHidden = foot == nil
        if let foot {
            shadow.position = CGPoint(x: hips.x, y: foot - u * 0.2)
            shadow.size = CGSize(width: u * 1.7, height: u * 0.32)
        }
    }

    private func drawLeg(_ side: Int, hip: CGPoint, knee: CGPoint?, ankle: CGPoint?, u: CGFloat) {
        draw(legs[side], through: [hip, knee, ankle], width: u * 0.2, u: u)
        let boot = boots[side]
        guard let ankle else {
            boot.isHidden = true
            return
        }
        boot.isHidden = false
        boot.position = ankle
        boot.zRotation = max(-0.7, min(0.7, (ankle - (knee ?? hip)).angle + .pi / 2))
        boot.xScale = (side == 0 ? -1 : 1) * u / Self.unit
        boot.yScale = u / Self.unit
    }

    private func drawArm(_ side: Int, shoulder: CGPoint, elbow: CGPoint?, wrist: CGPoint?, u: CGFloat) {
        draw(arms[side], through: [shoulder, elbow, wrist], width: u * 0.21, u: u)
        let mitten = mittens[side]
        guard let wrist else {
            mitten.isHidden = true
            return
        }
        mitten.isHidden = false
        mitten.position = wrist
        mitten.zRotation = (wrist - (elbow ?? shoulder)).angle - .pi / 2
        mitten.xScale = (side == 0 ? 1 : -1) * u / Self.unit     // thumbs point inwards
        mitten.yScale = u / Self.unit
    }

    private func draw(_ limb: Limb, through points: [CGPoint?], width: CGFloat, u: CGFloat) {
        let points = points.compactMap { $0 }
        guard points.count > 1 else {
            for node in [limb.outline, limb.fill, limb.stripes] { node?.path = nil }
            return
        }
        let path = CGMutablePath()
        path.addLines(between: points)
        limb.outline.path = path
        limb.outline.lineWidth = width + u * 0.06
        limb.fill.path = path
        limb.fill.lineWidth = width
        if let stripes = limb.stripes {
            stripes.path = path.copy(dashingWithPhase: 0, lengths: [u * 0.1, u * 0.1])
            stripes.lineWidth = width
        }
    }

    /// Shoulders to hips, flaring into a zigzag skirt.
    private func drawTunic(shoulders: (CGPoint, CGPoint), hips: CGPoint, u: CGFloat) {
        let top = shoulders.0.mid(shoulders.1)
        let down = (hips - top).normalized(or: CGPoint(x: 0, y: -1))
        let right = CGPoint(x: -down.y, y: down.x)
        // Never thinner than a cartoon body should be, even when the player turns sideways.
        let half = max(shoulders.0.distance(to: shoulders.1) / 2, u * 0.3)
        let length = max(top.distance(to: hips), u * 0.5)
        func p(_ across: CGFloat, _ along: CGFloat) -> CGPoint {
            CGPoint(x: top.x + right.x * across + down.x * along, y: top.y + right.y * across + down.y * along)
        }

        let body = CGMutablePath()
        let waist = half * 0.82, hem = half * 1.12
        let waistAt = length * 0.78, hemAt = length + u * 0.2
        body.move(to: p(-half * 0.55, -u * 0.08))
        body.addLine(to: p(half * 0.55, -u * 0.08))
        body.addQuadCurve(to: p(half * 1.02, u * 0.12), control: p(half * 1.05, -u * 0.06))
        body.addLine(to: p(waist, waistAt))
        body.addLine(to: p(hem, hemAt))
        let points = 5
        for i in 0..<points {
            let x0 = hem - 2 * hem * CGFloat(i) / CGFloat(points)
            let step = 2 * hem / CGFloat(points)
            body.addLine(to: p(x0 - step / 2, hemAt + u * 0.12))
            body.addLine(to: p(x0 - step, hemAt))
        }
        body.addLine(to: p(-waist, waistAt))
        body.addLine(to: p(-half * 1.02, u * 0.12))
        body.addQuadCurve(to: p(-half * 0.55, -u * 0.08), control: p(-half * 1.05, -u * 0.06))
        body.closeSubpath()
        tunic.path = body
        tunic.lineWidth = u * 0.03

        let beltPath = CGMutablePath()
        beltPath.move(to: p(-waist * 1.02, waistAt))
        beltPath.addLine(to: p(waist * 1.02, waistAt))
        belt.path = beltPath
        belt.lineWidth = u * 0.11
        buckle.position = p(0, waistAt)
        buckle.zRotation = right.angle
        buckle.setScale(u / Self.unit)
        collar.position = p(0, -u * 0.02)
        collar.zRotation = right.angle
        collar.setScale(u / Self.unit)
    }

    private func placeHead(shoulders: CGPoint, hips: CGPoint, u: CGFloat, at: (Joint) -> CGPoint?) {
        let up = (shoulders - hips).normalized(or: CGPoint(x: 0, y: 1))
        let ears = at(.leftEar).flatMap { l in at(.rightEar).map { (l, $0) } }
        let eyes = at(.leftEye).flatMap { l in at(.rightEye).map { (l, $0) } }

        // Between the ears if we can see them, else just behind the nose, else above the shoulders.
        let center: CGPoint
        if let ears { center = ears.0.mid(ears.1) }
        else if let nose = at(.nose) { center = CGPoint(x: nose.x, y: nose.y + u * 0.05) }
        else { center = CGPoint(x: shoulders.x + up.x * u * 0.5, y: shoulders.y + up.y * u * 0.5) }
        head.position = center
        head.setScale(u / Self.unit)

        // Tilt with the line across the face; ignore it when the head is turned and the line is too short.
        var target = up.angle - .pi / 2
        if let line = ears ?? eyes, line.1.x - line.0.x > u * 0.1 {
            target = (line.1 - line.0).angle
        }
        headAngle += (max(-0.7, min(0.7, target)) - headAngle) * 0.3
        head.zRotation = headAngle

        // Slide the face round as the player looks left or right; hide it when their back is turned.
        face.isHidden = at(.nose) == nil && eyes == nil
        let turn = ears != nil ? at(.nose).map { ($0.x - center.x) / u * Self.unit } ?? 0 : 0
        face.position.x += (max(-12, min(12, turn)) - face.position.x) * 0.3
    }

    // MARK: Building the parts

    private func buildLimbs() {
        for _ in 0..<2 {
            let leg = Limb(stripes: SKShapeNode())
            leg.outline.strokeColor = ink
            leg.fill.strokeColor = .white
            leg.stripes?.strokeColor = color.darkened(0.15)
            leg.outline.zPosition = 0
            leg.fill.zPosition = 0.05
            leg.stripes?.zPosition = 0.1
            leg.stripes?.lineCap = .butt
            legs.append(leg)

            let arm = Limb(stripes: nil)
            arm.outline.strokeColor = ink
            arm.fill.strokeColor = color.lightened(0.12)
            arm.outline.zPosition = 0.5
            arm.fill.zPosition = 0.55
            arms.append(arm)

            for node in [leg.outline, leg.fill, arm.outline, arm.fill] {
                node.lineCap = .round
                node.lineJoin = .round
            }
            for node in [leg.outline, leg.fill, leg.stripes, arm.outline, arm.fill] {
                if let node { addChild(node) }
            }
            let boot = makeBoot()
            boot.zPosition = 0.15
            addChild(boot)
            boots.append(boot)
            let mitten = makeMitten()
            mitten.zPosition = 0.6
            addChild(mitten)
            mittens.append(mitten)
        }
    }

    /// Pointy boot with a curled toe and a bell, toe to the right, ankle at the origin.
    private func makeBoot() -> SKNode {
        let boot = SKNode()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -14, y: 12))
        path.addLine(to: CGPoint(x: 14, y: 12))
        path.addQuadCurve(to: CGPoint(x: 46, y: -8), control: CGPoint(x: 16, y: -8))
        path.addQuadCurve(to: CGPoint(x: 50, y: 8), control: CGPoint(x: 58, y: -2))
        path.addQuadCurve(to: CGPoint(x: 34, y: -24), control: CGPoint(x: 68, y: -22))
        path.addLine(to: CGPoint(x: -12, y: -24))
        path.addQuadCurve(to: CGPoint(x: -14, y: 12), control: CGPoint(x: -22, y: -12))
        path.closeSubpath()
        boot.addChild(shape(path, fill: red, line: 3))
        boot.addChild(shape(CGPath(roundedRect: CGRect(x: -18, y: 8, width: 36, height: 12), cornerWidth: 6, cornerHeight: 6, transform: nil),
                            fill: .white, line: 2, z: 0.01))
        boot.addChild(shape(circle(50, 11, 6), fill: gold, line: 2, z: 0.02))
        return boot
    }

    /// Mitten with a fur cuff, fingers pointing up, wrist at the origin.
    private func makeMitten() -> SKNode {
        let mitten = SKNode()
        mitten.addChild(shape(CGPath(ellipseIn: CGRect(x: 6, y: 6, width: 19, height: 27), transform: nil), fill: red, line: 3))
        mitten.addChild(shape(CGPath(roundedRect: CGRect(x: -16, y: 0, width: 32, height: 42), cornerWidth: 16, cornerHeight: 16, transform: nil),
                              fill: red, line: 3, z: 0.01))
        mitten.addChild(shape(CGPath(roundedRect: CGRect(x: -18, y: -7, width: 36, height: 14), cornerWidth: 7, cornerHeight: 7, transform: nil),
                              fill: .white, line: 2, z: 0.02))
        return mitten
    }

    private func buildTunic() {
        tunic.fillColor = color
        tunic.strokeColor = ink
        tunic.lineJoin = .round
        tunic.zPosition = 0.3
        addChild(tunic)

        belt.strokeColor = SKColor(white: 0.12, alpha: 1)
        belt.zPosition = 0.35
        addChild(belt)

        buckle.path = CGPath(roundedRect: CGRect(x: -10, y: -9, width: 20, height: 18), cornerWidth: 3, cornerHeight: 3, transform: nil)
        buckle.fillColor = .clear
        buckle.strokeColor = gold
        buckle.lineWidth = 5
        buckle.zPosition = 0.4
        addChild(buckle)

        // Zigzag collar.
        let zigzag = CGMutablePath()
        zigzag.move(to: CGPoint(x: -26, y: 6))
        zigzag.addLines(between: [CGPoint(x: -26, y: 6), CGPoint(x: -20, y: -14), CGPoint(x: -10, y: -4), CGPoint(x: 0, y: -20),
                                  CGPoint(x: 10, y: -4), CGPoint(x: 20, y: -14), CGPoint(x: 26, y: 6)])
        zigzag.closeSubpath()
        collar.path = zigzag
        collar.fillColor = .white
        collar.strokeColor = ink
        collar.lineWidth = 2
        collar.lineJoin = .round
        collar.zPosition = 0.45
        addChild(collar)
    }

    private func buildHead() {
        head.zPosition = 0.7
        addChild(head)

        // Pointed ears.
        for side in [CGFloat(-1), 1] {
            let ear = CGMutablePath()
            ear.move(to: CGPoint(x: side * 28, y: 10))
            ear.addQuadCurve(to: CGPoint(x: side * 58, y: 16), control: CGPoint(x: side * 44, y: 16))
            ear.addQuadCurve(to: CGPoint(x: side * 28, y: -12), control: CGPoint(x: side * 46, y: -10))
            ear.closeSubpath()
            head.addChild(shape(ear, fill: skin, line: 3))
        }
        head.addChild(shape(circle(0, 0, 36), fill: skin, line: 3, z: 0.01))

        // Face.
        face.zPosition = 0.02
        head.addChild(face)
        for side in [CGFloat(-1), 1] {
            let cheek = shape(circle(side * 20, -9, 6), fill: SKColor(red: 0.95, green: 0.4, blue: 0.4, alpha: 0.55), line: 0)
            face.addChild(cheek)
            let eye = SKNode()
            eye.position = CGPoint(x: side * 12, y: 3)
            eye.addChild(shape(CGPath(ellipseIn: CGRect(x: -4.5, y: -6.5, width: 9, height: 13), transform: nil),
                               fill: SKColor(white: 0.1, alpha: 1), line: 0))
            eye.addChild(shape(circle(1.5, 2.5, 1.8), fill: .white, line: 0, z: 0.005))
            eye.run(.repeatForever(.sequence([
                .wait(forDuration: 3.5),
                .scaleY(to: 0.1, duration: 0.06),
                .scaleY(to: 1, duration: 0.08),
            ])))
            face.addChild(eye)
        }
        face.addChild(shape(circle(0, -5, 4.5), fill: SKColor(red: 0.88, green: 0.5, blue: 0.4, alpha: 1), line: 0, z: 0.005))
        let smile = CGMutablePath()
        smile.move(to: CGPoint(x: -12, y: -14))
        smile.addQuadCurve(to: CGPoint(x: 12, y: -14), control: CGPoint(x: 0, y: -28))
        smile.closeSubpath()
        let mouth = shape(smile, fill: SKColor(red: 0.55, green: 0.1, blue: 0.12, alpha: 1), line: 0)
        face.addChild(mouth)

        // Santa hat, flopping to one side.
        let hat = CGMutablePath()
        hat.move(to: CGPoint(x: -34, y: 18))
        hat.addQuadCurve(to: CGPoint(x: 48, y: 52), control: CGPoint(x: -12, y: 98))
        hat.addQuadCurve(to: CGPoint(x: 34, y: 18), control: CGPoint(x: 30, y: 52))
        hat.closeSubpath()
        head.addChild(shape(hat, fill: red, line: 3, z: 0.03))
        head.addChild(shape(CGPath(roundedRect: CGRect(x: -41, y: 11, width: 82, height: 18), cornerWidth: 9, cornerHeight: 9, transform: nil),
                            fill: .white, line: 2, z: 0.04))
        head.addChild(shape(circle(50, 48, 10), fill: .white, line: 2, z: 0.05))
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2), transform: nil)
    }

    private func shape(_ path: CGPath, fill: SKColor, line: CGFloat, z: CGFloat = 0) -> SKShapeNode {
        let node = SKShapeNode(path: path)
        node.fillColor = fill
        node.strokeColor = line > 0 ? ink : .clear
        node.lineWidth = line
        node.lineJoin = .round
        node.zPosition = z
        return node
    }
}

private extension CGPoint {
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    var angle: CGFloat { atan2(y, x) }
    func mid(_ other: CGPoint) -> CGPoint { CGPoint(x: (x + other.x) / 2, y: (y + other.y) / 2) }
    func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }
    func normalized(or fallback: CGPoint) -> CGPoint {
        let length = hypot(x, y)
        return length > 1 ? CGPoint(x: x / length, y: y / length) : fallback
    }
}

private extension SKColor {
    func darkened(_ amount: CGFloat) -> SKColor { mixed(with: 0, amount) }
    func lightened(_ amount: CGFloat) -> SKColor { mixed(with: 1, amount) }

    private func mixed(with white: CGFloat, _ amount: CGFloat) -> SKColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        func mix(_ c: CGFloat) -> CGFloat { c + (white - c) * amount }
        return SKColor(red: mix(r), green: mix(g), blue: mix(b), alpha: a)
    }
}
