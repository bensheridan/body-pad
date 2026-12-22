import SpriteKit

/// Pictures drawn in code (no image files). Each is drawn once, then reused as a texture.
/// Inside the drawing closures y points down.
enum Art {
    static let ink = SKColor(red: 0.07, green: 0.1, blue: 0.22, alpha: 1)
    private static let red = SKColor(red: 0.86, green: 0.1, blue: 0.13, alpha: 1)
    private static let gold = SKColor(red: 1, green: 0.8, blue: 0.25, alpha: 1)

    // MARK: Scenery

    static let flake = texture(CGSize(width: 24, height: 24)) { c in
        c.setFillColor(SKColor.white.cgColor)
        c.fillEllipse(in: CGRect(x: 2, y: 2, width: 20, height: 20))
    }

    static let shadow = texture(CGSize(width: 200, height: 60)) { c in
        for i in 0..<6 {    // soft edge
            let inset = CGFloat(i) * 7
            c.setFillColor(SKColor(red: 0.04, green: 0.07, blue: 0.2, alpha: 0.16).cgColor)
            c.fillEllipse(in: CGRect(x: inset, y: inset * 0.3, width: 200 - inset * 2, height: 60 - inset * 0.6))
        }
    }

    static let pine = texture(CGSize(width: 420, height: 700)) { c in
        fill(c, CGPath(rect: CGRect(x: 188, y: 600, width: 44, height: 90), transform: nil), SKColor(red: 0.22, green: 0.16, blue: 0.2, alpha: 1))
        for tier in (0..<4).reversed() {
            let top = 20 + CGFloat(tier) * 130, half = 80 + CGFloat(tier) * 38, height = 215 + CGFloat(tier) * 5
            let branch = CGMutablePath()
            branch.move(to: CGPoint(x: 210, y: top))
            branch.addQuadCurve(to: CGPoint(x: 210 + half, y: top + height), control: CGPoint(x: 210 + half * 0.35, y: top + height * 0.7))
            branch.addQuadCurve(to: CGPoint(x: 210 - half, y: top + height), control: CGPoint(x: 210, y: top + height + 34))
            branch.addQuadCurve(to: CGPoint(x: 210, y: top), control: CGPoint(x: 210 - half * 0.35, y: top + height * 0.7))
            fill(c, branch, SKColor(red: 0.08, green: 0.25 + CGFloat(3 - tier) * 0.02, blue: 0.29, alpha: 1))
            // Snow lying on the upper part of each tier.
            let snow = CGMutablePath()
            let s = half * 0.55, y = top + height * 0.62
            snow.move(to: CGPoint(x: 210, y: top))
            snow.addQuadCurve(to: CGPoint(x: 210 + s, y: y), control: CGPoint(x: 210 + s * 0.35, y: top + height * 0.4))
            snow.addQuadCurve(to: CGPoint(x: 210 + s * 0.3, y: y - 12), control: CGPoint(x: 210 + s * 0.65, y: y + 16))
            snow.addQuadCurve(to: CGPoint(x: 210 - s * 0.35, y: y - 8), control: CGPoint(x: 210, y: y + 26))
            snow.addQuadCurve(to: CGPoint(x: 210 - s, y: y), control: CGPoint(x: 210 - s * 0.7, y: y + 16))
            snow.addQuadCurve(to: CGPoint(x: 210, y: top), control: CGPoint(x: 210 - s * 0.35, y: top + height * 0.4))
            fill(c, snow, SKColor(red: 0.8, green: 0.88, blue: 1, alpha: 1))
        }
    }

    static let candyCane = caneTexture(flipped: false)
    static let candyCaneFlipped = caneTexture(flipped: true)

