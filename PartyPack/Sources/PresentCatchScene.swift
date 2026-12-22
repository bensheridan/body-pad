import SpriteKit
import BodyKit

/// Present Catch: Santa flies across the sky dropping presents. Catch them with your hands,
/// grab the occasional star, and dodge the coal. 60-second rounds, one or two players.
final class PresentCatchScene: SKScene {
    weak var model: GameModel?

    // MARK: Tuning

    private let roundLength: TimeInterval = 60
    private let catchRadius: CGFloat = 115
    private let handRadius: CGFloat = 46
    private let presentPoints = 10
    private let starPoints = 25
    private let coalPenalty = 5
    private let coalChance = 0.18
    private let starChance = 0.08

    // MARK: Types

    private enum Kind {
        case present, star, coal

        var emoji: String {
            switch self {
            case .present: return ["🎁", "🎁", "🎁", "🧸", "🍬"].randomElement()!
            case .star: return "⭐️"
            case .coal: return "🪨"
            }
        }
    }

    private struct FallingItem {
        let node: SKLabelNode
        let kind: Kind
        let speed: CGFloat
        let sway: CGFloat
        let phase: CGFloat
        var age: CGFloat = 0
        let startX: CGFloat
    }

    private enum State: Equatable {
        case waiting
        case countdown(endsAt: TimeInterval)
        case playing(startedAt: TimeInterval)
        case results(shownAt: TimeInterval)
    }

    // MARK: Nodes and state

    private let santa = SKLabelNode(text: "🛷🎅")
    private let timerLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let teamLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let messageLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let subMessageLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private var scoreLabels: [SKLabelNode] = []
    private var handNodes: [[SKShapeNode]] = []     // [player][hand]
    private var bones: [[SKShapeNode]] = []
    private var snow: [(node: SKShapeNode, speed: CGFloat, drift: CGFloat)] = []

    private var items: [FallingItem] = []
    private var scores = [0, 0]
    private var caught = [0, 0]
    private var state: State = .waiting
    private var nextSpawn: TimeInterval = 0
    private var lastUpdate: TimeInterval = 0
    private var lastCountdownBeep = 0
    private var lineup = Lineup()
    private var santaDirection: CGFloat = 1
    private var isSetUp = false
    /// The players themselves, cut out of the camera and standing in the scene.
    private lazy var cutoutNode = PlayerCutoutNode(size: size)

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .aspectFit
        backgroundColor = SKColor(red: 0.04, green: 0.07, blue: 0.18, alpha: 1)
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
        cutoutNode.zPosition = -8
        addChild(cutoutNode)

        // Snow.
        for _ in 0..<90 {
            let flake = SKShapeNode(circleOfRadius: CGFloat.random(in: 2...6))
            flake.fillColor = SKColor(white: 1, alpha: CGFloat.random(in: 0.3...0.8))
            flake.strokeColor = .clear
            flake.position = CGPoint(x: CGFloat.random(in: 0...size.width), y: CGFloat.random(in: 0...size.height))
            flake.zPosition = -20
            addChild(flake)
            snow.append((node: flake, speed: CGFloat.random(in: 40...120), drift: CGFloat.random(in: -20...20)))
        }

        // Snowy ground and trees.
        let ground = SKShapeNode(rect: CGRect(x: 0, y: 0, width: size.width, height: 70))
        ground.fillColor = SKColor(white: 0.95, alpha: 1)
        ground.strokeColor = .clear
        ground.zPosition = -15
        addChild(ground)
        let trees: [(x: CGFloat, scale: CGFloat)] = [
            (90, 1.4), (230, 1.0), (size.width - 90, 1.4), (size.width - 230, 1.0),
        ]
        for (x, scale) in trees {
            let tree = emojiNode("🎄", size: 150 * scale)
            tree.position = CGPoint(x: x, y: 70 + 60 * scale)
            tree.zPosition = -14
            addChild(tree)
        }

        // Player skeletons, faint, behind everything else.
        for slot in 0..<GameModel.playerCount {
            var nodes: [SKShapeNode] = []
            for _ in Joint.bones {
                let node = SKShapeNode()
                node.strokeColor = playerColor(slot).withAlphaComponent(0.3)
                node.lineWidth = 14
                node.lineCap = .round
                node.zPosition = -10
                addChild(node)
                nodes.append(node)
            }
            bones.append(nodes)
        }

