import SpriteKit
import BodyKit

/// A target pose made from limb directions, as seen on screen.
/// Angles are in degrees in screen space with y up: 0 = pointing right, 90 = up, -90 = down, 180 = left.
/// "Left" means the screen-left side of the figure, which (in the mirrored view) is the player's own left.
struct ShapePose {
    let name: String
    let emoji: String
    let leftUpperArm: Double, leftForearm: Double
    let rightUpperArm: Double, rightForearm: Double
    let leftThigh: Double, leftShin: Double
    let rightThigh: Double, rightShin: Double

    struct Segment {
        let from: Joint
        let to: Joint
        let angle: Double
        let weight: Double
        let isArm: Bool
    }

    var segments: [Segment] {
        [
            Segment(from: .leftShoulder, to: .leftElbow, angle: leftUpperArm, weight: 1, isArm: true),
            Segment(from: .leftElbow, to: .leftWrist, angle: leftForearm, weight: 1, isArm: true),
            Segment(from: .rightShoulder, to: .rightElbow, angle: rightUpperArm, weight: 1, isArm: true),
            Segment(from: .rightElbow, to: .rightWrist, angle: rightForearm, weight: 1, isArm: true),
            Segment(from: .leftHip, to: .leftKnee, angle: leftThigh, weight: 0.5, isArm: false),
            Segment(from: .leftKnee, to: .leftAnkle, angle: leftShin, weight: 0.4, isArm: false),
            Segment(from: .rightHip, to: .rightKnee, angle: rightThigh, weight: 0.5, isArm: false),
            Segment(from: .rightKnee, to: .rightAnkle, angle: rightShin, weight: 0.4, isArm: false),
        ]
    }

    static let all: [ShapePose] = [
        ShapePose(name: "Star", emoji: "⭐️",
                  leftUpperArm: 145, leftForearm: 145, rightUpperArm: 35, rightForearm: 35,
                  leftThigh: -115, leftShin: -115, rightThigh: -65, rightShin: -65),
        ShapePose(name: "Christmas Tree", emoji: "🎄",
                  leftUpperArm: -135, leftForearm: -135, rightUpperArm: -45, rightForearm: -45,
                  leftThigh: -90, leftShin: -90, rightThigh: -90, rightShin: -90),
        ShapePose(name: "Snowman", emoji: "⛄️",
                  leftUpperArm: -120, leftForearm: -50, rightUpperArm: -60, rightForearm: -130,
                  leftThigh: -95, leftShin: -90, rightThigh: -85, rightShin: -90),
        ShapePose(name: "Angel", emoji: "😇",
                  leftUpperArm: 180, leftForearm: 180, rightUpperArm: 0, rightForearm: 0,
                  leftThigh: -105, leftShin: -105, rightThigh: -75, rightShin: -75),
        ShapePose(name: "Candle", emoji: "🕯️",
                  leftUpperArm: 95, leftForearm: 85, rightUpperArm: 85, rightForearm: 95,
                  leftThigh: -90, leftShin: -90, rightThigh: -90, rightShin: -90),
        ShapePose(name: "Candy Cane", emoji: "🍬",
                  leftUpperArm: -95, leftForearm: -95, rightUpperArm: 80, rightForearm: 170,
                  leftThigh: -90, leftShin: -90, rightThigh: -90, rightShin: -90),
        ShapePose(name: "Reindeer Antlers", emoji: "🦌",
                  leftUpperArm: 160, leftForearm: 95, rightUpperArm: 20, rightForearm: 85,
                  leftThigh: -90, leftShin: -90, rightThigh: -90, rightShin: -90),
        ShapePose(name: "Snowflake", emoji: "❄️",
                  leftUpperArm: 135, leftForearm: 135, rightUpperArm: -45, rightForearm: -45,
                  leftThigh: -110, leftShin: -110, rightThigh: -70, rightShin: -70),
    ]

