import SpriteKit
import BodyKit

/// Snowball Dodge: obstacles fly out of the TV towards you.
/// Ice boxes are aimed at one player at a time (in that player's colour) and stop just to one side
/// of their head – lean the other way to get out of the box. Boxes alternate between players so you
/// never both lean at once. Garlands span everyone: squat under them.
final class SnowballDodgeScene: SKScene {
    weak var model: GameModel?

    // MARK: Tuning

    private let roundLength: TimeInterval = 60
    private let leanToDodge = 0.2         // head offset from hips, in torso lengths
    private let squatToDodge = 0.22       // head drop below standing height, in torso lengths
    private let legLiftToDodge = 0.22     // one ankle/knee higher than the other, in torso lengths
    private let legLiftWindow = 0.45      // a lift this recently before the log arrives counts
    private let dodgePoints = 10
    private let bonusPoints = 15           // batting a snowball away, collecting a present
    private let hitPenalty = 5

    // MARK: Types

    private enum Kind {
        case box        // to one side of a player's head: lean the other way
        case snowball   // straight at a player's head: lean either way, or squat
        case garland    // across everyone: squat
        case log        // under one of a player's feet: lift that leg
        case present    // within a player's reach: touch it with a hand to collect
    }

    private enum Side {
        case left, right   // which side of the player's head the box sits on (screen side)
    }

    private struct Stance {
        var lean: Double    // + towards screen right
        var squat: Double   // + lower than standing
    }

    private final class Obstacle {
        let kind: Kind
        let target: Int?          // player slot for boxes; nil = everyone (garland)
        let side: Side?
        let finalRect: CGRect     // where it ends up on screen when it reaches the player
        let node: SKShapeNode
        let label: SKLabelNode
        let spawnedAt: TimeInterval
        let travel: TimeInterval
        var judged = false

        init(kind: Kind, target: Int?, side: Side?, finalRect: CGRect, node: SKShapeNode, label: SKLabelNode,
             spawnedAt: TimeInterval, travel: TimeInterval) {
            self.kind = kind
            self.target = target
            self.side = side
            self.finalRect = finalRect
            self.node = node
            self.label = label
            self.spawnedAt = spawnedAt
            self.travel = travel
        }
    }

    private final class PlayerState {
        var standingHeadY: Double?
        var lastLeftLift: TimeInterval = -.infinity    // player's own left leg (screen left in the mirror)
        var lastRightLift: TimeInterval = -.infinity
        var stance: Stance?
        var score = 0
        var dodges = 0
        var hits = 0

        func reset() {
            score = 0
            dodges = 0
            hits = 0
        }
    }

    private enum State: Equatable {
        case waiting
        case countdown(endsAt: TimeInterval)
        case playing(startedAt: TimeInterval)
        case results(shownAt: TimeInterval)
    }

    // MARK: State and nodes

    private var state: State = .waiting
    private let playerStates = [PlayerState(), PlayerState()]
    private var obstacles: [Obstacle] = []
    private var nextSpawn: TimeInterval = 0
    private var lastWasGarland = false
    private var nextTarget = 0
    private var lastBeep = 0
    private var isSetUp = false
    /// The players themselves, cut out of the camera and standing in the scene.
    private lazy var cutoutNode = PlayerCutoutNode(size: size)
    private var lastUpdateTime: TimeInterval = 0

    private var vanishingPoint: CGPoint { CGPoint(x: size.width / 2, y: size.height * 0.6) }

    private var bones: [[SKShapeNode]] = []
    private var markers: [SKShapeNode] = []
    private var scoreLabels: [SKLabelNode] = []
    private let timerLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let messageLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let subMessageLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .aspectFit
        backgroundColor = SKColor(red: 0.06, green: 0.1, blue: 0.22, alpha: 1)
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
        cutoutNode.zPosition = -12
        addChild(cutoutNode)

