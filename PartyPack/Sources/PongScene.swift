import SpriteKit
import BodyKit

/// Body Pong: raise or lower your hand to move your paddle.
/// Player 1 (left of the room) has the left paddle. With only one player, the right paddle is the computer.
final class PongScene: SKScene {
    weak var model: GameModel?

    // MARK: Tuning

    private let winningScore = 7
    private let paddleSize = CGSize(width: 34, height: 240)
    private let paddleInset: CGFloat = 90
    private let ballRadius: CGFloat = 20
    private let serveSpeed: CGFloat = 900       // points per second
    private let speedUpPerHit: CGFloat = 1.06
    private let maxSpeed: CGFloat = 2400
    private let paddleFollow: CGFloat = 14      // higher = paddle follows the hand more tightly
    /// Hand height (torso lengths above the shoulder) mapped to the bottom and top of the court.
    private let handLow = -0.6     // about waist height
    private let handHigh = 0.6     // a little above your head

    // MARK: Nodes and state

    private var paddles: [SKShapeNode] = []
    private let ball = SKShapeNode(circleOfRadius: 20)
    private let scoreLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let messageLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let debugLabel = SKLabelNode(fontNamed: "Menlo")
    private var bones: [[SKShapeNode]] = []

    private var velocity = CGVector.zero
    private var scores = [0, 0]
    private var serveAt: TimeInterval = 0
    private var serveDirection: CGFloat = 1
    private var lastUpdate: TimeInterval = 0
    private var gameOverAt: TimeInterval?
    private var isSetUp = false

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .aspectFit
        backgroundColor = SKColor(white: 0.06, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        buildCourt()
        resetBall(towards: 1, at: 0)
    }

    // MARK: Setup

    private func buildCourt() {
        // Faint player skeletons behind the court.
        for slot in 0..<GameModel.playerCount {
            let color = slot == 0 ? SKColor.orange : SKColor.cyan
            var nodes: [SKShapeNode] = []
            for _ in Joint.bones {
                let node = SKShapeNode()
                node.strokeColor = color.withAlphaComponent(0.35)
                node.lineWidth = 14
                node.lineCap = .round
                node.zPosition = -10
                addChild(node)
                nodes.append(node)
            }
            bones.append(nodes)
        }

        // Centre line.
        let dash = SKShapeNode()
        let path = CGMutablePath()
        var y: CGFloat = 20
        while y < size.height {
            path.move(to: CGPoint(x: size.width / 2, y: y))
            path.addLine(to: CGPoint(x: size.width / 2, y: y + 30))
            y += 60
        }
        dash.path = path
        dash.strokeColor = SKColor(white: 1, alpha: 0.25)
        dash.lineWidth = 6
        addChild(dash)

        for slot in 0..<2 {
            let paddle = SKShapeNode(rectOf: paddleSize, cornerRadius: 10)
            paddle.fillColor = slot == 0 ? .orange : .cyan
            paddle.strokeColor = .clear
            paddle.position = CGPoint(x: slot == 0 ? paddleInset : size.width - paddleInset, y: size.height / 2)
            addChild(paddle)
            paddles.append(paddle)
        }

        ball.fillColor = .white
        ball.strokeColor = .clear
        addChild(ball)

        scoreLabel.fontSize = 120
        scoreLabel.position = CGPoint(x: size.width / 2, y: size.height - 150)
        scoreLabel.fontColor = SKColor(white: 1, alpha: 0.8)
        addChild(scoreLabel)

        messageLabel.fontSize = 56
        messageLabel.position = CGPoint(x: size.width / 2, y: size.height / 2 - 20)
        messageLabel.fontColor = .white
        messageLabel.zPosition = 10
        addChild(messageLabel)

        debugLabel.fontSize = 22
        debugLabel.horizontalAlignmentMode = .left
        debugLabel.position = CGPoint(x: 30, y: 24)
        debugLabel.fontColor = SKColor(white: 1, alpha: 0.5)
        addChild(debugLabel)

        updateScoreLabel()
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : CGFloat(min(currentTime - lastUpdate, 1.0 / 20.0))
        lastUpdate = currentTime

        let players = model?.players ?? Array(repeating: nil, count: GameModel.playerCount)
        drawSkeletons(players)
        if let model {
            debugLabel.text = "\(Int(model.fps)) fps · \(Int(model.latencyMs)) ms camera→pose"
        }

        let humans = players.compactMap { $0 }.count
        movePaddles(players: players, dt: dt)

        if let gameOverAt {
            // Leave the result up for a moment: hands are often raised when the last point is scored.
            if currentTime - gameOverAt > 3, players.contains(where: { $0.map(Self.bothHandsUp) ?? false }) {
                startNewGame(at: currentTime)
            }
            return
        }

        guard humans > 0 else {
            messageLabel.text = "Step in front of the camera to play"
            velocity = .zero
            serveAt = currentTime + 1.5
            return
        }

        if velocity == .zero {
            if currentTime < serveAt {
                messageLabel.text = humans == 1 ? "Raise or lower your hand to move · Player 2 can join any time" : ""
                return
            }
            messageLabel.text = ""
            serve()
        }

        moveBall(dt: dt, now: currentTime)
    }

    // MARK: Paddles

    /// 0 (bottom) … 1 (top) from the higher of the player's two hands.
    private func handHeight(_ pose: Pose) -> CGFloat? {
        let f = FeatureExtractor.compute(pose, calibration: nil)
        let raises = [f.leftArmRaise, f.rightArmRaise].compactMap { $0 }
        guard let raise = raises.max() else { return nil }
        let t = (raise - handLow) / (handHigh - handLow)
        return CGFloat(min(max(t, 0), 1))
    }

