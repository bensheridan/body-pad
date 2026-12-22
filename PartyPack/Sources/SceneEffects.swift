import SpriteKit

/// Dark panel behind a scene's messages, so they can be read against busy scenery.
/// Call `fit` every frame; it hides itself when there's nothing to say.
final class MessagePanel: SKShapeNode {
    override init() {
        super.init()
        fillColor = SKColor(red: 0.04, green: 0.07, blue: 0.2, alpha: 0.72)
        strokeColor = .clear
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func fit(_ labels: SKLabelNode...) {
        let frames = labels.filter { !($0.text ?? "").isEmpty }.map(\.frame)
        isHidden = frames.isEmpty
        guard let first = frames.first else { return }
        let area = frames.dropFirst().reduce(first) { $0.union($1) }
        path = CGPath(roundedRect: area.insetBy(dx: -50, dy: -32), cornerWidth: 36, cornerHeight: 36, transform: nil)
    }
}

extension SKScene {
    /// A puff of snow. `scale` 1 is about 150 points across each way.
    func snowBurst(at point: CGPoint, scale: CGFloat, puffs: Int = 16) {
        for _ in 0..<puffs {
            let puff = SKSpriteNode(texture: Art.flake)
            puff.position = point
            puff.zPosition = 50
            puff.setScale(.random(in: 1.2...3.4) * scale)
            addChild(puff)
            let angle = CGFloat.random(in: 0...(2 * .pi)), distance = CGFloat.random(in: 40...150) * scale
            let fly = SKAction.moveBy(x: cos(angle) * distance, y: sin(angle) * distance - 30 * scale, duration: 0.55)
            fly.timingMode = .easeOut
            puff.run(.sequence([.group([fly, .fadeOut(withDuration: 0.55), .scale(by: 0.4, duration: 0.55)]), .removeFromParent()]))
        }
    }
}