    /// 0…1 match between a player's pose and this shape, or nil if too little of the player is visible.
    /// `aspect` is the camera frame's width / height, so angles are measured in true proportions.
    func match(_ pose: Pose, aspect: Double) -> Double? {
        var total = 0.0, weights = 0.0, arms = 0
        for segment in segments {
            guard let a = pose[segment.from], let b = pose[segment.to] else { continue }
            // Mirrored screen space with y up: x' = 1 - x, y' = 1 - y.
            let dx = -(b.x - a.x) * aspect
            let dy = -(b.y - a.y)
            guard dx != 0 || dy != 0 else { continue }
            let angle = atan2(dy, dx) * 180 / .pi
            var diff = abs(angle - segment.angle).truncatingRemainder(dividingBy: 360)
            if diff > 180 { diff = 360 - diff }
            let score = max(0, 1 - diff / 55)
            total += score * segment.weight
            weights += segment.weight
            if segment.isArm { arms += 1 }
        }
        guard arms >= 3, weights > 0 else { return nil }
        return total / weights
    }
}

/// Christmas Shapes: copy the shape coming towards you before it arrives.
final class ChristmasShapesScene: SKScene {
    weak var model: GameModel?

    // MARK: Tuning

    private let shapesPerGame = 8
    private let firstShapeTime: TimeInterval = 5.0
    private let lastShapeTime: TimeInterval = 3.6
    private let holdWindow: TimeInterval = 1.3
    private let revealTime: TimeInterval = 1.6

    // MARK: State

    private enum State: Equatable {
        case waiting
        case countdown(endsAt: TimeInterval)
        case approaching(index: Int, startedAt: TimeInterval, duration: TimeInterval)
        case reveal(index: Int, endsAt: TimeInterval)
        case results(shownAt: TimeInterval)
    }

    private var state: State = .waiting
    private var order: [ShapePose] = []
    private var bestMatch: [Double] = [0, 0]
    private var totals = [0, 0]
    private var stars = [0, 0]
    private var lastUpdate: TimeInterval = 0
    private var lastBeep = 0
    private var isSetUp = false

    // MARK: Nodes

    private let figure = SKShapeNode()
    private let figureGlow = SKShapeNode()
    private let figureNode = SKNode()
    private let shapeLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let messageLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let subMessageLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let progressLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private var meterFills: [SKSpriteNode] = []
    private var meterLabels: [SKLabelNode] = []
    private var totalLabels: [SKLabelNode] = []
    private var bones: [[SKShapeNode]] = []

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .aspectFit
        backgroundColor = SKColor(red: 0.05, green: 0.12, blue: 0.08, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        buildScene()
    }

    // MARK: Setup

