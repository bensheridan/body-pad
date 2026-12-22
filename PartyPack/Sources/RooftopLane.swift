import SpriteKit

/// One runner's half of the Reindeer Race: the reindeer stays put while the rooftops, chimneys and finish line
/// scroll past, with the village and hills moving more slowly behind. The origin is the bottom-left corner.
final class RooftopLane: SKNode {
    static let height: CGFloat = 460
    private static let groundY: CGFloat = 104
    private static let deerX: CGFloat = 470
    private static let pixelsPerMetre: CGFloat = 60
    private static let jumpHeight: CGFloat = 165

    let deer: ReindeerNode
    private let width: CGFloat
    private let world = SKNode()        // moves with the roof: start, chimneys, finish
    private var chimneys: [SKNode] = []
    private var homes: [CGPoint] = []
    private var layers: [(tiles: [SKSpriteNode], width: CGFloat, speed: CGFloat)] = []
    private let shadow = SKSpriteNode(texture: Art.shadow, size: CGSize(width: 190, height: 26))
    private let kickedSnow = SKEmitterNode()
    private let tag = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let info = SKLabelNode(fontNamed: "AvenirNext-DemiBold")

    init(width: CGFloat, color: SKColor, chimneys metres: [CGFloat], raceLength: CGFloat) {
        self.width = width
        deer = ReindeerNode(color: color)
        super.init()

        let sky = SKSpriteNode(texture: Self.sky, size: CGSize(width: width, height: Self.height))
        sky.anchorPoint = .zero
        sky.zPosition = -30
        addChild(sky)
        addLayer(Self.hills, y: Self.groundY - 20, z: -28, speed: 0.12)
        addLayer(Self.village, y: Self.groundY - 20, z: -26, speed: 0.35)
        addLayer(Self.roof, y: 0, z: -20, speed: 1)

        world.zPosition = -10
        addChild(world)
        addMarker(at: -3.2, texture: Self.startSign, size: CGSize(width: 150, height: 190))
        addMarker(at: raceLength, texture: Self.finishArch, size: CGSize(width: 330, height: 330))
        for m in metres {
            let chimney = SKSpriteNode(texture: Self.chimney, size: CGSize(width: 96, height: 92))
            chimney.anchorPoint = CGPoint(x: 0.5, y: 0.1)
            chimney.position = CGPoint(x: m * Self.pixelsPerMetre, y: Self.groundY)
            chimney.zPosition = 2
            world.addChild(chimney)
            chimneys.append(chimney)
            homes.append(chimney.position)
        }

        shadow.position = CGPoint(x: Self.deerX, y: Self.groundY - 2)
        shadow.zPosition = -5
        addChild(shadow)
        deer.setScale(0.76)
        deer.position = CGPoint(x: Self.deerX, y: Self.groundY)
        deer.zPosition = 0
        addChild(deer)

        kickedSnow.particleTexture = Art.flake
        kickedSnow.particleBirthRate = 0
        kickedSnow.particleLifetime = 0.5
        kickedSnow.particlePositionRange = CGVector(dx: 90, dy: 4)
        kickedSnow.emissionAngle = .pi * 0.82
        kickedSnow.emissionAngleRange = 0.6
        kickedSnow.yAcceleration = -500
        kickedSnow.particleScale = 0.5
        kickedSnow.particleScaleRange = 0.4
        kickedSnow.particleAlpha = 0.9
        kickedSnow.particleAlphaSpeed = -1.6
        kickedSnow.position = CGPoint(x: Self.deerX - 30, y: Self.groundY + 4)
        kickedSnow.zPosition = 3
        addChild(kickedSnow)

        tag.fontSize = 32
        tag.fontColor = color
        tag.zPosition = 4
        addChild(tag)
        info.fontSize = 32
        info.fontColor = color
        info.horizontalAlignmentMode = .left
        info.position = CGPoint(x: 40, y: Self.height - 52)
        info.zPosition = 4
        addChild(info)

        // A border in the player's colour along the bottom of the lane.
        let edge = SKSpriteNode(color: color, size: CGSize(width: width, height: 6))
        edge.anchorPoint = .zero
        edge.zPosition = 5
        addChild(edge)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `jump` is 0…1 through a jump, nil on the ground.
    func show(distance: CGFloat, speed: CGFloat, jump: CGFloat?, stumbling: Bool, time: TimeInterval,
              active: Bool, name: String, info text: String) {
        let travelled = distance * Self.pixelsPerMetre
        world.position.x = Self.deerX - travelled
        for layer in layers {
            let shift = (travelled * layer.speed).truncatingRemainder(dividingBy: layer.width)
            for (i, tile) in layer.tiles.enumerated() {
                tile.position.x = (CGFloat(i) * layer.width - shift).rounded()
            }
        }

        let lift = jump.map { sin($0 * .pi) } ?? 0
        deer.position.y = Self.groundY + lift * Self.jumpHeight
        deer.alpha = active ? 1 : 0.4
        deer.animate(distance: distance, speed: speed, jump: jump, stumble: stumbling ? CGFloat(sin(time * 30)) * 0.16 : 0)
        shadow.setScale(1 - lift * 0.45)
        shadow.alpha = active ? 1 - lift * 0.5 : 0.3

        kickedSnow.particleBirthRate = jump == nil && speed > 0.5 ? speed * 9 : 0
        kickedSnow.particleSpeed = 120 + speed * 38
        kickedSnow.particleSpeedRange = 90

        tag.text = name
        tag.alpha = active ? 1 : 0.4
        tag.position = CGPoint(x: Self.deerX, y: deer.position.y + 200)
        info.text = text
    }

    /// The runner crashed into this chimney: it topples over. Returns where, for a puff of snow.
    func knockDown(_ index: Int) -> CGPoint {
        let chimney = chimneys[index]
        chimney.run(.group([
            .rotate(toAngle: -1.7, duration: 0.45),
            .moveBy(x: 70, y: -10, duration: 0.45),
            .sequence([.wait(forDuration: 0.3), .fadeOut(withDuration: 0.4)]),
        ]))
        return CGPoint(x: position.x + world.position.x + chimney.position.x, y: position.y + Self.groundY + 45)
    }

    func reset() {
        for (chimney, home) in zip(chimneys, homes) {
            chimney.removeAllActions()
            chimney.zRotation = 0
            chimney.alpha = 1
            chimney.position = home
        }
    }

    // MARK: Building

    private func addLayer(_ texture: SKTexture, y: CGFloat, z: CGFloat, speed: CGFloat) {
        let size = texture.size()
        let count = Int((width / size.width).rounded(.up)) + 1
        let tiles = (0..<count).map { i -> SKSpriteNode in
            let tile = SKSpriteNode(texture: texture, size: CGSize(width: size.width + 1, height: size.height))
            tile.anchorPoint = .zero
            tile.position = CGPoint(x: CGFloat(i) * size.width, y: y)
            tile.zPosition = z
            addChild(tile)
            return tile
        }
        layers.append((tiles, size.width, speed))
    }

    private func addMarker(at metres: CGFloat, texture: SKTexture, size: CGSize) {
        let marker = SKSpriteNode(texture: texture, size: size)
        marker.anchorPoint = CGPoint(x: 0.5, y: 0)
        marker.position = CGPoint(x: metres * Self.pixelsPerMetre, y: Self.groundY - 8)
        world.addChild(marker)
    }

    // MARK: Pictures (y down). Tiles repeat seamlessly.

    private static let sky = Art.texture(CGSize(width: 1920, height: height), scale: 1) { c in
        Art.gradient(c, CGRect(x: 0, y: 0, width: 1920, height: height),
                     [SKColor(red: 0.05, green: 0.05, blue: 0.2, alpha: 1), SKColor(red: 0.33, green: 0.25, blue: 0.5, alpha: 1)])
        for _ in 0..<70 {
            let r = CGFloat.random(in: 1...2.4)
            c.setFillColor(SKColor(white: 1, alpha: .random(in: 0.3...0.9)).cgColor)
            c.fillEllipse(in: CGRect(x: .random(in: 0...1920), y: .random(in: 0...250), width: r * 2, height: r * 2))
        }
        for (r, alpha) in [(CGFloat(78), CGFloat(0.07)), (60, 0.1), (42, 1)] {
            c.setFillColor(SKColor(red: 1, green: 0.96, blue: 0.85, alpha: alpha).cgColor)
            c.fillEllipse(in: CGRect(x: 1660 - r, y: 96 - r, width: r * 2, height: r * 2))
        }
    }

    private static let hills = Art.texture(CGSize(width: 1920, height: 240), scale: 1) { c in
        for (base, size, waves, color) in [
            (CGFloat(70), CGFloat(46), (CGFloat(2), CGFloat(5)), SKColor(red: 0.3, green: 0.27, blue: 0.54, alpha: 1)),
            (120, 34, (3, 7), SKColor(red: 0.37, green: 0.35, blue: 0.62, alpha: 1)),
        ] {
            c.move(to: CGPoint(x: 0, y: 240))
            for x in stride(from: CGFloat(0), through: 1920, by: 10) {
                let a = x / 1920 * 2 * .pi
                c.addLine(to: CGPoint(x: x, y: base - size * (0.7 * sin(a * waves.0 + base) + 0.3 * sin(a * waves.1))))
            }
            c.addLine(to: CGPoint(x: 1920, y: 240))
            c.closePath()
            c.setFillColor(color.cgColor)
            c.fillPath()
        }
    }

    private static let village = Art.texture(CGSize(width: 1920, height: 200), scale: 1) { c in
        let wall = SKColor(red: 0.2, green: 0.17, blue: 0.36, alpha: 1)
        c.setFillColor(wall.cgColor)
        c.fill(CGRect(x: 0, y: 170, width: 1920, height: 30))
        for i in 0..<10 {
            let w = CGFloat.random(in: 110...150), h = CGFloat.random(in: 62...108)
            let x = CGFloat(i) * 192 + 20, top = 200 - h
            c.setFillColor(wall.cgColor)
            c.fill(CGRect(x: x, y: top, width: w, height: h))
            let gable = CGMutablePath()
            gable.addLines(between: [CGPoint(x: x, y: top + 1), CGPoint(x: x + w / 2, y: top - 52), CGPoint(x: x + w, y: top + 1)])
            Art.fill(c, gable, wall)
            let roof = CGMutablePath()
            roof.addLines(between: [CGPoint(x: x - 8, y: top + 5), CGPoint(x: x + w / 2, y: top - 54), CGPoint(x: x + w + 8, y: top + 5)])
            Art.line(c, roof, SKColor(red: 0.72, green: 0.74, blue: 0.93, alpha: 1), 13, cap: .round)
            for column in 0..<3 where Int.random(in: 0..<4) > 0 {
                c.setFillColor(SKColor(red: 1, green: 0.8, blue: 0.42, alpha: 0.95).cgColor)
                c.fill(CGRect(x: x + 18 + CGFloat(column) * (w - 54) / 2, y: top + 20, width: 18, height: 22))
            }
        }
    }

    /// Snow on top, rows of tiles underneath.
    private static let roof = Art.texture(CGSize(width: 960, height: groundY + 16), scale: 1.5) { c in
        let h = groundY + 16
        c.setFillColor(SKColor(red: 0.42, green: 0.17, blue: 0.2, alpha: 1).cgColor)
        c.fill(CGRect(x: 0, y: 24, width: 960, height: h))
        for row in 0..<4 {
            let y = 34 + CGFloat(row) * 24
            for i in -1..<21 {
                let x = CGFloat(i) * 48 + (row % 2 == 0 ? 0 : 24)
                let tile = CGMutablePath()
                tile.move(to: CGPoint(x: x, y: y))
                tile.addQuadCurve(to: CGPoint(x: x + 48, y: y), control: CGPoint(x: x + 24, y: y + 38))
                tile.closeSubpath()
                Art.fill(c, tile, SKColor(red: (i + 20) % 3 == 0 ? 0.6 : 0.54, green: 0.22, blue: 0.24, alpha: 1))
                Art.line(c, tile, SKColor(red: 0.3, green: 0.1, blue: 0.15, alpha: 1), 3)
            }
        }
        // Snow, with drips along the lower edge.
        let snow = CGMutablePath()
        snow.move(to: CGPoint(x: 0, y: 12))
        snow.addLine(to: CGPoint(x: 960, y: 12))
        snow.addLine(to: CGPoint(x: 960, y: 40))
        for i in (0..<12).reversed() {
            snow.addQuadCurve(to: CGPoint(x: CGFloat(i) * 80, y: 40), control: CGPoint(x: CGFloat(i) * 80 + 40, y: i % 3 == 0 ? 88 : 64))
        }
        snow.closeSubpath()
        Art.fill(c, snow, SKColor(red: 0.93, green: 0.96, blue: 1, alpha: 1))
        c.setFillColor(SKColor(red: 0.72, green: 0.79, blue: 0.95, alpha: 1).cgColor)
        for i in 0..<8 { c.fillEllipse(in: CGRect(x: CGFloat(i) * 120 + 30, y: 25, width: 46, height: 5)) }
    }

    private static let chimney = Art.texture(CGSize(width: 120, height: 115)) { c in
        let stack = CGRect(x: 22, y: 26, width: 76, height: 86)
        c.setFillColor(SKColor(red: 0.72, green: 0.26, blue: 0.2, alpha: 1).cgColor)
        c.fill(stack)
        let joints = CGMutablePath()
        for row in 0..<5 {
            let y = 40 + CGFloat(row) * 17
            joints.move(to: CGPoint(x: 22, y: y))
            joints.addLine(to: CGPoint(x: 98, y: y))
            for x in stride(from: CGFloat(row % 2 == 0 ? 47 : 34), to: 98, by: 26) {
                joints.move(to: CGPoint(x: x, y: y))
                joints.addLine(to: CGPoint(x: x, y: min(y + 17, 112)))
            }
        }
        Art.line(c, joints, SKColor(red: 0.5, green: 0.15, blue: 0.13, alpha: 1), 3)
        Art.line(c, CGPath(rect: stack, transform: nil), Art.ink, 5)
        let cap = CGMutablePath()
        cap.move(to: CGPoint(x: 10, y: 34))
        cap.addQuadCurve(to: CGPoint(x: 60, y: 5), control: CGPoint(x: 10, y: 5))
        cap.addQuadCurve(to: CGPoint(x: 110, y: 34), control: CGPoint(x: 110, y: 5))
        cap.addQuadCurve(to: CGPoint(x: 76, y: 36), control: CGPoint(x: 94, y: 56))
        cap.addQuadCurve(to: CGPoint(x: 42, y: 36), control: CGPoint(x: 60, y: 50))
        cap.addQuadCurve(to: CGPoint(x: 10, y: 34), control: CGPoint(x: 24, y: 54))
        Art.fill(c, cap, .white)
        Art.line(c, cap, Art.ink, 5)
    }

    private static let startSign = sign("START", width: 150, height: 190, board: SKColor(red: 0.16, green: 0.5, blue: 0.3, alpha: 1))

    private static func sign(_ text: String, width: CGFloat, height: CGFloat, board: SKColor) -> SKTexture {
        Art.texture(CGSize(width: width, height: height)) { c in
            c.setFillColor(SKColor(red: 0.4, green: 0.25, blue: 0.18, alpha: 1).cgColor)
            c.fill(CGRect(x: width / 2 - 7, y: 40, width: 14, height: height - 40))
            let plate = CGPath(roundedRect: CGRect(x: 6, y: 8, width: width - 12, height: 54), cornerWidth: 10, cornerHeight: 10, transform: nil)
            Art.fill(c, plate, board)
            Art.line(c, plate, .white, 5)
            draw(text, in: CGRect(x: 6, y: 16, width: width - 12, height: 40), size: 32)
        }
    }

    /// Candy cane posts holding a chequered banner.
    private static let finishArch = Art.texture(CGSize(width: 330, height: 330)) { c in
        for x in [CGFloat(24), 306] {
            let post = CGMutablePath()
            post.move(to: CGPoint(x: x, y: 330))
            post.addLine(to: CGPoint(x: x, y: 24))
            Art.line(c, post, Art.ink, 28, cap: .round)
            Art.line(c, post, .white, 21, cap: .round)
            Art.line(c, post.copy(dashingWithPhase: 0, lengths: [20, 20]), SKColor(red: 0.86, green: 0.1, blue: 0.13, alpha: 1), 21)
        }
        let banner = CGRect(x: 24, y: 30, width: 282, height: 88)
        for row in 0..<4 {
            for column in 0..<12 {
                c.setFillColor(((row + column) % 2 == 0 ? SKColor.white : Art.ink).cgColor)
                c.fill(CGRect(x: banner.minX + CGFloat(column) * 23.5, y: banner.minY + CGFloat(row) * 22, width: 23.5, height: 22))
            }
        }
        c.setFillColor(SKColor(red: 0.86, green: 0.1, blue: 0.13, alpha: 1).cgColor)
        c.fill(banner.insetBy(dx: 0, dy: 20))
        Art.line(c, CGPath(rect: banner, transform: nil), Art.ink, 5)
        draw("FINISH", in: banner.insetBy(dx: 0, dy: 21), size: 38)
    }

    private static func draw(_ text: String, in rect: CGRect, size: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let font = UIFont(name: "AvenirNext-Heavy", size: size) ?? .boldSystemFont(ofSize: size)
        let box = CGRect(x: rect.minX, y: rect.midY - font.lineHeight / 2, width: rect.width, height: font.lineHeight)
        (text as NSString).draw(in: box, withAttributes: [.font: font, .foregroundColor: UIColor.white, .paragraphStyle: style])
    }
}

/// The whole course at a glance: a line with the chimneys marked and a dot for each runner.
final class RaceProgressBar: SKNode {
    private let length: CGFloat
    private var dots: [SKNode] = []

