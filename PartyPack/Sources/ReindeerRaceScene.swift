import SpriteKit
import BodyKit

/// Reindeer Race: run on the spot to gallop, jump to clear the chimneys.
/// Two lanes, one per player. Playing alone, you race Rudolph (the computer) in the other lane.
final class ReindeerRaceScene: SKScene {
    weak var model: GameModel?

    // MARK: Tuning

    private let raceLength: CGFloat = 120               // metres
    private let chimneys: [CGFloat] = [22, 45, 66, 85, 103]   // metres from the start
    private let speedPerStepRate: CGFloat = 2.6         // m/s for each step per second
    private let maxSpeed: CGFloat = 11
    private let acceleration: CGFloat = 6               // how quickly speed follows your stepping (1/s)
    private let jumpThreshold = 0.12                    // hip rise in torso lengths
    private let jumpDuration: TimeInterval = 0.75
    private let stumbleDuration: TimeInterval = 1.0
    private let rudolphSpeed: CGFloat = 6.2
    private let chimneyHalfWidth: CGFloat = 1.6         // metres either side that count as a hit

    // MARK: Layout

    private let trackStartX: CGFloat = 220
    private let trackEndX: CGFloat = 1700
    private let laneY: [CGFloat] = [610, 250]

    // MARK: Runner state

    private final class Runner {
        let steps = StepDetector()
        var distance: CGFloat = 0
        var speed: CGFloat = 0
        var jumpUntil: TimeInterval = 0
        var stumbleUntil: TimeInterval = 0
        var finishedAt: TimeInterval?
        var hipBaseline: Double?
        var clearedChimneys: Set<Int> = []
        var isComputer = false

        func reset() {
            steps.reset()
            distance = 0
            speed = 0
            jumpUntil = 0
            stumbleUntil = 0
            finishedAt = nil
            hipBaseline = nil
            clearedChimneys = []
        }
    }

    private enum State: Equatable {
        case waiting
        case countdown(endsAt: TimeInterval)
        case racing(startedAt: TimeInterval)
        case results(shownAt: TimeInterval)
    }

    private var state: State = .waiting
    private let runners = [Runner(), Runner()]
    private var lastUpdate: TimeInterval = 0
    private var lastBeep = 0
    private var firstFinishAt: TimeInterval?
    private var lineup = Lineup()
    private var isSetUp = false

    // MARK: Nodes

    private var reindeer: [SKLabelNode] = []
    private var tags: [SKLabelNode] = []
    private var speedLabels: [SKLabelNode] = []
    private var chimneyNodes: [[SKNode]] = []
    private let messageLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let subMessageLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let timerLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .aspectFit
        backgroundColor = SKColor(red: 0.05, green: 0.08, blue: 0.2, alpha: 1)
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
        // Stars in the night sky.
        for _ in 0..<60 {
            let star = SKShapeNode(circleOfRadius: CGFloat.random(in: 1.5...3.5))
            star.fillColor = SKColor(white: 1, alpha: CGFloat.random(in: 0.3...0.9))
            star.strokeColor = .clear
            star.position = CGPoint(x: CGFloat.random(in: 0...size.width), y: CGFloat.random(in: 820...size.height))
            star.zPosition = -20
            addChild(star)
        }
        let moon = emoji("🌙", size: 110)
        moon.position = CGPoint(x: size.width - 160, y: size.height - 120)
        moon.zPosition = -19
        addChild(moon)