    private static func bothHandsUp(_ pose: Pose) -> Bool {
        let f = FeatureExtractor.compute(pose, calibration: nil)
        return (f.leftArmRaise ?? -1) > 0.3 && (f.rightArmRaise ?? -1) > 0.3
    }

    private func movePaddles(players: [Pose?], dt: CGFloat) {
        let halfHeight = paddleSize.height / 2
        for slot in 0..<2 {
            let paddle = paddles[slot]
            var targetY = paddle.position.y

            if let pose = players[slot], let h = handHeight(pose) {
                targetY = halfHeight + h * (size.height - paddleSize.height)
            } else if slot == 1 && players[0] != nil && players[1] == nil {
                // Computer opponent: follows the ball, a little lazily so it can be beaten.
                targetY = ball.position.y
                let maxStep = 650 * dt
                let step = max(min(targetY - paddle.position.y, maxStep), -maxStep)
                paddle.position.y = clampPaddle(paddle.position.y + step)
                continue
            }

            let follow = min(1, paddleFollow * dt)
            paddle.position.y = clampPaddle(paddle.position.y + (targetY - paddle.position.y) * follow)
        }
    }

    private func clampPaddle(_ y: CGFloat) -> CGFloat {
        let half = paddleSize.height / 2
        return min(max(y, half), size.height - half)
    }

    // MARK: Ball

    private func serve() {
        let angle = CGFloat.random(in: -0.35...0.35)
        velocity = CGVector(dx: cos(angle) * serveSpeed * serveDirection, dy: sin(angle) * serveSpeed)
    }

    private func resetBall(towards direction: CGFloat, at time: TimeInterval) {
        ball.position = CGPoint(x: size.width / 2, y: size.height / 2)
        velocity = .zero
        serveDirection = direction
        serveAt = time + 1.2
    }

    private func moveBall(dt: CGFloat, now: TimeInterval) {
        var p = ball.position
        p.x += velocity.dx * dt
        p.y += velocity.dy * dt

        // Top and bottom walls.
        if p.y - ballRadius < 0 {
            p.y = ballRadius
            velocity.dy = abs(velocity.dy)
        } else if p.y + ballRadius > size.height {
            p.y = size.height - ballRadius
            velocity.dy = -abs(velocity.dy)
        }

        // Paddles.
        for slot in 0..<2 {
            let paddle = paddles[slot]
            let movingTowards = slot == 0 ? velocity.dx < 0 : velocity.dx > 0
            guard movingTowards else { continue }
            let face = slot == 0 ? paddle.position.x + paddleSize.width / 2 : paddle.position.x - paddleSize.width / 2
            let reached = slot == 0 ? p.x - ballRadius <= face : p.x + ballRadius >= face
            let notPast = abs(p.x - paddle.position.x) < paddleSize.width / 2 + ballRadius * 2
            let offset = (p.y - paddle.position.y) / (paddleSize.height / 2 + ballRadius)
            if reached && notPast && abs(offset) <= 1 {
                let speed = min(hypot(velocity.dx, velocity.dy) * speedUpPerHit, maxSpeed)
                let angle = offset * (.pi / 3)    // up to 60° off the edge of the paddle
                let direction: CGFloat = slot == 0 ? 1 : -1
                velocity = CGVector(dx: cos(angle) * speed * direction, dy: sin(angle) * speed)
                p.x = slot == 0 ? face + ballRadius : face - ballRadius
                flash(paddle)
            }
        }

        ball.position = p

        // Scoring.
        if p.x < -ballRadius * 2 {
            point(for: 1, now: now)
        } else if p.x > size.width + ballRadius * 2 {
            point(for: 0, now: now)
        }
    }

    private func point(for slot: Int, now: TimeInterval) {
        scores[slot] += 1
        updateScoreLabel()
        if scores[slot] >= winningScore {
            gameOverAt = now
            velocity = .zero
            ball.position = CGPoint(x: size.width / 2, y: size.height / 2)
            let player2Human = (model?.players[1] ?? nil) != nil
            let winner = slot == 0 ? "Player 1" : (player2Human ? "Player 2" : "Computer")
            messageLabel.text = "\(winner) wins! Raise both hands to play again"
        } else {
            // Serve towards the player who just lost the point.
            resetBall(towards: slot == 0 ? 1 : -1, at: now)
        }
    }

    private func startNewGame(at time: TimeInterval) {
        scores = [0, 0]
        gameOverAt = nil
        updateScoreLabel()
        messageLabel.text = ""
        resetBall(towards: Bool.random() ? 1 : -1, at: time)
    }

    private func updateScoreLabel() {
        scoreLabel.text = "\(scores[0])   \(scores[1])"
    }

    private func flash(_ node: SKShapeNode) {
        node.removeAction(forKey: "flash")
        let up = SKAction.scaleX(to: 1.6, duration: 0.05)
        let down = SKAction.scaleX(to: 1.0, duration: 0.12)
        node.run(.sequence([up, down]), withKey: "flash")
    }

    // MARK: Skeletons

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
                path.move(to: screenPoint(a))
                path.addLine(to: screenPoint(b))
                nodes[index].path = path
            }
        }
    }

    /// Mirrored camera coordinates → scene coordinates (origin bottom-left).
    private func screenPoint(_ p: Pose.Point) -> CGPoint {
        CGPoint(x: (1 - p.x) * size.width, y: (1 - p.y) * size.height)
    }
}