        // Hands (mittens).
        for slot in 0..<GameModel.playerCount {
            var hands: [SKShapeNode] = []
            for _ in 0..<2 {
                let hand = SKShapeNode(circleOfRadius: handRadius)
                hand.fillColor = playerColor(slot).withAlphaComponent(0.55)
                hand.strokeColor = .white
                hand.lineWidth = 5
                hand.zPosition = 5
                hand.isHidden = true
                let glove = emojiNode("🧤", size: 54)
                hand.addChild(glove)
                addChild(hand)
                hands.append(hand)
            }
            handNodes.append(hands)
        }

        santa.fontSize = 110
        santa.verticalAlignmentMode = .center
        santa.position = CGPoint(x: size.width / 2, y: size.height - 110)
        santa.zPosition = 3
        addChild(santa)

        for slot in 0..<GameModel.playerCount {
            let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
            label.fontSize = 64
            label.fontColor = playerColor(slot)
            label.horizontalAlignmentMode = slot == 0 ? .left : .right
            label.position = CGPoint(x: slot == 0 ? 40 : size.width - 40, y: size.height - 230)
            label.zPosition = 10
            addChild(label)
            scoreLabels.append(label)
        }

        timerLabel.fontSize = 72
        timerLabel.fontColor = .white
        timerLabel.position = CGPoint(x: size.width / 2, y: size.height - 250)
        timerLabel.zPosition = 10
        addChild(timerLabel)

        teamLabel.fontSize = 34
        teamLabel.fontColor = SKColor(white: 1, alpha: 0.75)
        teamLabel.position = CGPoint(x: size.width / 2, y: size.height - 300)
        teamLabel.zPosition = 10
        addChild(teamLabel)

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

        updateScoreLabels(players: 0)
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : CGFloat(min(currentTime - lastUpdate, 1.0 / 20.0))
        lastUpdate = currentTime

        let players = model?.players ?? Array(repeating: nil, count: GameModel.playerCount)
        let present = players.compactMap { $0 }.count
        lineup.see(Set(players.indices.filter { players[$0] != nil }), at: currentTime)

        animateSnow(dt: dt)
        animateSanta(dt: dt, time: currentTime)
        // Show the real players when the cut-out is running; stick figures otherwise.
        cutoutNode.refresh(from: model)
        drawSkeletons(cutoutNode.isShowing ? Array(repeating: nil, count: players.count) : players)
        let hands = updateHands(players)

