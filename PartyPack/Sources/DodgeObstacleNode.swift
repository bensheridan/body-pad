import SpriteKit

/// How a Snowball Dodge obstacle looks. Drawn at the size it has when it reaches the players; the scene
/// scales it down in the distance. The cue (arrow or words) shrinks less, so it can be read early.
final class DodgeObstacleNode: SKNode {
    enum Look {
        case ice(arrowRight: Bool)
        case snowball
        case log(leftLeg: Bool)
        case present
        case garland(groundBelow: CGFloat, thickness: CGFloat)
    }

    /// Smallest size the cue is ever shown at.
    private static let smallestCue: CGFloat = 0.65
    private static let colors: [SKColor] = [.orange, .cyan]
    private static let snowballs = colors.map(Art.snowball)
    private static let iceBlocks = colors.map(Art.iceBlock)
    private static let logs = colors.map(Art.log)
    private static let presents = colors.map(Art.present)

    /// Draws every picture up front, so nothing stutters mid-game.
    static func preload(completion: @escaping () -> Void = {}) {
        SKTexture.preload(snowballs + iceBlocks + logs + presents + [Art.garland, Art.shadow], withCompletionHandler: completion)
    }

    private let cue = SKNode()

    init(_ look: Look, slot: Int, size: CGSize) {
        super.init()
        cue.zPosition = 0.2
        addChild(cue)
        let color = Self.colors[slot]
        switch look {
        case .ice(let right):
            addSprite(Self.iceBlocks[slot], size)
            addArrow(right: right, length: size.height * 0.62)
        case .snowball:
            // Drawn bigger than the hit circle, which only has to catch the middle of the head.
            let ball = addSprite(Self.snowballs[slot], CGSize(width: size.width * 1.5, height: size.height * 1.5))
            ball.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 1.6)))
        case .log(let left):
            addSprite(Self.logs[slot], size)
            addSign(left ? "🦵 LEFT" : "RIGHT 🦵", fontSize: 40, color: color, y: size.height * 0.5 + 34)
        case .present:
            let gift = addSprite(Self.presents[slot], CGSize(width: size.width * 1.6, height: size.height * 1.6))
            gift.run(.repeatForever(.sequence([.rotate(toAngle: 0.12, duration: 0.35), .rotate(toAngle: -0.12, duration: 0.35)])))
        case .garland(let groundBelow, let thickness):
            // Everything above the garland is in the way too, so it's filled with a faint curtain.
            let curtain = SKSpriteNode(color: SKColor(red: 0.1, green: 0.5, blue: 0.25, alpha: 1), size: size)
            curtain.alpha = 0.4
            addChild(curtain)
            let strip = addSprite(Art.garland, CGSize(width: size.width, height: thickness))
            strip.position.y = -size.height / 2 + thickness / 2
            strip.zPosition = 0.1
            for side in [CGFloat(-1), 1] {
                let post = SKShapeNode(rect: CGRect(x: -16, y: -groundBelow, width: 32, height: groundBelow + size.height), cornerRadius: 8)
                post.fillColor = SKColor(red: 0.86, green: 0.1, blue: 0.13, alpha: 1)
                post.strokeColor = .white
                post.lineWidth = 6
                post.position = CGPoint(x: side * (size.width / 2 - 20), y: -size.height / 2)
                post.zPosition = 0.05
                addChild(post)
            }
            addSign("⬇️ SQUAT ⬇️", fontSize: 60, color: .white, y: -size.height / 2 + thickness + 50)
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(scale: CGFloat) {
        setScale(scale)
        cue.setScale(max(1, Self.smallestCue / scale))
    }

    @discardableResult
    private func addSprite(_ texture: SKTexture, _ size: CGSize) -> SKSpriteNode {
        let sprite = SKSpriteNode(texture: texture, size: size)
        addChild(sprite)
        return sprite
    }

    private func addArrow(right: Bool, length: CGFloat) {
        let l = length / 2, d: CGFloat = right ? 1 : -1
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: -l * d, y: l * 0.28), CGPoint(x: 0, y: l * 0.28), CGPoint(x: 0, y: l * 0.75), CGPoint(x: l * d, y: 0),
                                CGPoint(x: 0, y: -l * 0.75), CGPoint(x: 0, y: -l * 0.28), CGPoint(x: -l * d, y: -l * 0.28)])
        path.closeSubpath()
        let arrow = SKShapeNode(path: path)
        arrow.fillColor = SKColor(red: 1, green: 0.85, blue: 0.2, alpha: 1)
        arrow.strokeColor = Art.ink
        arrow.lineWidth = 7
        arrow.lineJoin = .round
        cue.addChild(arrow)
    }

    private func addSign(_ text: String, fontSize: CGFloat, color: SKColor, y: CGFloat) {
        let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        label.text = text
        label.fontSize = fontSize
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.zPosition = 0.05
        let board = SKShapeNode(rectOf: CGSize(width: label.frame.width + fontSize, height: fontSize * 1.5), cornerRadius: fontSize * 0.4)
        board.fillColor = Art.ink
        board.strokeColor = color
        board.lineWidth = 6
        cue.position.y = y
        cue.addChild(board)
        cue.addChild(label)
    }
}
