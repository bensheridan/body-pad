import CoreGraphics
import QuartzCore
import Foundation
import BodyKit

/// Relative mouse movement. Sets the delta fields too, so games that capture the cursor
/// (e.g. WoW while a mouse button is held) see the motion.
enum MouseOutput {
    static func move(dx: Int, dy: Int) {
        guard dx != 0 || dy != 0 else { return }
        let current = CGEvent(source: nil)?.location ?? .zero
        let target = CGPoint(x: current.x + CGFloat(dx), y: current.y + CGFloat(dy))

        let held = KeyOutput.shared.heldMouseButtons
        let type: CGEventType
        let button: CGMouseButton
        if held.contains(1) {
            type = .rightMouseDragged
            button = .right
        } else if held.contains(0) {
            type = .leftMouseDragged
            button = .left
        } else if held.contains(2) {
            type = .otherMouseDragged
            button = .center
        } else {
            type = .mouseMoved
            button = .left
        }

        guard let event = CGEvent(mouseEventSource: nil, mouseType: type,
                                  mouseCursorPosition: target, mouseButton: button) else { return }
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
        event.post(tap: .cghidEventTap)
    }
}

/// Turns axis bindings into mouse velocity. Velocity is set from each camera frame (~30 Hz);
/// a 120 Hz timer applies it so motion stays smooth.
final class AxisEngine {
    var axes: [AxisBinding] = [] {
        didSet { halt() }
    }
    private(set) var active: Set<UUID> = []

    private var velocityX = 0.0   // px/s, + right
    private var velocityY = 0.0   // px/s, + down (screen coordinates)
    private var remainderX = 0.0
    private var remainderY = 0.0
    private var timer: Timer?
    private var lastTick: CFTimeInterval = 0
    private var heldButtons: Set<KeyCombo> = []
    private var lastWanted: [KeyCombo: Double] = [:]
    private let output: KeyOutput

    /// Keep a hold-button down this long after its axis returns to the dead zone,
    /// so brief wobbles don't turn into lots of clicks.
    var buttonGrace = 0.25

    init(output: KeyOutput = .shared) {
        self.output = output
    }

    // MARK: Lifecycle

    func start() {
        guard timer == nil else { return }
        lastTick = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Stops motion and releases hold buttons; keeps the timer for a quick restart.
    func halt() {
        velocityX = 0
        velocityY = 0
        remainderX = 0
        remainderY = 0
        active.removeAll()
        for b in heldButtons { output.up(b) }
        heldButtons.removeAll()
        lastWanted.removeAll()
    }

    func stop() {
        halt()
        timer?.invalidate()
        timer = nil
    }

    // MARK: Per frame

    /// Which axes are outside their dead zone right now (for the UI while disarmed).
    func preview(features: BodyFeatures, neutral: [String: Double]?) -> Set<UUID> {
        Set(axes.filter { $0.enabled && Self.normalized($0, features: features, neutral: neutral) != nil }.map(\.id))
    }

    func update(features: BodyFeatures, neutral: [String: Double]?, time: Double) {
        // Keys released elsewhere (e.g. releaseAll) are no longer ours.
        heldButtons.formIntersection(output.held)

        var vx = 0.0, vy = 0.0
        var wanted: Set<KeyCombo> = []
        var nowActive: Set<UUID> = []

        for axis in axes where axis.enabled {
            guard let n = Self.normalized(axis, features: features, neutral: neutral) else { continue }
            nowActive.insert(axis.id)
            var v = n * axis.speed
            if axis.invert { v = -v }
            if axis.axis == "y" { vy -= v } else { vx += v }
            if let button = KeyCombo(axis.holdButton) {
                wanted.insert(button)
                lastWanted[button] = time
            }
        }

        for b in heldButtons where !wanted.contains(b) {
            if time - (lastWanted[b] ?? 0) > buttonGrace {
                output.up(b)
                heldButtons.remove(b)
            }
        }
        for b in wanted where !heldButtons.contains(b) {
            output.down(b)
            heldButtons.insert(b)
        }

        velocityX = vx
        velocityY = vy
        active = nowActive
    }

    /// -1…1 past the dead zone (eased so small movements are fine-grained), or nil inside it.
    static func normalized(_ axis: AxisBinding, features: BodyFeatures, neutral: [String: Double]?) -> Double? {
        guard let value = features.value(named: axis.feature),
              let center = neutral?[axis.feature],
              axis.saturation > axis.deadZone else { return nil }
        let offset = value - center
        let magnitude = abs(offset)
        guard magnitude > axis.deadZone else { return nil }
        let t = min((magnitude - axis.deadZone) / (axis.saturation - axis.deadZone), 1)
        return (offset > 0 ? 1 : -1) * pow(t, 1.5)
    }

    // MARK: Timer

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(now - lastTick, 0.05)
        lastTick = now
        guard velocityX != 0 || velocityY != 0 else { return }

        let fx = velocityX * dt + remainderX
        let fy = velocityY * dt + remainderY
        let ix = Int(fx.rounded(.towardZero))
        let iy = Int(fy.rounded(.towardZero))
        remainderX = fx - Double(ix)
        remainderY = fy - Double(iy)
        MouseOutput.move(dx: ix, dy: iy)
    }
}