    init(length: CGFloat, colors: [SKColor], chimneys: [CGFloat]) {    // chimneys as fractions of the race
        self.length = length
        super.init()
        let track = SKShapeNode(rect: CGRect(x: 0, y: -4, width: length, height: 8), cornerRadius: 4)
        track.fillColor = SKColor(white: 1, alpha: 0.35)
        track.strokeColor = .clear
        addChild(track)
        for fraction in chimneys {
            let tick = SKSpriteNode(color: SKColor(red: 0.8, green: 0.3, blue: 0.24, alpha: 1), size: CGSize(width: 10, height: 20))
            tick.position.x = fraction * length
            tick.zPosition = 0.1
            addChild(tick)
        }
        let flag = SKLabelNode(text: "🏁")
        flag.fontSize = 38
        flag.verticalAlignmentMode = .center
        flag.position.x = length + 34
        addChild(flag)
        for (i, color) in colors.enumerated() {
            let dot = SKShapeNode(circleOfRadius: 15)
            dot.fillColor = color
            dot.strokeColor = .white
            dot.lineWidth = 3
            dot.position.y = i == 0 ? 13 : -13    // one above the line, one below, so neither hides the other
            dot.zPosition = 0.2
            addChild(dot)
            dots.append(dot)
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ runner: Int, fraction: CGFloat, active: Bool) {
        dots[runner].position.x = fraction * length
        dots[runner].isHidden = !active
    }
}