        for lane in 0..<2 {
            let y = laneY[lane]

            // Snowy ground for the lane.
            let ground = SKShapeNode(rect: CGRect(x: 0, y: y - 120, width: size.width, height: 70))
            ground.fillColor = SKColor(white: 0.93, alpha: 1)
            ground.strokeColor = .clear
            ground.zPosition = -10
            addChild(ground)

            // Start and finish.
            let start = SKShapeNode(rect: CGRect(x: trackStartX - 3, y: y - 120, width: 6, height: 200))
            start.fillColor = SKColor(white: 1, alpha: 0.5)
            start.strokeColor = .clear
            addChild(start)
            let finish = emoji("🏁", size: 90)
            finish.position = CGPoint(x: trackEndX + 50, y: y - 10)
            addChild(finish)

            // Chimneys: red brick with a snow cap.
            var nodes: [SKNode] = []
            for metres in chimneys {
                let x = screenX(for: metres)
                let chimney = SKNode()
                chimney.position = CGPoint(x: x, y: y - 50)
                let brick = SKShapeNode(rect: CGRect(x: -28, y: 0, width: 56, height: 80), cornerRadius: 4)
                brick.fillColor = SKColor(red: 0.7, green: 0.15, blue: 0.12, alpha: 1)
                brick.strokeColor = SKColor(red: 0.45, green: 0.08, blue: 0.06, alpha: 1)
                brick.lineWidth = 3
                chimney.addChild(brick)
                let cap = SKShapeNode(rect: CGRect(x: -36, y: 72, width: 72, height: 18), cornerRadius: 9)
                cap.fillColor = .white
                cap.strokeColor = .clear
                chimney.addChild(cap)
                chimney.zPosition = 1
                addChild(chimney)
                nodes.append(chimney)
            }
            chimneyNodes.append(nodes)

            // The reindeer.
            let deer = emoji("🦌", size: 120)
            deer.xScale = -1   // Apple's reindeer faces left; flip it to run towards the finish
            deer.position = CGPoint(x: trackStartX, y: y)
            deer.zPosition = 5
            addChild(deer)
            reindeer.append(deer)

            let tag = SKLabelNode(fontNamed: "AvenirNext-Heavy")
            tag.fontSize = 34
            tag.fontColor = playerColor(lane)
            tag.position = CGPoint(x: 0, y: 75)
            tag.zPosition = 6
            addChild(tag)
            tags.append(tag)

            let speedLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
            speedLabel.fontSize = 30
            speedLabel.fontColor = playerColor(lane)
            speedLabel.horizontalAlignmentMode = .left
            speedLabel.position = CGPoint(x: 40, y: y + 110)
            addChild(speedLabel)
            speedLabels.append(speedLabel)
        }

        timerLabel.fontSize = 64
        timerLabel.fontColor = .white
        timerLabel.position = CGPoint(x: size.width / 2, y: size.height - 120)
        timerLabel.zPosition = 10
        addChild(timerLabel)

        messageLabel.fontSize = 96
        messageLabel.fontColor = .white
        messageLabel.position = CGPoint(x: size.width / 2, y: 880)
        messageLabel.zPosition = 20
        addChild(messageLabel)

        subMessageLabel.fontSize = 42
        subMessageLabel.fontColor = SKColor(white: 1, alpha: 0.85)
        subMessageLabel.position = CGPoint(x: size.width / 2, y: 820)
        subMessageLabel.zPosition = 20
        addChild(subMessageLabel)
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : CGFloat(min(currentTime - lastUpdate, 1.0 / 20.0))
        lastUpdate = currentTime

        let players = model?.players ?? Array(repeating: nil, count: GameModel.playerCount)
        let present = players.compactMap { $0 }.count

        lineup.see(Set(players.indices.filter { players[$0] != nil }), at: currentTime)

        // Rudolph takes the empty lane when only one player is here. Fixed once the race starts.
        switch state {
        case .waiting, .countdown:
            for lane in 0..<2 { runners[lane].isComputer = players[lane] == nil && players[1 - lane] != nil }
        case .racing, .results:
            break
        }

        switch state {
        case .waiting:
            timerLabel.text = ""
            messageLabel.text = "Reindeer Race 🦌"
            subMessageLabel.text = present == 0
                ? "Step in front of the camera to play"
                : "Run on the spot to gallop · jump the chimneys · raise both hands to start"
            if players.contains(where: { $0.map(GameModel.bothHandsUp) ?? false }) {
                runners.forEach { $0.reset() }
                firstFinishAt = nil
                lastBeep = 0
                state = .countdown(endsAt: currentTime + 3)
            }

        case .countdown(let endsAt):
            let remaining = Int(ceil(endsAt - currentTime))
            if remaining > 0 {
                messageLabel.text = "\(remaining)"
                subMessageLabel.text = "On your marks…"
                if remaining != lastBeep {
                    lastBeep = remaining
                    SoundFX.shared.countdown()
                }
            } else {
                lineup.lock(at: currentTime)
                guard !lineup.slots.isEmpty else {
                    state = .waiting
                    break
                }
                for lane in 0..<2 { runners[lane].isComputer = !lineup.slots.contains(lane) }
                messageLabel.text = "GO!"
                subMessageLabel.text = ""
                SoundFX.shared.go()
                state = .racing(startedAt: currentTime)
                messageLabel.run(.sequence([.wait(forDuration: 0.8), .run { [weak self] in
                    if case .racing = self?.state { self?.messageLabel.text = "" }
                }]))
            }

        case .racing(let startedAt):
            let elapsed = currentTime - startedAt
            timerLabel.text = String(format: "%.1f s", elapsed)
            for lane in 0..<2 {
                let runner = runners[lane]
                if runner.isComputer {
                    driveComputer(runner, dt: dt, time: currentTime, lane: lane)
                } else {
                    drive(runner, pose: players[lane], dt: dt, time: currentTime, lane: lane)
                }
                checkFinish(runner, lane: lane, elapsed: elapsed, time: currentTime)
            }

            let allDone = runners.allSatisfy { $0.finishedAt != nil }
            let timedOut = firstFinishAt.map { currentTime - $0 > 10 } ?? false
            if allDone || timedOut {
                showResults(at: currentTime, startedAt: startedAt)
            } else if firstFinishAt == nil, lineup.everyoneGone(at: currentTime, grace: 4) {
                runners.forEach { $0.reset() }    // everyone wandered off
                state = .waiting
            }

        case .results(let shownAt):
            if currentTime - shownAt > 3, players.contains(where: { $0.map(GameModel.bothHandsUp) ?? false }) {
                state = .waiting
            }
        }

