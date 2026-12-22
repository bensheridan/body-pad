import SpriteKit

/// Santa in his sleigh, pulled by Rudolph, flying to the right. Set `xScale` to -1 to fly left.
/// The origin is roughly the middle of the sleigh.
final class SleighNode: SKNode {
    private let deer = ReindeerNode(color: SKColor(red: 0.2, green: 0.6, blue: 0.35, alpha: 1))

    override init() {
        super.init()
        let sleigh = SKSpriteNode(texture: Self.picture, size: CGSize(width: 220, height: 187))
        sleigh.position = CGPoint(x: -45, y: 8)
        sleigh.zPosition = 0.5
        addChild(sleigh)

        deer.isRudolph = true
        deer.setScale(0.55)
        deer.position = CGPoint(x: 145, y: -62)
        addChild(deer)

        let reins = CGMutablePath()
        reins.move(to: CGPoint(x: 5, y: 8))
        reins.addQuadCurve(to: CGPoint(x: 178, y: 4), control: CGPoint(x: 90, y: -26))
        let line = SKShapeNode(path: reins)
        line.strokeColor = SKColor(red: 1, green: 0.8, blue: 0.25, alpha: 1)
        line.lineWidth = 4
        line.zPosition = 0.45
        addChild(line)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func animate(time: TimeInterval) {
        deer.animate(distance: CGFloat(time.truncatingRemainder(dividingBy: 2.6 * 100)) * 4, speed: 5, jump: nil, stumble: 0)
    }

    /// 260 × 220, y down.
    private static let picture = Art.texture(CGSize(width: 260, height: 220), scale: 2) { c in
        let red = SKColor(red: 0.86, green: 0.1, blue: 0.13, alpha: 1)
        let gold = SKColor(red: 1, green: 0.8, blue: 0.25, alpha: 1)

        // Sack of presents behind Santa.
        let sack = CGMutablePath()
        sack.move(to: CGPoint(x: 22, y: 140))
        sack.addCurve(to: CGPoint(x: 66, y: 50), control1: CGPoint(x: 4, y: 90), control2: CGPoint(x: 30, y: 54))
        sack.addCurve(to: CGPoint(x: 112, y: 140), control1: CGPoint(x: 106, y: 52), control2: CGPoint(x: 116, y: 100))
        sack.closeSubpath()
        Art.fill(c, sack, SKColor(red: 0.62, green: 0.42, blue: 0.25, alpha: 1))
        Art.line(c, sack, Art.ink, 5)
        for (x, y, color) in [(CGFloat(36), CGFloat(34), SKColor(red: 0.25, green: 0.65, blue: 0.95, alpha: 1)), (66, 26, SKColor(red: 0.3, green: 0.75, blue: 0.4, alpha: 1))] {
            let gift = CGRect(x: x, y: y, width: 32, height: 32)
            c.setFillColor(color.cgColor)
            c.fill(gift)
            c.setFillColor(gold.cgColor)
            c.fill(CGRect(x: x + 12, y: y, width: 8, height: 32))
            Art.line(c, CGPath(rect: gift, transform: nil), Art.ink, 4)
        }

        // Santa: coat, beard, face, hat.
        let coat = CGPath(roundedRect: CGRect(x: 104, y: 86, width: 84, height: 80), cornerWidth: 34, cornerHeight: 34, transform: nil)
        Art.fill(c, coat, red)
        Art.line(c, coat, Art.ink, 5)
        let arm = CGMutablePath()
        arm.move(to: CGPoint(x: 156, y: 112))
        arm.addLine(to: CGPoint(x: 190, y: 116))
        Art.line(c, arm, Art.ink, 28, cap: .round)
        Art.line(c, arm, red, 20, cap: .round)
        let glove = CGPath(ellipseIn: CGRect(x: 184, y: 104, width: 24, height: 24), transform: nil)
        Art.fill(c, glove, .white)
        Art.line(c, glove, Art.ink, 4)

        let face = CGPath(ellipseIn: CGRect(x: 118, y: 38, width: 58, height: 56), transform: nil)
        Art.fill(c, face, SKColor(red: 0.95, green: 0.75, blue: 0.62, alpha: 1))
        Art.line(c, face, Art.ink, 5)
        let beard = CGMutablePath()
        beard.move(to: CGPoint(x: 116, y: 66))
        beard.addCurve(to: CGPoint(x: 150, y: 116), control1: CGPoint(x: 112, y: 100), control2: CGPoint(x: 128, y: 116))
        beard.addCurve(to: CGPoint(x: 180, y: 70), control1: CGPoint(x: 172, y: 116), control2: CGPoint(x: 184, y: 94))
        beard.addQuadCurve(to: CGPoint(x: 154, y: 76), control: CGPoint(x: 168, y: 84))
        beard.addQuadCurve(to: CGPoint(x: 116, y: 66), control: CGPoint(x: 130, y: 86))
        Art.fill(c, beard, .white)
        Art.line(c, beard, Art.ink, 4)
        c.setFillColor(Art.ink.cgColor)
        c.fillEllipse(in: CGRect(x: 144, y: 57, width: 7, height: 10))
        c.fillEllipse(in: CGRect(x: 163, y: 57, width: 7, height: 10))
        c.setFillColor(SKColor(red: 0.9, green: 0.45, blue: 0.4, alpha: 1).cgColor)
        c.fillEllipse(in: CGRect(x: 153, y: 66, width: 13, height: 12))

        let hat = CGMutablePath()
        hat.move(to: CGPoint(x: 118, y: 50))
        hat.addQuadCurve(to: CGPoint(x: 92, y: 26), control: CGPoint(x: 126, y: 2))
        hat.addQuadCurve(to: CGPoint(x: 176, y: 48), control: CGPoint(x: 164, y: -10))
        hat.closeSubpath()
        Art.fill(c, hat, red)
        Art.line(c, hat, Art.ink, 5)
        for shape in [CGPath(roundedRect: CGRect(x: 110, y: 40, width: 72, height: 16), cornerWidth: 8, cornerHeight: 8, transform: nil),
                      CGPath(ellipseIn: CGRect(x: 80, y: 18, width: 22, height: 22), transform: nil)] {
            Art.fill(c, shape, .white)
            Art.line(c, shape, Art.ink, 4)
        }

        // Sleigh body with a curled front, on gold runners.
        let runners = CGMutablePath()
        runners.move(to: CGPoint(x: 18, y: 208))
        runners.addLine(to: CGPoint(x: 206, y: 208))
        runners.addCurve(to: CGPoint(x: 236, y: 176), control1: CGPoint(x: 246, y: 208), control2: CGPoint(x: 252, y: 178))
        for x in [CGFloat(64), 172] {
            runners.move(to: CGPoint(x: x, y: 184))
            runners.addLine(to: CGPoint(x: x, y: 208))
        }
        Art.line(c, runners, Art.ink, 15, cap: .round)
        Art.line(c, runners, gold, 8, cap: .round)
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 8, y: 98))
        body.addQuadCurve(to: CGPoint(x: 112, y: 136), control: CGPoint(x: 40, y: 134))
        body.addLine(to: CGPoint(x: 188, y: 136))
        body.addCurve(to: CGPoint(x: 236, y: 104), control1: CGPoint(x: 210, y: 134), control2: CGPoint(x: 206, y: 100))
        body.addCurve(to: CGPoint(x: 196, y: 190), control1: CGPoint(x: 256, y: 120), control2: CGPoint(x: 236, y: 190))
        body.addLine(to: CGPoint(x: 52, y: 190))
        body.addQuadCurve(to: CGPoint(x: 8, y: 98), control: CGPoint(x: 14, y: 186))
        Art.fill(c, body, SKColor(red: 0.72, green: 0.07, blue: 0.12, alpha: 1))
        Art.line(c, body, Art.ink, 6)
        let trim = CGMutablePath()
        trim.move(to: CGPoint(x: 26, y: 126))
        trim.addQuadCurve(to: CGPoint(x: 112, y: 150), control: CGPoint(x: 54, y: 150))
        trim.addLine(to: CGPoint(x: 192, y: 150))
        trim.addQuadCurve(to: CGPoint(x: 228, y: 122), control: CGPoint(x: 220, y: 148))
        Art.line(c, trim, gold, 6, cap: .round)
    }
}