    private func buildScene() {
        for slot in 0..<GameModel.playerCount {
            var nodes: [SKShapeNode] = []
            for _ in Joint.bones {
                let node = SKShapeNode()
                node.strokeColor = playerColor(slot).withAlphaComponent(0.55)
                node.lineWidth = 16
                node.lineCap = .round
                node.zPosition = -5
                addChild(node)
                nodes.append(node)
            }
            bones.append(nodes)
        }

        figureNode.position = CGPoint(x: size.width / 2, y: size.height / 2 - 120)
        figureNode.zPosition = 2
        addChild(figureNode)
        figureGlow.strokeColor = SKColor(red: 1, green: 0.85, blue: 0.3, alpha: 0.35)
        figureGlow.lineWidth = 60
        figureGlow.lineCap = .round
        figureGlow.lineJoin = .round
        figureNode.addChild(figureGlow)
        figure.strokeColor = .white
        figure.lineWidth = 26
        figure.lineCap = .round
        figure.lineJoin = .round
        figureNode.addChild(figure)
        figureNode.isHidden = true

        shapeLabel.fontSize = 72
        shapeLabel.fontColor = .white
        shapeLabel.position = CGPoint(x: size.width / 2, y: size.height - 140)
        shapeLabel.zPosition = 10
        addChild(shapeLabel)

        progressLabel.fontSize = 32
        progressLabel.fontColor = SKColor(white: 1, alpha: 0.7)
        progressLabel.position = CGPoint(x: size.width / 2, y: size.height - 190)
        progressLabel.zPosition = 10
        addChild(progressLabel)

        messageLabel.fontSize = 96
        messageLabel.fontColor = .white
        messageLabel.position = CGPoint(x: size.width / 2, y: size.height / 2 + 40)
        messageLabel.zPosition = 20
        addChild(messageLabel)

        subMessageLabel.fontSize = 44
        subMessageLabel.fontColor = SKColor(white: 1, alpha: 0.85)
        subMessageLabel.position = CGPoint(x: size.width / 2, y: size.height / 2 - 40)
        subMessageLabel.zPosition = 20
        addChild(subMessageLabel)

        // Match meters down each side.
        let meterHeight: CGFloat = 520
        for slot in 0..<GameModel.playerCount {
            let x: CGFloat = slot == 0 ? 90 : size.width - 90
            let back = SKSpriteNode(color: SKColor(white: 1, alpha: 0.12), size: CGSize(width: 50, height: meterHeight))
            back.anchorPoint = CGPoint(x: 0.5, y: 0)
            back.position = CGPoint(x: x, y: 230)
            back.zPosition = 8
            addChild(back)

            let fill = SKSpriteNode(color: playerColor(slot), size: CGSize(width: 50, height: meterHeight))
            fill.anchorPoint = CGPoint(x: 0.5, y: 0)
            fill.position = back.position
            fill.yScale = 0
            fill.zPosition = 9
            addChild(fill)
            meterFills.append(fill)

            let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
            label.fontSize = 40
            label.fontColor = playerColor(slot)
            label.position = CGPoint(x: x, y: 170)
            label.zPosition = 10
            addChild(label)
            meterLabels.append(label)

            let total = SKLabelNode(fontNamed: "AvenirNext-Heavy")
            total.fontSize = 56
            total.fontColor = playerColor(slot)
            total.horizontalAlignmentMode = slot == 0 ? .left : .right
            total.position = CGPoint(x: slot == 0 ? 40 : size.width - 40, y: size.height - 120)
            total.zPosition = 10
            addChild(total)
            totalLabels.append(total)
        }
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        lastUpdate = currentTime
        let players = model?.players ?? Array(repeating: nil, count: GameModel.playerCount)
        let present = players.compactMap { $0 }.count
        let aspect = aspectRatio()
        drawSkeletons(players)

        // Live match for whoever is in view.
        let current = order.isEmpty ? nil : currentShape()
        var live: [Double?] = Array(repeating: nil, count: GameModel.playerCount)
        for slot in 0..<min(players.count, live.count) {
            if let pose = players[slot], let shape = current {
                live[slot] = shape.match(pose, aspect: aspect)
            }
        }
        updateMeters(live: live, players: players)

        switch state {
        case .waiting:
            figureNode.isHidden = true
            shapeLabel.text = "Christmas Shapes 🎄"
            progressLabel.text = "Copy the shapes like a mirror"
            messageLabel.text = ""
            subMessageLabel.text = present == 0 ? "Step in front of the camera to play" : "Raise both hands to start!"
            if players.contains(where: { $0.map(GameModel.bothHandsUp) ?? false }) {
                startGame(at: currentTime)
            }

        case .countdown(let endsAt):
            let remaining = Int(ceil(endsAt - currentTime))
            if remaining > 0 {
                messageLabel.text = "\(remaining)"
                subMessageLabel.text = "Get ready to strike a pose!"
                if remaining != lastBeep {
                    lastBeep = remaining
                    SoundFX.shared.countdown()
                }
            } else {
                SoundFX.shared.go()
                beginShape(0, at: currentTime)
            }

        case .approaching(let index, let startedAt, let duration):
            let elapsed = currentTime - startedAt
            let t = min(elapsed / duration, 1)
            figureNode.setScale(CGFloat(0.35 + 0.65 * t))
            figureNode.alpha = CGFloat(0.5 + 0.5 * t)

            let holding = elapsed >= duration - holdWindow
            if holding {
                subMessageLabel.text = "Hold it!"
                subMessageLabel.fontColor = SKColor(red: 1, green: 0.85, blue: 0.3, alpha: 1)
                for slot in 0..<live.count {
                    if let m = live[slot] { bestMatch[slot] = max(bestMatch[slot], m) }
                }
            } else {
                subMessageLabel.text = "Copy the shape!"
                subMessageLabel.fontColor = SKColor(white: 1, alpha: 0.85)
            }
            if elapsed >= duration {
                judge(index: index, players: players, at: currentTime)
            }

        case .reveal(let index, let endsAt):
            if currentTime >= endsAt {
                if index + 1 < order.count {
                    beginShape(index + 1, at: currentTime)
                } else {
                    finish(at: currentTime, players: present)
                }
            }

        case .results(let shownAt):
            if currentTime - shownAt > 3, players.contains(where: { $0.map(GameModel.bothHandsUp) ?? false }) {
                startGame(at: currentTime)
            }
        }
    }