        for lane in 0..<2 {
            drawRunner(lane, time: currentTime, present: players[lane] != nil)
        }
    }

    // MARK: Running and jumping

    private func drive(_ runner: Runner, pose: Pose?, dt: CGFloat, time: TimeInterval, lane: Int) {
        guard runner.finishedAt == nil else { return }
        var targetSpeed: CGFloat = 0

        if let pose {
            let f = FeatureExtractor.compute(pose, calibration: nil)
            let step = runner.steps.update(legLift: f.legLift, time: time)
            if step.walking {
                targetSpeed = min(CGFloat(step.stepRate) * speedPerStepRate, maxSpeed)
            }
            if detectJump(runner, pose: pose), time >= runner.jumpUntil, time >= runner.stumbleUntil {
                runner.jumpUntil = time + jumpDuration
            }
        }

        if time < runner.stumbleUntil { targetSpeed = 0 }
        runner.speed += (targetSpeed - runner.speed) * min(1, acceleration * dt)
        advance(runner, dt: dt, time: time, lane: lane)
    }

    /// Rudolph runs at a steady pace and jumps every chimney perfectly.
    private func driveComputer(_ runner: Runner, dt: CGFloat, time: TimeInterval, lane: Int) {
        guard runner.finishedAt == nil else { return }
        runner.speed += (rudolphSpeed - runner.speed) * min(1, 3 * dt)
        let jumpLead = runner.speed * CGFloat(jumpDuration) / 2
        if time >= runner.jumpUntil,
           chimneys.contains(where: { $0 - runner.distance > 0 && $0 - runner.distance < jumpLead }) {
            runner.jumpUntil = time + jumpDuration
        }
        advance(runner, dt: dt, time: time, lane: lane)
    }

    private func advance(_ runner: Runner, dt: CGFloat, time: TimeInterval, lane: Int) {
        let previous = runner.distance
        runner.distance = min(runner.distance + runner.speed * dt, raceLength)

        // Did we reach a chimney on the ground?
        for (index, metres) in chimneys.enumerated() where !runner.clearedChimneys.contains(index) {
            guard previous < metres + chimneyHalfWidth, runner.distance >= metres - chimneyHalfWidth else { continue }
            if time < runner.jumpUntil {
                if runner.distance > metres {
                    runner.clearedChimneys.insert(index)
                    if !runner.isComputer { SoundFX.shared.catchPresent() }
                }
            } else {
                // Crash: stop just before it, stumble, then the chimney counts as passed.
                runner.clearedChimneys.insert(index)
                runner.distance = metres - chimneyHalfWidth
                runner.speed = 0
                runner.stumbleUntil = time + stumbleDuration
                SoundFX.shared.hitCoal()
                puff(at: CGPoint(x: screenX(for: metres), y: laneY[lane]))
                break
            }
        }
    }

    /// A jump is the hips rising quickly above where they've been sitting.
    private func detectJump(_ runner: Runner, pose: Pose) -> Bool {
        guard let ls = pose[.leftShoulder], let rs = pose[.rightShoulder],
              let lh = pose[.leftHip], let rh = pose[.rightHip] else { return false }
        let hipY = (lh.y + rh.y) / 2
        let shoulderY = (ls.y + rs.y) / 2
        let torso = abs(hipY - shoulderY)
        guard torso > 0.02 else { return false }

        let baseline = runner.hipBaseline ?? hipY
        let rise = (baseline - hipY) / torso    // image y grows downward
        // Follow slow drift (stepping closer, crouching) but not the jump itself.
        if rise < jumpThreshold / 2 {
            runner.hipBaseline = baseline + (hipY - baseline) * 0.08
        }
        return rise > jumpThreshold
    }

    private func checkFinish(_ runner: Runner, lane: Int, elapsed: TimeInterval, time: TimeInterval) {
        guard runner.finishedAt == nil, runner.distance >= raceLength else { return }
        runner.finishedAt = elapsed
        if firstFinishAt == nil {
            firstFinishAt = time
            SoundFX.shared.jingleBells()
        }
    }

    // MARK: Results

    private func showResults(at time: TimeInterval, startedAt: TimeInterval) {
        state = .results(shownAt: time)
        let names = (0..<2).map { lane -> String in
            runners[lane].isComputer ? "Rudolph" : "Player \(lane + 1)"
        }
        let finishers = (0..<2)
            .compactMap { lane in runners[lane].finishedAt.map { (lane: lane, time: $0) } }
            .sorted { $0.time < $1.time }

        if let winner = finishers.first {
            let name = names[winner.lane]
            messageLabel.text = name == "Rudolph" ? "Rudolph wins! 🔴" : "\(name) wins! 🏆"
            let times = finishers.map { "\(names[$0.lane]) \(String(format: "%.1f", $0.time)) s" }
            subMessageLabel.text = times.joined(separator: "  ·  ") + "  ·  Raise both hands to race again"
        } else {
            messageLabel.text = "Out of puff! 🥵"
            subMessageLabel.text = "Raise both hands to race again"
        }
    }

    // MARK: Drawing

    private func drawRunner(_ lane: Int, time: TimeInterval, present: Bool) {
        let runner = runners[lane]
        let deer = reindeer[lane]
        let active = present || runner.isComputer
        deer.alpha = active ? 1 : 0.25

        var y = laneY[lane]
        if time < runner.jumpUntil {
            let t = 1 - (runner.jumpUntil - time) / jumpDuration   // 0…1 through the jump
            y += CGFloat(sin(t * .pi)) * 160
        } else if runner.speed > 0.5 {
            y += abs(CGFloat(sin(time * Double(runner.speed) * 1.6))) * 14   // galloping bob
        }
        deer.position = CGPoint(x: screenX(for: runner.distance), y: y)
        deer.zRotation = time < runner.stumbleUntil ? CGFloat(sin(time * 30)) * 0.25 : 0

        let tag = tags[lane]
        tag.text = runner.isComputer ? "Rudolph 🔴" : "P\(lane + 1)"
        tag.position = CGPoint(x: deer.position.x, y: y + 80)
        tag.alpha = active ? 1 : 0.3

        let label = speedLabels[lane]
        if case .racing = state, !active, runner.finishedAt == nil {
            label.text = "Player \(lane + 1), come back!"
        } else if !active {
            label.text = lane == 1 ? "Player 2 can join – stand on the right" : "Player 1 – stand on the left"
        } else if let finished = runner.finishedAt {
            label.text = String(format: "🏁 %.1f s", finished)
        } else {
            label.text = String(format: "%.0f m to go  ·  %.1f m/s", raceLength - runner.distance, runner.speed)
        }
    }

    private func puff(at point: CGPoint) {
        for _ in 0..<10 {
            let flake = SKShapeNode(circleOfRadius: CGFloat.random(in: 6...14))
            flake.fillColor = .white
            flake.strokeColor = .clear
            flake.position = point
            flake.zPosition = 8
            addChild(flake)
            let move = SKAction.moveBy(x: CGFloat.random(in: -90...90), y: CGFloat.random(in: 20...140), duration: 0.5)
            flake.run(.sequence([.group([move, .fadeOut(withDuration: 0.5)]), .removeFromParent()]))
        }
    }

    // MARK: Helpers

    private func screenX(for metres: CGFloat) -> CGFloat {
        trackStartX + (trackEndX - trackStartX) * (metres / raceLength)
    }

    private func playerColor(_ lane: Int) -> SKColor {
        lane == 0 ? .orange : .cyan
    }

    private func emoji(_ text: String, size: CGFloat) -> SKLabelNode {
        let node = SKLabelNode(text: text)
        node.fontSize = size
        node.verticalAlignmentMode = .center
        node.horizontalAlignmentMode = .center
        return node
    }
}