        switch state {
        case .waiting:
            timerLabel.text = ""
            teamLabel.text = ""
            messageLabel.text = "Present Catch 🎁"
            subMessageLabel.text = present == 0
                ? "Step in front of the camera to play"
                : "Raise both hands to start!"
            updateScoreLabels(players: present)
            if players.contains(where: { $0.map(Self.bothHandsUp) ?? false }) {
                startCountdown(at: currentTime)
            }

        case .countdown(let endsAt):
            let remaining = Int(ceil(endsAt - currentTime))
            if remaining > 0 {
                messageLabel.text = "\(remaining)"
                subMessageLabel.text = "Get ready to catch!"
                if remaining != lastCountdownBeep {
                    lastCountdownBeep = remaining
                    SoundFX.shared.countdown()
                }
            } else {
                messageLabel.text = ""
                subMessageLabel.text = ""
                SoundFX.shared.go()
                scores = [0, 0]
                caught = [0, 0]
                lineup.lock(at: currentTime)
                state = .playing(startedAt: currentTime)
                nextSpawn = currentTime + 0.5
            }

        case .playing(let startedAt):
            let elapsed = currentTime - startedAt
            let remaining = max(0, roundLength - elapsed)
            timerLabel.text = "⏱ \(Int(ceil(remaining)))"
            let progress = min(elapsed / roundLength, 1)

            if currentTime >= nextSpawn {
                spawnItem(progress: progress, players: max(present, 1))
                let interval = (1.1 - 0.6 * progress) * (present >= 2 ? 0.7 : 1.0)
                nextSpawn = currentTime + interval
            }
            moveItems(dt: dt, hands: hands)
            // Anyone who steps in and catches something is playing too.
            for slot in caught.indices where caught[slot] > 0 { lineup.add(slot) }
            updateScoreLabels(players: lineup.slots.count)
            subMessageLabel.text = lineup.missing(at: currentTime)
                .map { "Player \($0 + 1), come back!" }.joined(separator: "  ·  ")

            if remaining <= 0 {
                finishRound(at: currentTime, players: lineup.slots.count)
            } else if present == 0, lineup.everyoneGone(at: currentTime, grace: 4) {
                resetToWaiting()
            }

        case .results(let shownAt):
            moveItems(dt: dt, hands: [])
            if currentTime - shownAt > 3, players.contains(where: { $0.map(Self.bothHandsUp) ?? false }) {
                startCountdown(at: currentTime)
            }
        }
    }

    // MARK: Round flow

    private func startCountdown(at time: TimeInterval) {
        clearItems()
        lastCountdownBeep = 0
        state = .countdown(endsAt: time + 3)
    }

    private func resetToWaiting() {
        clearItems()
        state = .waiting
    }

    private func finishRound(at time: TimeInterval, players: Int) {
        state = .results(shownAt: time)
        timerLabel.text = ""
        SoundFX.shared.jingleBells()

        let total = scores.reduce(0, +)
        if players >= 2 {
            if scores[0] == scores[1] {
                messageLabel.text = "It's a tie! 🎄"
            } else {
                let winner = scores[0] > scores[1] ? 1 : 2
                messageLabel.text = "Player \(winner) wins! 🏆"
            }
            subMessageLabel.text = "Team total \(total) – \(verdict(for: total / 2)) · Raise both hands to play again"
        } else {
            messageLabel.text = "\(total) points! 🎅"
            subMessageLabel.text = "\(verdict(for: total)) · Raise both hands to play again"
        }
    }

    private func verdict(for points: Int) -> String {
        switch points {
        case ..<80: return "Santa needs more helpers"
        case ..<160: return "Nice work, elf!"
        case ..<260: return "Head elf material!"
        default: return "Santa's official present catcher!"
        }
    }

    // MARK: Items

    private func spawnItem(progress: Double, players: Int) {
        let roll = Double.random(in: 0..<1)
        let kind: Kind = roll < coalChance ? .coal : (roll < coalChance + starChance ? .star : .present)
        let node = emojiNode(kind.emoji, size: kind == .star ? 80 : 96)
        let margin: CGFloat = 140
        let x = min(max(santa.position.x + .random(in: -60...60), margin), size.width - margin)
        node.position = CGPoint(x: x, y: santa.position.y - 40)
        node.zPosition = 4
        node.run(.repeatForever(.sequence([
            .rotate(byAngle: 0.25, duration: 0.6),
            .rotate(byAngle: -0.25, duration: 0.6),
        ])))
        addChild(node)

        let baseSpeed = CGFloat(230 + 330 * progress)
        let speed = baseSpeed * (kind == .star ? 1.25 : 1) * .random(in: 0.85...1.15)
        items.append(FallingItem(node: node, kind: kind, speed: speed,
                                 sway: .random(in: 20...70), phase: .random(in: 0...(2 * .pi)), startX: x))
    }

    private func moveItems(dt: CGFloat, hands: [(slot: Int, point: CGPoint)]) {
        var remaining: [FallingItem] = []
        for var item in items {
            item.age += dt
            item.node.position.y -= item.speed * dt
            item.node.position.x = item.startX + sin(item.age * 2 + item.phase) * item.sway

            if let catcher = hands.first(where: { hypot($0.point.x - item.node.position.x, $0.point.y - item.node.position.y) < catchRadius }) {
                collect(item, by: catcher.slot)
                continue
            }
            if item.node.position.y < 40 {
                item.node.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
                continue
            }
            remaining.append(item)
        }
        items = remaining
    }

    private func collect(_ item: FallingItem, by slot: Int) {
        let node = item.node
        node.removeAllActions()
        let points: Int
        switch item.kind {
        case .present:
            points = presentPoints
            caught[slot] += 1
            SoundFX.shared.catchPresent()
        case .star:
            points = starPoints
            caught[slot] += 1
            SoundFX.shared.catchStar()
        case .coal:
            points = -coalPenalty
            SoundFX.shared.hitCoal()
            flashHands(of: slot)
        }
        scores[slot] = max(0, scores[slot] + points)

        node.run(.sequence([
            .group([.scale(to: 1.8, duration: 0.15), .fadeOut(withDuration: 0.25)]),
            .removeFromParent(),
        ]))

        let popup = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        popup.text = points > 0 ? "+\(points)" : "\(points)"
        popup.fontSize = 56
        popup.fontColor = points > 0 ? playerColor(slot) : .red
        popup.position = node.position
        popup.zPosition = 15
        addChild(popup)
        popup.run(.sequence([
            .group([.moveBy(x: 0, y: 90, duration: 0.6), .fadeOut(withDuration: 0.6)]),
            .removeFromParent(),
        ]))
    }

    private func clearItems() {
        items.forEach { $0.node.removeFromParent() }
        items.removeAll()
    }

    // MARK: Players

    /// Hand positions on screen: each wrist nudged a little past the wrist, along the forearm.
    private func updateHands(_ players: [Pose?]) -> [(slot: Int, point: CGPoint)] {
        var result: [(slot: Int, point: CGPoint)] = []
        for slot in 0..<min(players.count, handNodes.count) {
            let nodes = handNodes[slot]
            guard let pose = players[slot] else {
                nodes.forEach { $0.isHidden = true }
                continue
            }
            let joints: [(Joint, Joint)] = [(.leftWrist, .leftElbow), (.rightWrist, .rightElbow)]
            for (index, pair) in joints.enumerated() {
                guard let wrist = pose[pair.0] else {
                    nodes[index].isHidden = true
                    continue
                }
                var x = wrist.x, y = wrist.y
                if let elbow = pose[pair.1] {
                    x += (wrist.x - elbow.x) * 0.3
                    y += (wrist.y - elbow.y) * 0.3
                }
                let point = screenPoint(x: x, y: y)
                nodes[index].position = point
                nodes[index].isHidden = false
                result.append((slot, point))
            }
        }
        return result
    }

    private static func bothHandsUp(_ pose: Pose) -> Bool {
        let f = FeatureExtractor.compute(pose, calibration: nil)
        return (f.leftArmRaise ?? -1) > 0.3 && (f.rightArmRaise ?? -1) > 0.3
    }

    private func flashHands(of slot: Int) {
        guard slot < handNodes.count else { return }
        for hand in handNodes[slot] {
            hand.removeAction(forKey: "flash")
            hand.run(.sequence([
                .run { hand.fillColor = SKColor.red.withAlphaComponent(0.8) },
                .wait(forDuration: 0.3),
                .run { [weak self] in hand.fillColor = (self?.playerColor(slot) ?? .white).withAlphaComponent(0.55) },
            ]), withKey: "flash")
        }
    }

    private func updateScoreLabels(players: Int) {
        let active = model?.players ?? []
        for slot in 0..<scoreLabels.count {
            let isHere = slot < active.count && active[slot] != nil
            scoreLabels[slot].text = isHere || scores[slot] > 0 ? "P\(slot + 1)  \(scores[slot])" : ""
        }
        if case .playing = state, players >= 2 {
            teamLabel.text = "Team \(scores.reduce(0, +))"
        } else if case .playing = state {
            teamLabel.text = ""
        }
    }

    // MARK: Scenery

    private func animateSnow(dt: CGFloat) {
        for flake in snow {
            flake.node.position.y -= flake.speed * dt
            flake.node.position.x += flake.drift * dt
            if flake.node.position.y < -10 {
                flake.node.position = CGPoint(x: CGFloat.random(in: 0...size.width), y: size.height + 10)
            }
        }
    }

    private func animateSanta(dt: CGFloat, time: TimeInterval) {
        let speed: CGFloat = 380
        santa.position.x += santaDirection * speed * dt
        if santa.position.x > size.width - 150 {
            santaDirection = -1
        } else if santa.position.x < 150 {
            santaDirection = 1
        }
        santa.xScale = santaDirection > 0 ? -1 : 1   // face the direction of travel
        santa.position.y = size.height - 110 + CGFloat(sin(time * 2)) * 18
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
                path.move(to: screenPoint(x: a.x, y: a.y))
                path.addLine(to: screenPoint(x: b.x, y: b.y))
                nodes[index].path = path
            }
        }
    }

    // MARK: Helpers

    /// Mirrored camera coordinates → scene coordinates (origin bottom-left).
    private func screenPoint(x: Double, y: Double) -> CGPoint {
        CGPoint(x: (1 - x) * size.width, y: (1 - y) * size.height)
    }

    private func playerColor(_ slot: Int) -> SKColor {
        slot == 0 ? .orange : .cyan
    }

    private func emojiNode(_ emoji: String, size: CGFloat) -> SKLabelNode {
        let node = SKLabelNode(text: emoji)
        node.fontSize = size
        node.verticalAlignmentMode = .center
        node.horizontalAlignmentMode = .center
        return node
    }
}