    // MARK: Game flow

    private func startGame(at time: TimeInterval) {
        order = Array(ShapePose.all.shuffled().prefix(shapesPerGame))
        totals = [0, 0]
        stars = [0, 0]
        lastBeep = 0
        figureNode.isHidden = true
        shapeLabel.text = ""
        progressLabel.text = ""
        state = .countdown(endsAt: time + 3)
    }

    private func beginShape(_ index: Int, at time: TimeInterval) {
        let shape = order[index]
        bestMatch = [0, 0]
        messageLabel.text = ""
        shapeLabel.text = "\(shape.emoji)  \(shape.name)"
        progressLabel.text = "Shape \(index + 1) of \(order.count)"
        let path = Self.figurePath(for: shape)
        figure.path = path
        figureGlow.path = path
        figure.strokeColor = .white
        figureNode.isHidden = false
        figureNode.setScale(0.35)
        let fraction = order.count > 1 ? Double(index) / Double(order.count - 1) : 0
        let duration = firstShapeTime - (firstShapeTime - lastShapeTime) * fraction
        state = .approaching(index: index, startedAt: time, duration: duration)
    }

    private func judge(index: Int, players: [Pose?], at time: TimeInterval) {
        var best = 0.0
        var parts: [String] = []
        for slot in 0..<GameModel.playerCount where players[slot] != nil || bestMatch[slot] > 0 {
            let percent = Int((bestMatch[slot] * 100).rounded())
            let earned = percent >= 85 ? 3 : (percent >= 70 ? 2 : (percent >= 50 ? 1 : 0))
            totals[slot] += percent
            stars[slot] += earned
            best = max(best, bestMatch[slot])
            let starText = earned == 0 ? "–" : String(repeating: "⭐️", count: earned)
            parts.append("P\(slot + 1) \(percent)% \(starText)")
        }

        messageLabel.text = best >= 0.85 ? "Perfect!" : (best >= 0.7 ? "Great!" : (best >= 0.5 ? "Good!" : "Oops!"))
        subMessageLabel.text = parts.joined(separator: "     ")
        subMessageLabel.fontColor = .white
        figure.strokeColor = best >= 0.7 ? SKColor(red: 0.4, green: 1, blue: 0.5, alpha: 1) : SKColor(white: 0.7, alpha: 1)

        if best >= 0.85 {
            SoundFX.shared.catchStar()
        } else if best >= 0.5 {
            SoundFX.shared.catchPresent()
        } else {
            SoundFX.shared.hitCoal()
        }
        state = .reveal(index: index, endsAt: time + revealTime)
    }

    private func finish(at time: TimeInterval, players: Int) {
        state = .results(shownAt: time)
        figureNode.isHidden = true
        shapeLabel.text = "🎄 Final scores 🎄"
        progressLabel.text = ""
        SoundFX.shared.jingleBells()

        let shapes = max(order.count, 1)
        if players >= 2 || (totals[0] > 0 && totals[1] > 0) {
            if stars[0] == stars[1] {
                messageLabel.text = totals[0] == totals[1] ? "It's a tie! 🎁" : "Player \(totals[0] > totals[1] ? 1 : 2) wins on points!"
            } else {
                messageLabel.text = "Player \(stars[0] > stars[1] ? 1 : 2) wins! 🏆"
            }
            subMessageLabel.text = "P1 \(stars[0])⭐️  ·  P2 \(stars[1])⭐️   ·   Raise both hands to play again"
        } else {
            let slot = totals[0] >= totals[1] ? 0 : 1
            let average = totals[slot] / shapes
            messageLabel.text = "\(stars[slot]) ⭐️  ·  \(average)% average"
            subMessageLabel.text = "\(verdict(average)) · Raise both hands to play again"
        }
    }

    private func verdict(_ average: Int) -> String {
        switch average {
        case ..<50: return "A little wobbly – more eggnog?"
        case ..<70: return "Nicely shaped!"
        case ..<85: return "Christmas card material!"
        default: return "Shape master of the North Pole!"
        }
    }

