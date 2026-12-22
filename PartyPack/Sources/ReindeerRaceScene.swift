import SpriteKit
import BodyKit

/// Reindeer Race: run on the spot to gallop, jump to clear the chimneys.
/// Two rooftops (`RooftopLane`), one per player. Playing alone, you race Rudolph (the computer) in the other lane.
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

    private var lanes: [RooftopLane] = []
    private lazy var progressBar = RaceProgressBar(length: 900, colors: [playerColor(0), playerColor(1)],
                                                   chimneys: chimneys.map { $0 / raceLength })
    private let messagePanel = MessagePanel()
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
        for lane in 0..<2 {
            let node = RooftopLane(width: size.width, color: playerColor(lane), chimneys: chimneys, raceLength: raceLength)
            node.position.y = lane == 0 ? RooftopLane.height + 20 : 0
            node.zPosition = lane == 0 ? 0 : -0.5
            addChild(node)
            lanes.append(node)
        }
        progressBar.position = CGPoint(x: size.width / 2 - 450, y: size.height - 100)
        progressBar.zPosition = 10
        addChild(progressBar)

        timerLabel.fontSize = 48
        timerLabel.fontColor = .white
        timerLabel.position = CGPoint(x: size.width / 2, y: size.height - 62)
        timerLabel.zPosition = 10
        addChild(timerLabel)

        messageLabel.fontSize = 96
        messageLabel.fontColor = .white
        // To the right of the reindeer, so the winner can be seen.
        messageLabel.position = CGPoint(x: 1270, y: 490)
        messageLabel.zPosition = 20
        messagePanel.zPosition = 19
        addChild(messagePanel)
        addChild(messageLabel)

        subMessageLabel.fontSize = 34
        subMessageLabel.fontColor = SKColor(white: 1, alpha: 0.85)
        subMessageLabel.position = CGPoint(x: 1270, y: 425)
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
                resetRunners()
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
                resetRunners()    // everyone wandered off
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
        messagePanel.fit(messageLabel, subMessageLabel)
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
                snowBurst(at: lanes[lane].knockDown(index), scale: 1)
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

    private func resetRunners() {
        runners.forEach { $0.reset() }
        lanes.forEach { $0.reset() }
    }

    private func drawRunner(_ lane: Int, time: TimeInterval, present: Bool) {
        let runner = runners[lane]
        let active = present || runner.isComputer

        let text: String
        if case .racing = state, !active, runner.finishedAt == nil {
            text = "Player \(lane + 1), come back!"
        } else if !active {
            text = lane == 1 ? "Player 2 can join – stand on the right" : "Player 1 – stand on the left"
        } else if let finished = runner.finishedAt {
            text = String(format: "🏁 %.1f s", finished)
        } else {
            text = String(format: "%.0f m to go  ·  %.1f m/s", raceLength - runner.distance, runner.speed)
        }

        lanes[lane].deer.isRudolph = runner.isComputer
        // Stand still once the race is over for this runner.
        let running = runner.finishedAt == nil
        lanes[lane].show(distance: runner.distance, speed: running ? runner.speed : 0,
                         jump: time < runner.jumpUntil ? CGFloat(1 - (runner.jumpUntil - time) / jumpDuration) : nil,
                         stumbling: time < runner.stumbleUntil, time: time, active: active,
                         name: !running ? "" : (runner.isComputer ? "Rudolph" : "P\(lane + 1)"), info: text)
        progressBar.show(lane, fraction: runner.distance / raceLength, active: active)
    }

    // MARK: Helpers

    private func playerColor(_ lane: Int) -> SKColor {
        lane == 0 ? .orange : .cyan
    }
}
