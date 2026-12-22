import SpriteKit

/// Body Pong's setting: a frozen lake at night with northern lights, cabins and a string of Christmas lights.
/// Purely scenery, between z positions -40 and -20, behind the players.
final class IcyCourt: SKNode {
    private let horizon: CGFloat = 430
    /// In the gap between the two players, where they can be seen.
    private let cabins: [CGFloat] = [770, 1130]

    init(size: CGSize) {
        super.init()
        let backdrop = SKSpriteNode(texture: SKTexture(image: drawBackdrop(size)), size: size)
        backdrop.anchorPoint = .zero
        backdrop.zPosition = -40
        addChild(backdrop)

        // Pines along the far shore.
        for x in stride(from: CGFloat(30), through: size.width, by: 118) where cabins.allSatisfy({ abs(x - $0) > 95 }) {
            let height = CGFloat.random(in: 130...230)
            let pine = SKSpriteNode(texture: Art.pine, size: CGSize(width: height * 0.6, height: height))
            pine.anchorPoint = CGPoint(x: 0.5, y: 0)
            pine.position = CGPoint(x: x + .random(in: -25...25), y: horizon - 4)
            pine.zPosition = -38
            addChild(pine)
        }
        addLights(size)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func drawBackdrop(_ size: CGSize) -> UIImage {
        Art.image(size, scale: 1) { c in
            // Drawn with y downward.
            let shore = size.height - self.horizon
            Art.gradient(c, CGRect(x: 0, y: 0, width: size.width, height: shore + 2),
                         [SKColor(red: 0.02, green: 0.05, blue: 0.13, alpha: 1), SKColor(red: 0.06, green: 0.22, blue: 0.33, alpha: 1)])
            for _ in 0..<80 {
                let r = CGFloat.random(in: 1...2.4)
                c.setFillColor(SKColor(white: 1, alpha: .random(in: 0.3...0.8)).cgColor)
                c.fillEllipse(in: CGRect(x: .random(in: 0...size.width), y: .random(in: 0...(shore * 0.7)), width: r * 2, height: r * 2))
            }
            // Northern lights: soft vertical rays along a wave.
            for (base, color) in [(CGFloat(250), SKColor(red: 0.2, green: 0.95, blue: 0.65, alpha: 1)),
                                  (350, SKColor(red: 0.35, green: 0.55, blue: 1, alpha: 1))] {
                for x in stride(from: CGFloat(0), through: size.width, by: 6) {
                    let wave = sin(x / 260 + base) * 60 + sin(x / 97) * 18
                    let strength = 0.13 + 0.07 * sin(x / 41 + base)
                    let height = 170 + 50 * sin(x / 73)
                    Art.gradient(c, CGRect(x: x, y: base + wave - height, width: 6, height: height),
                                 [color.withAlphaComponent(0), color.withAlphaComponent(strength)])
                    Art.gradient(c, CGRect(x: x, y: base + wave, width: 6, height: 40),
                                 [color.withAlphaComponent(strength), color.withAlphaComponent(0)])
                }
            }
            // Cabins with lit windows.
            for x in self.cabins {
                Art.fill(c, CGPath(rect: CGRect(x: x - 60, y: shore - 72, width: 120, height: 76), transform: nil),
                         SKColor(red: 0.27, green: 0.17, blue: 0.16, alpha: 1))
                let roof = CGMutablePath()
                roof.addLines(between: [CGPoint(x: x - 80, y: shore - 66), CGPoint(x: x, y: shore - 128), CGPoint(x: x + 80, y: shore - 66)])
                Art.line(c, roof, SKColor(red: 0.85, green: 0.92, blue: 1, alpha: 1), 18, cap: .round)
                let gable = CGMutablePath()
                gable.addLines(between: [CGPoint(x: x - 60, y: shore - 70), CGPoint(x: x, y: shore - 116), CGPoint(x: x + 60, y: shore - 70)])
                Art.fill(c, gable, SKColor(red: 0.27, green: 0.17, blue: 0.16, alpha: 1))
                for dx in [CGFloat(-40), 14] {
                    c.setFillColor(SKColor(red: 1, green: 0.8, blue: 0.4, alpha: 1).cgColor)
                    c.fill(CGRect(x: x + dx, y: shore - 52, width: 26, height: 28))
                }
            }
            // Snowy shore, then the ice.
            Art.gradient(c, CGRect(x: 0, y: shore, width: size.width, height: self.horizon),
                         [SKColor(red: 0.13, green: 0.36, blue: 0.48, alpha: 1), SKColor(red: 0.36, green: 0.65, blue: 0.76, alpha: 1)])
            c.setFillColor(SKColor(red: 0.78, green: 0.88, blue: 0.97, alpha: 1).cgColor)
            c.fill(CGRect(x: 0, y: shore - 4, width: size.width, height: 14))
            // Light from the cabins and streaks reflected in the ice.
            for x in self.cabins {
                Art.gradient(c, CGRect(x: x - 34, y: shore + 10, width: 68, height: 170),
                             [SKColor(red: 1, green: 0.8, blue: 0.4, alpha: 0.35), SKColor(red: 1, green: 0.8, blue: 0.4, alpha: 0)])
            }
            for _ in 0..<26 {
                let x = CGFloat.random(in: 0...size.width), y = CGFloat.random(in: (shore + 40)...size.height)
                let length = CGFloat.random(in: 60...240)
                let skate = CGMutablePath()
                skate.move(to: CGPoint(x: x, y: y))
                skate.addQuadCurve(to: CGPoint(x: x + length, y: y + .random(in: -12...12)), control: CGPoint(x: x + length / 2, y: y - 16))
                Art.line(c, skate, SKColor(white: 1, alpha: .random(in: 0.12...0.3)), 3, cap: .round)
            }
            // Centre circle, lying flat on the ice.
            c.setStrokeColor(SKColor(red: 0.9, green: 0.2, blue: 0.25, alpha: 0.55).cgColor)
            c.setLineWidth(9)
            c.strokeEllipse(in: CGRect(x: size.width / 2 - 260, y: shore + 150, width: 520, height: 170))

            // Centre line: rounded dashes the full height of the court.
            let middle = CGMutablePath()
            middle.move(to: CGPoint(x: size.width / 2, y: 30))
            middle.addLine(to: CGPoint(x: size.width / 2, y: size.height))
            Art.line(c, middle.copy(dashingWithPhase: 0, lengths: [26, 38]), SKColor(white: 1, alpha: 0.45), 8, cap: .round)
        }
    }

    /// Coloured bulbs along the top edge, twinkling in turn.
    private func addLights(_ size: CGSize) {
        let colors: [SKColor] = [.init(red: 1, green: 0.25, blue: 0.25, alpha: 1), .init(red: 1, green: 0.8, blue: 0.25, alpha: 1),
                                 .init(red: 0.35, green: 0.9, blue: 0.45, alpha: 1), .init(red: 0.4, green: 0.65, blue: 1, alpha: 1)]
        let swags = 6, bulbs = 5
        let width = size.width / CGFloat(swags)
        let wire = CGMutablePath()
        wire.move(to: CGPoint(x: 0, y: size.height - 4))
        for i in 0..<swags {
            let x = CGFloat(i) * width
            wire.addQuadCurve(to: CGPoint(x: x + width, y: size.height - 4), control: CGPoint(x: x + width / 2, y: size.height - 70))
            for b in 0..<bulbs {
                let t = (CGFloat(b) + 0.5) / CGFloat(bulbs)
                let bulb = SKSpriteNode(texture: Art.flake, size: CGSize(width: 20, height: 24))
                bulb.color = colors[(i * bulbs + b) % colors.count]
                bulb.colorBlendFactor = 1
                bulb.position = CGPoint(x: x + t * width, y: size.height - 4 - 132 * t * (1 - t) - 10)
                bulb.zPosition = -24
                bulb.run(.sequence([.wait(forDuration: Double(b % 2) * 0.9), .repeatForever(.sequence([
                    .fadeAlpha(to: 0.35, duration: 0.9), .fadeAlpha(to: 1, duration: 0.9),
                ]))]))
                addChild(bulb)
            }
        }
        let line = SKShapeNode(path: wire)
        line.strokeColor = SKColor(red: 0.05, green: 0.2, blue: 0.16, alpha: 1)
        line.lineWidth = 4
        line.zPosition = -25
        addChild(line)
    }
}