    private func currentShape() -> ShapePose? {
        switch state {
        case .approaching(let index, _, _), .reveal(let index, _):
            return index < order.count ? order[index] : nil
        default:
            return nil
        }
    }

    // MARK: Drawing

    /// Stick figure for a shape, centred on the hips, y up.
    private static func figurePath(for shape: ShapePose) -> CGPath {
        let u: CGFloat = 120
        func end(_ start: CGPoint, _ degrees: Double, _ length: CGFloat) -> CGPoint {
            let r = degrees * .pi / 180
            return CGPoint(x: start.x + CGFloat(cos(r)) * length, y: start.y + CGFloat(sin(r)) * length)
        }
        let path = CGMutablePath()
        let neck = CGPoint(x: 0, y: 1.75 * u)
        let hip = CGPoint(x: 0, y: 0)
        path.move(to: neck)
        path.addLine(to: hip)

        let leftShoulder = CGPoint(x: -0.55 * u, y: 1.6 * u)
        let rightShoulder = CGPoint(x: 0.55 * u, y: 1.6 * u)
        path.move(to: leftShoulder)
        path.addLine(to: rightShoulder)
        let leftElbow = end(leftShoulder, shape.leftUpperArm, 1.0 * u)
        path.move(to: leftShoulder)
        path.addLine(to: leftElbow)
        path.addLine(to: end(leftElbow, shape.leftForearm, 0.9 * u))
        let rightElbow = end(rightShoulder, shape.rightUpperArm, 1.0 * u)
        path.move(to: rightShoulder)
        path.addLine(to: rightElbow)
        path.addLine(to: end(rightElbow, shape.rightForearm, 0.9 * u))

        let leftHip = CGPoint(x: -0.35 * u, y: 0)
        let rightHip = CGPoint(x: 0.35 * u, y: 0)
        path.move(to: leftHip)
        path.addLine(to: rightHip)
        let leftKnee = end(leftHip, shape.leftThigh, 1.2 * u)
        path.move(to: leftHip)
        path.addLine(to: leftKnee)
        path.addLine(to: end(leftKnee, shape.leftShin, 1.1 * u))
        let rightKnee = end(rightHip, shape.rightThigh, 1.2 * u)
        path.move(to: rightHip)
        path.addLine(to: rightKnee)
        path.addLine(to: end(rightKnee, shape.rightShin, 1.1 * u))

        let headRadius = 0.38 * u
        path.addEllipse(in: CGRect(x: -headRadius, y: 1.75 * u + 0.1 * u, width: headRadius * 2, height: headRadius * 2))
        return path
    }

    private func updateMeters(live: [Double?], players: [Pose?]) {
        for slot in 0..<meterFills.count {
            let present = slot < players.count && players[slot] != nil
            let value = CGFloat(live[slot] ?? 0)
            let fill = meterFills[slot]
            fill.yScale += (value - fill.yScale) * 0.3
            fill.isHidden = !present
            meterLabels[slot].text = present ? (live[slot].map { "\(Int($0 * 100))%" } ?? "–") : ""
            let showTotals = stars[0] + stars[1] > 0 || present
            totalLabels[slot].text = showTotals && (present || stars[slot] > 0) ? "P\(slot + 1)  \(stars[slot])⭐️" : ""
        }
    }

    private func drawSkeletons(_ players: [Pose?]) {
        for slot in 0..<min(players.count, bones.count) {
            let nodes = bones[slot]
            guard let pose = players[slot] else {
                nodes.forEach { $0.path = nil }
                continue
            }
            for (index, bone) in Joint.bones.enumerated() {
                guard let a = pose[bone.0], let b = pose[bone.1] else {
                    nodes[index].path = nil
                    continue
                }
                let path = CGMutablePath()
                path.move(to: CGPoint(x: (1 - a.x) * size.width, y: (1 - a.y) * size.height))
                path.addLine(to: CGPoint(x: (1 - b.x) * size.width, y: (1 - b.y) * size.height))
                nodes[index].path = path
            }
        }
    }

    private func aspectRatio() -> Double {
        guard let video = model?.videoSize, video.height > 0 else { return 16.0 / 9.0 }
        return Double(video.width / video.height)
    }

    private func playerColor(_ slot: Int) -> SKColor {
        slot == 0 ? .orange : .cyan
    }
}