    private static func caneTexture(flipped: Bool) -> SKTexture {
        texture(CGSize(width: 130, height: 330)) { c in
            if flipped {
                c.translateBy(x: 130, y: 0)
                c.scaleBy(x: -1, y: 1)
            }
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 95, y: 320))
            path.addLine(to: CGPoint(x: 95, y: 60))
            path.addArc(center: CGPoint(x: 62, y: 60), radius: 33, startAngle: 0, endAngle: .pi, clockwise: true)
            path.addLine(to: CGPoint(x: 29, y: 82))
            line(c, path, ink, 34, cap: .round)
            line(c, path, .white, 26, cap: .round)
            line(c, path.copy(dashingWithPhase: 0, lengths: [22, 22]), red, 26, cap: .butt)
        }
    }

    /// A straight stick of candy: the whole picture is the part that hits the ball.
    static func candyStick(_ color: SKColor, size: CGSize) -> SKTexture {
        texture(size, scale: 2) { c in
            let stick = CGPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 2.5, dy: 2.5),
                               cornerWidth: size.width / 2 - 3, cornerHeight: size.width / 2 - 3, transform: nil)
            c.saveGState()
            c.addPath(stick)
            c.clip()
            c.setFillColor(SKColor.white.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            for y in stride(from: -size.width, through: size.height + size.width, by: 44) {
                let stripe = CGMutablePath()
                stripe.addLines(between: [CGPoint(x: 0, y: y + 24), CGPoint(x: size.width, y: y), CGPoint(x: size.width, y: y + 24), CGPoint(x: 0, y: y + 48)])
                stripe.closeSubpath()
                fill(c, stripe, color)
            }
            c.setFillColor(SKColor(white: 1, alpha: 0.5).cgColor)    // shine
            c.fill(CGRect(x: size.width * 0.22, y: 0, width: size.width * 0.13, height: size.height))
            c.restoreGState()
            line(c, stick, ink, 5)
        }
    }

    // MARK: Snowball Dodge obstacles

    static func snowball(rim: SKColor) -> SKTexture {
        texture(CGSize(width: 220, height: 220)) { c in
            let ball = CGRect(x: 14, y: 14, width: 192, height: 192)
            c.saveGState()
            c.addEllipse(in: ball)
            c.clip()
            c.setFillColor(SKColor(red: 0.68, green: 0.78, blue: 0.95, alpha: 1).cgColor)
            c.fill(ball)
            c.setFillColor(SKColor(red: 0.86, green: 0.92, blue: 1, alpha: 1).cgColor)
            c.fillEllipse(in: ball.offsetBy(dx: -18, dy: -20))
            c.setFillColor(SKColor.white.cgColor)
            c.fillEllipse(in: CGRect(x: 22, y: 18, width: 130, height: 126))
            c.setFillColor(SKColor(red: 0.6, green: 0.71, blue: 0.9, alpha: 0.6).cgColor)
            for (x, y, r) in [(70.0, 120.0, 11.0), (130, 78, 8), (150, 140, 13), (96, 164, 9), (72, 66, 7)] {
                c.fillEllipse(in: CGRect(x: x - r, y: y - r * 0.7, width: r * 2, height: r * 1.4))
            }
            c.restoreGState()
            c.setStrokeColor(ink.cgColor)
            c.setLineWidth(18)
            c.strokeEllipse(in: ball)
            c.setStrokeColor(rim.cgColor)
            c.setLineWidth(11)
            c.strokeEllipse(in: ball)
        }
    }

    static func iceBlock(rim: SKColor) -> SKTexture {
        texture(CGSize(width: 460, height: 360)) { c in
            let block = CGRect(x: 8, y: 8, width: 444, height: 344)
            let outline = CGPath(roundedRect: block, cornerWidth: 34, cornerHeight: 34, transform: nil)
            c.saveGState()
            c.addPath(outline)
            c.clip()
            gradient(c, block, [SKColor(red: 0.8, green: 0.95, blue: 1, alpha: 0.88), SKColor(red: 0.36, green: 0.66, blue: 0.93, alpha: 0.82)])
            // Shine and cracks.
            for (x, w) in [(CGFloat(60), CGFloat(46)), (132, 18), (350, 30)] {
                let shine = CGMutablePath()
                shine.addLines(between: [CGPoint(x: x + 90, y: 0), CGPoint(x: x + 90 + w, y: 0), CGPoint(x: x + w - 60, y: 360), CGPoint(x: x - 60, y: 360)])
                shine.closeSubpath()
                fill(c, shine, SKColor(white: 1, alpha: 0.32))
            }
            let crack = CGMutablePath()
            crack.addLines(between: [CGPoint(x: 452, y: 210), CGPoint(x: 404, y: 236), CGPoint(x: 412, y: 270), CGPoint(x: 372, y: 300)])
            crack.move(to: CGPoint(x: 404, y: 236))
            crack.addLine(to: CGPoint(x: 376, y: 226))
            line(c, crack, SKColor(white: 1, alpha: 0.85), 5, cap: .round)
            c.restoreGState()
            line(c, outline, ink, 16)
            line(c, CGPath(roundedRect: block.insetBy(dx: 10, dy: 10), cornerWidth: 26, cornerHeight: 26, transform: nil), rim, 12)
            // Snow on top.
            let snow = CGMutablePath()
            snow.move(to: CGPoint(x: 6, y: 44))
            snow.addQuadCurve(to: CGPoint(x: 60, y: 4), control: CGPoint(x: 6, y: 4))
            snow.addLine(to: CGPoint(x: 400, y: 4))
            snow.addQuadCurve(to: CGPoint(x: 454, y: 44), control: CGPoint(x: 454, y: 4))
            for (x, y) in [(CGFloat(370), CGFloat(38)), (290, 52), (200, 36), (110, 56), (6, 44)] {
                snow.addQuadCurve(to: CGPoint(x: x, y: y - 8), control: CGPoint(x: x + 42, y: y + 30))
            }
            snow.closeSubpath()
            fill(c, snow, .white)
        }
    }

    static func log(rim: SKColor) -> SKTexture {
        texture(CGSize(width: 480, height: 192)) { c in
            let body = CGPath(roundedRect: CGRect(x: 10, y: 14, width: 460, height: 168), cornerWidth: 70, cornerHeight: 84, transform: nil)
            fill(c, body, SKColor(red: 0.5, green: 0.3, blue: 0.17, alpha: 1))
            c.saveGState()
            c.addPath(body)
            c.clip()
            let bark = CGMutablePath()
            for (x, y, w) in [(CGFloat(120), CGFloat(92), CGFloat(110)), (90, 128, 150), (150, 156, 120)] {
                bark.move(to: CGPoint(x: x, y: y))
                bark.addQuadCurve(to: CGPoint(x: x + w, y: y), control: CGPoint(x: x + w / 2, y: y + 14))
            }
            line(c, bark, SKColor(red: 0.33, green: 0.18, blue: 0.1, alpha: 1), 7, cap: .round)
            // Ribbon in the player's colour.
            c.setFillColor(rim.cgColor)
            c.fill(CGRect(x: 270, y: 0, width: 62, height: 192))
            // Snow along the top.
            let snow = CGMutablePath()
            snow.move(to: CGPoint(x: 0, y: 0))
            snow.addLine(to: CGPoint(x: 480, y: 0))
            snow.addLine(to: CGPoint(x: 480, y: 46))
            for x in stride(from: CGFloat(400), through: 0, by: -80) {
                snow.addQuadCurve(to: CGPoint(x: x, y: 46), control: CGPoint(x: x + 40, y: 74))
            }
            snow.closeSubpath()
            fill(c, snow, .white)
            c.restoreGState()
            line(c, body, ink, 10)
            // Sawn end with rings.
            for (i, color) in [SKColor(red: 0.93, green: 0.76, blue: 0.52, alpha: 1), SKColor(red: 0.84, green: 0.62, blue: 0.38, alpha: 1),
                               SKColor(red: 0.93, green: 0.76, blue: 0.52, alpha: 1)].enumerated() {
                let end = CGRect(x: 374, y: 18, width: 96, height: 160).insetBy(dx: CGFloat(i) * 15, dy: CGFloat(i) * 25)
                c.setFillColor(color.cgColor)
                c.fillEllipse(in: end)
                if i == 0 {
                    c.setStrokeColor(ink.cgColor)
                    c.setLineWidth(8)
                    c.strokeEllipse(in: end)
                }
            }
        }
    }

    static func present(rim: SKColor) -> SKTexture {
        texture(CGSize(width: 300, height: 300)) { c in
            // Glow in the player's colour: this one's for you.
            for i in 0..<6 {
                c.setFillColor(rim.withAlphaComponent(0.13).cgColor)
                c.fillEllipse(in: CGRect(x: 0, y: 0, width: 300, height: 300).insetBy(dx: CGFloat(i) * 9, dy: CGFloat(i) * 9))
            }
            let box = CGPath(roundedRect: CGRect(x: 68, y: 132, width: 164, height: 120), cornerWidth: 8, cornerHeight: 8, transform: nil)
            fill(c, box, red)
            c.setFillColor(gold.cgColor)
            c.fill(CGRect(x: 134, y: 132, width: 32, height: 120))
            line(c, box, ink, 8)
            let lid = CGPath(roundedRect: CGRect(x: 56, y: 102, width: 188, height: 42), cornerWidth: 8, cornerHeight: 8, transform: nil)
            fill(c, lid, SKColor(red: 0.95, green: 0.2, blue: 0.22, alpha: 1))
            c.setFillColor(gold.cgColor)
            c.fill(CGRect(x: 134, y: 102, width: 32, height: 42))
            line(c, lid, ink, 8)
            for side in [CGFloat(-1), 1] {
                let bow = CGMutablePath()
                bow.move(to: CGPoint(x: 150, y: 102))
                bow.addCurve(to: CGPoint(x: 150, y: 102), control1: CGPoint(x: 150 + side * 120, y: 110), control2: CGPoint(x: 150 + side * 62, y: 10))
                fill(c, bow, gold)
                line(c, bow, ink, 8)
            }
        }
    }

    /// A strip of pine garland with baubles; the bottom edge of the picture is the bottom of the garland.
    static let garland = texture(CGSize(width: 2000, height: 130), scale: 1) { c in
        for layer in 0..<3 {
            let green = SKColor(red: 0.05 + CGFloat(layer) * 0.04, green: 0.3 + CGFloat(layer) * 0.12, blue: 0.16 + CGFloat(layer) * 0.03, alpha: 1)
            let needles = CGMutablePath()
            for i in 0..<330 {
                let x = CGFloat(i) * 6.1 - 5
                let angle = CGFloat.random(in: 0...(2 * .pi)), length = CGFloat.random(in: 34...(62 - CGFloat(layer) * 10))
                needles.move(to: CGPoint(x: x, y: 65))
                needles.addLine(to: CGPoint(x: x + cos(angle) * length, y: 65 + sin(angle) * length))
            }
            line(c, needles, green, 9, cap: .round)
        }
        let colors = [red, gold, SKColor(red: 0.35, green: 0.65, blue: 1, alpha: 1)]
        for i in 0..<20 {
            let x = CGFloat(i) * 100 + 50, y: CGFloat = i % 2 == 0 ? 84 : 58, r: CGFloat = 23
            c.setFillColor(colors[i % 3].cgColor)
            c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            c.setStrokeColor(ink.cgColor)
            c.setLineWidth(4)
            c.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            c.setFillColor(SKColor(white: 1, alpha: 0.75).cgColor)
            c.fillEllipse(in: CGRect(x: x - 12, y: y - 14, width: 11, height: 9))
        }
    }

    // MARK: Drawing helpers

    static func image(_ size: CGSize, scale: CGFloat, _ draw: @escaping (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }
    }

    static func texture(_ size: CGSize, scale: CGFloat = 1.5, _ draw: @escaping (CGContext) -> Void) -> SKTexture {
        SKTexture(image: image(size, scale: scale, draw))
    }

    static func gradient(_ c: CGContext, _ rect: CGRect, _ colors: [SKColor]) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: nil) else { return }
        c.saveGState()
        c.clip(to: rect)
        c.drawLinearGradient(gradient, start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.maxY), options: [])
        c.restoreGState()
    }

    static func fill(_ c: CGContext, _ path: CGPath, _ color: SKColor) {
        c.addPath(path)
        c.setFillColor(color.cgColor)
        c.fillPath()
    }

    static func line(_ c: CGContext, _ path: CGPath, _ color: SKColor, _ width: CGFloat, cap: CGLineCap = .butt) {
        c.addPath(path)
        c.setStrokeColor(color.cgColor)
        c.setLineWidth(width)
        c.setLineCap(cap)
        c.setLineJoin(.round)
        c.strokePath()
    }
}
