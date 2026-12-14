import SpriteKit

/// Shows the players, cut out of the camera image, standing inside a game scene.
/// Add it to a scene and call `refresh(from:)` every frame; it only uploads a new texture when the
/// camera has produced a new cut-out.
final class PlayerCutoutNode: SKNode {
    private let sprite = SKSpriteNode()
    private let shadow = SKSpriteNode()
    private var shownVersion = -1

    /// True while there's a cut-out to show (games can hide their stick figures then).
    private(set) var isShowing = false

    init(size: CGSize) {
        super.init()
        for node in [shadow, sprite] {
            node.size = size
            node.position = CGPoint(x: size.width / 2, y: size.height / 2)
            node.isHidden = true
            addChild(node)
        }
        // A soft drop shadow so people sit in the scene rather than looking pasted on.
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.35
        shadow.position.x += 14
        shadow.position.y -= 14
        shadow.zPosition = -1
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func refresh(from model: GameModel?) {
        guard let model, model.cutoutVersion != shownVersion else { return }
        shownVersion = model.cutoutVersion
        guard let image = model.cutout else {
            sprite.isHidden = true
            shadow.isHidden = true
            isShowing = false
            return
        }
        let texture = SKTexture(cgImage: image)
        sprite.texture = texture
        shadow.texture = texture
        sprite.isHidden = false
        shadow.isHidden = false
        isShowing = true
    }
}