        // Tunnel lines converging on the vanishing point.
        let tunnel = SKShapeNode()
        let path = CGMutablePath()
        let corners = [CGPoint(x: 0, y: 0), CGPoint(x: size.width, y: 0),
                       CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)]
        for corner in corners {
            path.move(to: corner)
            path.addLine(to: vanishingPoint)
        }
        for depth in [0.25, 0.45, 0.7] {
            let s = CGFloat(depth)
            path.addRect(CGRect(x: vanishingPoint.x - size.width / 2 * s, y: vanishingPoint.y - size.height * 0.6 * s,
                                width: size.width * s, height: size.height * s))
        }
        tunnel.path = path
        tunnel.strokeColor = SKColor(red: 0.6, green: 0.8, blue: 1, alpha: 0.25)
        tunnel.lineWidth = 3
        tunnel.zPosition = -30
        addChild(tunnel)

        // Faint player skeletons.
        for slot in 0..<GameModel.playerCount {
            var nodes: [SKShapeNode] = []
            for _ in Joint.bones {
                let node = SKShapeNode()
                node.strokeColor = playerColor(slot).withAlphaComponent(0.35)
                node.lineWidth = 14
                node.lineCap = .round
                node.zPosition = -20
                addChild(node)
                nodes.append(node)
            }
            bones.append(nodes)
        }

        // Dodge markers: where your head is relative to standing straight.
        for slot in 0..<GameModel.playerCount {
            let box = SKShapeNode(rect: CGRect(x: -150, y: -110, width: 300, height: 140), cornerRadius: 16)
            box.strokeColor = playerColor(slot).withAlphaComponent(0.5)
            box.lineWidth = 3
            box.fillColor = SKColor(white: 0, alpha: 0.3)
            box.position = markerHome(slot)
            box.zPosition = 30
            addChild(box)

            let marker = SKShapeNode(circleOfRadius: 22)
            marker.fillColor = playerColor(slot)
            marker.strokeColor = .white
            marker.lineWidth = 3
            marker.zPosition = 31
            marker.position = markerHome(slot)
            addChild(marker)
            markers.append(marker)

            let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
            label.fontSize = 56
            label.fontColor = playerColor(slot)
            label.horizontalAlignmentMode = slot == 0 ? .left : .right
            label.position = CGPoint(x: slot == 0 ? 40 : size.width - 40, y: size.height - 110)
            label.zPosition = 30
            addChild(label)
            scoreLabels.append(label)
        }

        timerLabel.fontSize = 64
        timerLabel.fontColor = .white
        timerLabel.position = CGPoint(x: size.width / 2, y: size.height - 110)
        timerLabel.zPosition = 30
        addChild(timerLabel)

        messageLabel.fontSize = 96
        messageLabel.fontColor = .white
        messageLabel.position = CGPoint(x: size.width / 2, y: size.height / 2 + 60)
        messageLabel.zPosition = 40
        addChild(messageLabel)

        subMessageLabel.fontSize = 42
        subMessageLabel.fontColor = SKColor(white: 1, alpha: 0.85)
        subMessageLabel.position = CGPoint(x: size.width / 2, y: size.height / 2 - 20)
        subMessageLabel.zPosition = 40
        addChild(subMessageLabel)
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        lastUpdateTime = currentTime
        let players = model?.players ?? Array(repeating: nil, count: GameModel.playerCount)
        let present = players.compactMap { $0 }.count
        // Show the real players when the cut-out is running; stick figures otherwise.
        cutoutNode.refresh(from: model)
        drawSkeletons(cutoutNode.isShowing ? Array(repeating: nil, count: players.count) : players)
        updateStances(players, time: currentTime)

        switch state {
        case .waiting:
            timerLabel.text = ""
            messageLabel.text = "Snowball Dodge ❄️"
            subMessageLabel.text = present == 0
                ? "Step in front of the camera to play"
                : "Lean, squat, lift a leg, grab presents, smash snowballs · raise both hands to start"
            updateScoreLabels(players)
            if players.contains(where: { $0.map(GameModel.bothHandsUp) ?? false }) {
                playerStates.forEach { $0.reset() }
                lastBeep = 0
                state = .countdown(endsAt: currentTime + 3)
            }

        case .countdown(let endsAt):
            let remaining = Int(ceil(endsAt - currentTime))
            if remaining > 0 {
                messageLabel.text = "\(remaining)"
                subMessageLabel.text = "Stand tall in the middle…"
                if remaining != lastBeep {
                    lastBeep = remaining
                    SoundFX.shared.countdown()
                }
            } else {
                messageLabel.text = ""
                subMessageLabel.text = ""
                SoundFX.shared.go()
                state = .playing(startedAt: currentTime)
                nextSpawn = currentTime + 0.8
            }

        case .playing(let startedAt):
            let elapsed = currentTime - startedAt
            let remaining = max(0, roundLength - elapsed)
            timerLabel.text = "⏱ \(Int(ceil(remaining)))"
            let progress = min(elapsed / roundLength, 1)

            if currentTime >= nextSpawn, remaining > 2.5 {
                spawn(at: currentTime, progress: progress, players: players)
                nextSpawn = currentTime + (1.5 - 0.7 * progress)
            }
            moveObstacles(now: currentTime, players: players)
            updateScoreLabels(players)
            if remaining <= 0 && obstacles.isEmpty { finish(at: currentTime, players: present) }

        case .results(let shownAt):
            moveObstacles(now: currentTime, players: [])
            if currentTime - shownAt > 3, players.contains(where: { $0.map(GameModel.bothHandsUp) ?? false }) {
                state = .waiting
            }
        }
    }

    // MARK: Stance

    /// Lean: head (nose) offset from the hips, sideways, in torso lengths, + = screen right.
    /// Squat: how far the head has dropped below its usual standing height.
    private func updateStances(_ players: [Pose?], time: TimeInterval) {
        let aspect = aspectRatio()
        for slot in 0..<min(players.count, playerStates.count) {
            let ps = playerStates[slot]
            guard let pose = players[slot],
                  let lh = pose[.leftHip], let rh = pose[.rightHip],
                  let ls = pose[.leftShoulder], let rs = pose[.rightShoulder] else {
                ps.stance = nil
                markers[slot].isHidden = true
                continue
            }
            let hipX = (lh.x + rh.x) / 2, hipY = (lh.y + rh.y) / 2
            let shoulderX = (ls.x + rs.x) / 2, shoulderY = (ls.y + rs.y) / 2
            let torso = hypot((shoulderX - hipX) * aspect, shoulderY - hipY)
            guard torso > 0.02 else { continue }

            let head = pose[.nose] ?? Pose.Point(x: shoulderX, y: shoulderY - torso * 0.35, confidence: 0)
            let lean = -(head.x - hipX) * aspect / torso      // mirrored: + = screen right

            let standing = ps.standingHeadY ?? head.y
            let squat = (head.y - standing) / torso            // image y grows downward
            // Follow the standing height slowly, but not while squatting (and snap up if taller).
            if head.y < standing {
                ps.standingHeadY = head.y
            } else if squat < squatToDodge / 2 {
                ps.standingHeadY = standing + (head.y - standing) * 0.03
            }

            let stance = Stance(lean: lean, squat: squat)
            ps.stance = stance
            if let lift = FeatureExtractor.compute(pose, calibration: nil).legLift {
                if lift > legLiftToDodge { ps.lastLeftLift = time }      // + = left leg higher
                if lift < -legLiftToDodge { ps.lastRightLift = time }
            }

            let marker = markers[slot]
            marker.isHidden = false
            let home = markerHome(slot)
            let x = home.x + CGFloat(max(-1, min(1, lean / (leanToDodge * 2)))) * 130
            let y = home.y - CGFloat(max(0, min(1, squat / (squatToDodge * 2)))) * 100
            marker.position = CGPoint(x: x, y: y)
        }
    }

    // MARK: Obstacles

    /// Screen geometry of a player right now: where their head sits when standing straight, and their torso size.
    private func geometry(of slot: Int, players: [Pose?]) -> (neutralX: CGFloat, headY: CGFloat, torso: CGFloat)? {
        guard slot < players.count, let pose = players[slot],
              let lh = pose[.leftHip], let rh = pose[.rightHip],
              let ls = pose[.leftShoulder], let rs = pose[.rightShoulder] else { return nil }
        func screen(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: (1 - x) * size.width, y: (1 - y) * size.height)
        }
        let hip = screen((lh.x + rh.x) / 2, (lh.y + rh.y) / 2)
        let shoulder = screen((ls.x + rs.x) / 2, (ls.y + rs.y) / 2)
        let torso = hypot(shoulder.x - hip.x, shoulder.y - hip.y)
        guard torso > 20 else { return nil }
        let standingY = playerStates[slot].standingHeadY.map { (1 - $0) * size.height } ?? (shoulder.y + torso * 0.35)
        return (hip.x, CGFloat(standingY), torso)
    }

    /// Screen height of the player's feet (lowest ankle, else estimated from the knees).
    private func footY(of slot: Int, players: [Pose?]) -> CGFloat? {
        guard slot < players.count, let pose = players[slot] else { return nil }
        let ankles = [pose[.leftAnkle], pose[.rightAnkle]].compactMap { $0 }
        if let lowest = ankles.map(\.y).max() {
            return (1 - lowest) * size.height
        }
        let knees = [pose[.leftKnee], pose[.rightKnee]].compactMap { $0 }
        if let lowest = knees.map(\.y).max(), let hip = pose[.leftHip] ?? pose[.rightHip] {
            return (1 - min(lowest + (lowest - hip.y), 1)) * size.height
        }
        return nil
    }

    /// Where a hand counts as touching: generous for presents, a little bigger than the snowball otherwise.
    private func reachRect(for obstacle: Obstacle) -> CGRect {
        let rect = obstacle.finalRect
        let grow: CGFloat = obstacle.kind == .present ? 0.6 : 0.25
        return rect.insetBy(dx: -grow * rect.width, dy: -grow * rect.height)
    }

    /// Hands on screen: each wrist nudged a little further along the forearm.
    private func handPoints(of slot: Int, players: [Pose?]) -> [CGPoint] {
        guard slot < players.count, let pose = players[slot] else { return [] }
        var result: [CGPoint] = []
        for (wristJoint, elbowJoint) in [(Joint.leftWrist, Joint.leftElbow), (Joint.rightWrist, Joint.rightElbow)] {
            guard let wrist = pose[wristJoint] else { continue }
            var x = wrist.x, y = wrist.y
            if let elbow = pose[elbowJoint] {
                x += (wrist.x - elbow.x) * 0.3
                y += (wrist.y - elbow.y) * 0.3
            }
            result.append(CGPoint(x: (1 - x) * size.width, y: (1 - y) * size.height))
        }
        return result
    }

    private func headPoint(of slot: Int, players: [Pose?]) -> CGPoint? {
        guard slot < players.count, let pose = players[slot] else { return nil }
        if let nose = pose[.nose] {
            return CGPoint(x: (1 - nose.x) * size.width, y: (1 - nose.y) * size.height)
        }
        guard let ls = pose[.leftShoulder], let rs = pose[.rightShoulder],
              let lh = pose[.leftHip], let rh = pose[.rightHip] else { return nil }
        let sx = (ls.x + rs.x) / 2, sy = (ls.y + rs.y) / 2
        let torso = abs((lh.y + rh.y) / 2 - sy)
        return CGPoint(x: (1 - sx) * size.width, y: (1 - (sy - torso * 0.35)) * size.height)
    }

    private func spawn(at time: TimeInterval, progress: Double, players: [Pose?]) {
        let present = (0..<players.count).filter { players[$0] != nil }
        guard !present.isEmpty else { return }

        let node = SKShapeNode()
        node.zPosition = 5
        node.lineWidth = 6
        let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        label.verticalAlignmentMode = .center
        label.zPosition = 6
        let travel = 2.4 - 1.0 * progress

        // About one in four is a garland for everyone (never two in a row).
        if !lastWasGarland, Double.random(in: 0..<1) < 0.25 {
            lastWasGarland = true
            let heads = present.compactMap { geometry(of: $0, players: players) }
            let headY = heads.map { $0.headY }.max() ?? size.height * 0.7
            let torso = heads.map { $0.torso }.max() ?? 200
            // A band hanging from above down to a little below head height.
            let bottom = headY - torso * 0.22
            let rect = CGRect(x: -40, y: bottom, width: size.width + 80, height: size.height - bottom + 40)
            node.fillColor = SKColor(red: 0.1, green: 0.55, blue: 0.2, alpha: 0.85)
            node.strokeColor = SKColor(red: 1, green: 0.85, blue: 0.2, alpha: 1)
            label.text = "🎄  ⬇️ SQUAT ⬇️  🎄"
            addChild(node)
            addChild(label)
            obstacles.append(Obstacle(kind: .garland, target: nil, side: nil, finalRect: rect, node: node, label: label,
                                      spawnedAt: time, travel: travel))
            return
        }
        lastWasGarland = false

        // Boxes take turns between the players who are here.
        let ordered = present.sorted()
        let slot = ordered.first(where: { $0 >= nextTarget }) ?? ordered[0]
        nextTarget = slot + 1
        guard let g = geometry(of: slot, players: players) else { return }

        let roll = Double.random(in: 0..<1)

        // Logs under one foot – lift that leg. (Screen left is the player's own left in the mirror.)
        if roll < 0.15 {
            let side: Side = Bool.random() ? .left : .right
            let feetY = footY(of: slot, players: players) ?? (g.headY - 3.1 * g.torso)
            let footX = g.neutralX + (side == .left ? -0.3 : 0.3) * g.torso
            let rect = CGRect(x: footX - 0.4 * g.torso, y: feetY - 0.05 * g.torso, width: 0.8 * g.torso, height: 0.32 * g.torso)
            node.fillColor = SKColor(red: 0.9, green: 0.15, blue: 0.2, alpha: 0.9)
            node.strokeColor = playerColor(slot)
            node.lineWidth = 10
            label.text = side == .left ? "🦵 LEFT" : "RIGHT 🦵"
            addChild(node)
            addChild(label)
            obstacles.append(Obstacle(kind: .log, target: slot, side: side, finalRect: rect, node: node, label: label,
                                      spawnedAt: time, travel: travel))
            return
        }

        // Presents within arm's reach, out to one side at chest height – grab with a hand.
        if roll < 0.35 {
            let side: Side = Bool.random() ? .left : .right
            let w = 0.55 * g.torso
            let cx = g.neutralX + (side == .left ? -1.05 : 1.05) * g.torso
            let cy = g.headY - 0.45 * g.torso
            let rect = CGRect(x: cx - w / 2, y: cy - w / 2, width: w, height: w)
            node.fillColor = playerColor(slot).withAlphaComponent(0.35)
            node.strokeColor = SKColor(red: 1, green: 0.85, blue: 0.2, alpha: 1)
            node.lineWidth = 8
            label.text = "🎁"
            addChild(node)
            addChild(label)
            obstacles.append(Obstacle(kind: .present, target: slot, side: side, finalRect: rect, node: node, label: label,
                                      spawnedAt: time, travel: travel))
            return
        }

        // Snowballs straight at the head – dodge either way, squat, or bat it away with a hand.
        if roll < 0.6 {
            let r = CGFloat(leanToDodge) * g.torso
            let rect = CGRect(x: g.neutralX - r, y: g.headY - r, width: r * 2, height: r * 2)
            node.fillColor = .white
            node.strokeColor = playerColor(slot)
            node.lineWidth = 10
            label.text = "❄️"
            addChild(node)
            addChild(label)
            obstacles.append(Obstacle(kind: .snowball, target: slot, side: nil, finalRect: rect, node: node, label: label,
                                      spawnedAt: time, travel: travel))
            return
        }

        let side: Side = Bool.random() ? .left : .right
        // Covers the head's standing position and that side; leaning the other way escapes it.
        let inner = CGFloat(leanToDodge) * g.torso
        let outer = 0.95 * g.torso
        let minX = side == .right ? g.neutralX - inner : g.neutralX - outer
        let rect = CGRect(x: minX, y: g.headY - 0.45 * g.torso, width: inner + outer, height: 0.9 * g.torso)

        node.fillColor = playerColor(slot).withAlphaComponent(0.6)
        node.strokeColor = .white
        label.text = side == .right ? "⬅️" : "➡️"
        addChild(node)
        addChild(label)
        obstacles.append(Obstacle(kind: .box, target: slot, side: side, finalRect: rect, node: node, label: label,
                                  spawnedAt: time, travel: travel))
    }

    private func moveObstacles(now: TimeInterval, players: [Pose?]) {
        var keep: [Obstacle] = []
        let vp = vanishingPoint
        for obstacle in obstacles {
            let t = (now - obstacle.spawnedAt) / obstacle.travel   // 0 far away … 1 at the player
            let z = 1 - t
            if z < -0.25 {
                obstacle.node.removeFromParent()
                obstacle.label.removeFromParent()
                continue
            }
            // Perspective: grow out of the vanishing point towards where it will meet the player.
            let scale = CGFloat(1 / (1 + max(z, -0.1) * 7))   // clamp so it never flips past the camera
            let final = obstacle.finalRect
            let center = CGPoint(x: vp.x + (final.midX - vp.x) * scale, y: vp.y + (final.midY - vp.y) * scale)
            let rect = CGRect(x: center.x - final.width * scale / 2, y: center.y - final.height * scale / 2,
                              width: final.width * scale, height: final.height * scale)
            if obstacle.kind == .snowball {
                obstacle.node.path = CGPath(ellipseIn: rect, transform: nil)
            } else {
                obstacle.node.path = CGPath(roundedRect: rect, cornerWidth: min(14 * scale, rect.width / 3),
                                            cornerHeight: min(14 * scale, rect.height / 3), transform: nil)
            }
            obstacle.label.position = CGPoint(x: rect.midX, y: rect.midY)
            let baseFont: CGFloat
            switch obstacle.kind {
            case .garland: baseFont = 60
            case .snowball: baseFont = 50
            case .log: baseFont = 40
            case .present: baseFont = 110
            case .box: baseFont = 80
            }
            obstacle.label.fontSize = baseFont * scale
            let alpha = z < 0 ? CGFloat(max(0, 1 + z * 4)) : CGFloat(min(1, 0.3 + t))
            obstacle.node.alpha = alpha
            obstacle.label.alpha = alpha

            // Presents can be grabbed as you reach for them in the last part of their flight.
            if !obstacle.judged, obstacle.kind == .present, t >= 0.8, let slot = obstacle.target,
               handPoints(of: slot, players: players).contains(where: { reachRect(for: obstacle).contains($0) }) {
                obstacle.judged = true
                judge(obstacle, players: players)
                obstacle.node.isHidden = true    // caught – the popup shows where it went
                obstacle.label.isHidden = true
            }

            if !obstacle.judged && z <= 0 {
                obstacle.judged = true
                judge(obstacle, players: players)
            }
            keep.append(obstacle)
        }
        obstacles = keep
    }

    private func judge(_ obstacle: Obstacle, players: [Pose?]) {
        guard case .playing = state else { return }
        let slots: [Int]
        if let target = obstacle.target {
            slots = [target]
        } else {
            slots = (0..<min(players.count, playerStates.count)).filter { players[$0] != nil }
        }

        var anyHit = false
        var anyDodge = false
        var anyBonus = false
        for slot in slots {
            guard slot < players.count, players[slot] != nil else { continue }
            let ps = playerStates[slot]
            let hands = handPoints(of: slot, players: players)
            let reach = reachRect(for: obstacle)

            switch obstacle.kind {
            case .present:
                if hands.contains(where: { reach.contains($0) }) {
                    ps.score += bonusPoints
                    anyBonus = true
                    popup("🎁 +\(bonusPoints)", color: playerColor(slot), at: CGPoint(x: obstacle.finalRect.midX, y: obstacle.finalRect.midY))
                } else {
                    popup("missed", color: SKColor(white: 1, alpha: 0.6), at: CGPoint(x: obstacle.finalRect.midX, y: obstacle.finalRect.midY))
                }
                continue
            case .snowball where hands.contains(where: { reach.contains($0) }):
                ps.score += bonusPoints
                ps.dodges += 1
                anyBonus = true
                popup("SMASH! +\(bonusPoints)", color: playerColor(slot), at: CGPoint(x: obstacle.finalRect.midX, y: obstacle.finalRect.midY))
                continue
            default:
                break
            }

            let hit: Bool
            switch obstacle.kind {
            case .box:
                guard let head = headPoint(of: slot, players: players) else { continue }
                hit = obstacle.finalRect.contains(head)
            case .snowball:
                guard let head = headPoint(of: slot, players: players) else { continue }
                let r = obstacle.finalRect.width / 2
                hit = hypot(head.x - obstacle.finalRect.midX, head.y - obstacle.finalRect.midY) < r
            case .garland:
                guard let stance = ps.stance else { continue }
                hit = stance.squat < squatToDodge
            case .log:
                let lifted = obstacle.side == .left ? ps.lastLeftLift : ps.lastRightLift
                hit = lastUpdateTime - lifted > legLiftWindow
            case .present:
                continue
            }
            if hit {
                ps.hits += 1
                ps.score = max(0, ps.score - hitPenalty)
                anyHit = true
                splat(slot: slot, players: players)
            } else {
                ps.dodges += 1
                ps.score += dodgePoints
                anyDodge = true
                popup("+\(dodgePoints)", color: playerColor(slot), at: markers[slot].position)
            }
        }
        if anyBonus {
            SoundFX.shared.catchStar()
        }
        if anyHit {
            SoundFX.shared.hitCoal()
        } else if anyDodge && !anyBonus {
            SoundFX.shared.catchPresent()
        }
    }

    private func splat(slot: Int, players: [Pose?]) {
        var point = markers[slot].position
        if let pose = players[slot], let nose = pose[.nose] {
            point = CGPoint(x: (1 - nose.x) * size.width, y: (1 - nose.y) * size.height)
        }
        let splat = SKLabelNode(text: "💥")
        splat.fontSize = 220
        splat.verticalAlignmentMode = .center
        splat.position = point
        splat.zPosition = 50
        addChild(splat)
        splat.run(.sequence([
            .group([.scale(to: 1.3, duration: 0.15), .fadeOut(withDuration: 0.6)]),
            .removeFromParent(),
        ]))
        popup("-\(hitPenalty)", color: .red, at: markers[slot].position)
    }

    private func popup(_ text: String, color: SKColor, at point: CGPoint) {
        let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        label.text = text
        label.fontSize = 48
        label.fontColor = color
        label.position = CGPoint(x: point.x, y: point.y + 60)
        label.zPosition = 45
        addChild(label)
        label.run(.sequence([
            .group([.moveBy(x: 0, y: 70, duration: 0.6), .fadeOut(withDuration: 0.6)]),
            .removeFromParent(),
        ]))
    }

    // MARK: Results

    private func finish(at time: TimeInterval, players: Int) {
        state = .results(shownAt: time)
        timerLabel.text = ""
        SoundFX.shared.jingleBells()
        let a = playerStates[0], b = playerStates[1]
        if players >= 2 || (a.dodges > 0 && b.dodges > 0) {
            if a.score == b.score {
                messageLabel.text = "It's a tie! ❄️"
            } else {
                messageLabel.text = "Player \(a.score > b.score ? 1 : 2) wins! 🏆"
            }
            subMessageLabel.text = "P1 \(a.dodges) dodged · P2 \(b.dodges) dodged · Raise both hands to play again"
        } else {
            let p = a.dodges + a.hits >= b.dodges + b.hits ? a : b
            let total = max(p.dodges + p.hits, 1)
            let percent = p.dodges * 100 / total
            messageLabel.text = "\(p.score) points! ⛄️"
            subMessageLabel.text = "Dodged \(p.dodges) of \(total) (\(percent)%) · \(verdict(percent)) · Raise both hands to play again"
        }
    }

    private func verdict(_ percent: Int) -> String {
        switch percent {
        case ..<50: return "Covered in snow!"
        case ..<75: return "Slippery customer!"
        case ..<90: return "Nimble as an elf!"
        default: return "Untouchable!"
        }
    }

    // MARK: Drawing helpers

    private func updateScoreLabels(_ players: [Pose?]) {
        for slot in 0..<scoreLabels.count {
            let here = slot < players.count && players[slot] != nil
            let ps = playerStates[slot]
            scoreLabels[slot].text = here || ps.score > 0 ? "P\(slot + 1)  \(ps.score)" : ""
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

    private func markerHome(_ slot: Int) -> CGPoint {
        CGPoint(x: slot == 0 ? size.width * 0.25 : size.width * 0.75, y: 130)
    }

    private func aspectRatio() -> Double {
        guard let video = model?.videoSize, video.height > 0 else { return 16.0 / 9.0 }
        return Double(video.width / video.height)
    }

    private func playerColor(_ slot: Int) -> SKColor {
        slot == 0 ? .orange : .cyan
    }
}
