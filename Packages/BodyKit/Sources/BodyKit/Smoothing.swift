import Foundation

/// One Euro filter (Casiez et al. 2012): low jitter when still, low lag when moving fast.
public struct OneEuroFilter {
    public var minCutoff: Double
    public var beta: Double
    public var derivativeCutoff: Double

    private var previousValue: Double?
    private var previousDerivative: Double = 0
    private var previousTime: Double?

    public init(minCutoff: Double, beta: Double, derivativeCutoff: Double = 1.0) {
        self.minCutoff = minCutoff
        self.beta = beta
        self.derivativeCutoff = derivativeCutoff
    }

    public mutating func filter(_ value: Double, at time: Double) -> Double {
        guard let prevValue = previousValue, let prevTime = previousTime, time > prevTime else {
            previousValue = value
            previousTime = time
            previousDerivative = 0
            return value
        }
        let dt = time - prevTime
        let derivative = (value - prevValue) / dt
        let aD = Self.alpha(cutoff: derivativeCutoff, dt: dt)
        let smoothedDerivative = aD * derivative + (1 - aD) * previousDerivative

        let cutoff = minCutoff + beta * abs(smoothedDerivative)
        let a = Self.alpha(cutoff: cutoff, dt: dt)
        let smoothed = a * value + (1 - a) * prevValue

        previousValue = smoothed
        previousDerivative = smoothedDerivative
        previousTime = time
        return smoothed
    }

    private static func alpha(cutoff: Double, dt: Double) -> Double {
        let tau = 1.0 / (2.0 * Double.pi * cutoff)
        return 1.0 / (1.0 + tau / dt)
    }
}

/// Applies a One Euro filter to each joint's x and y. A joint unseen for a while starts fresh.
public final class PoseSmoother {
    public var minCutoff = 1.5
    public var beta = 5.0
    public var resetAfter = 0.5

    private var filters: [Joint: (x: OneEuroFilter, y: OneEuroFilter)] = [:]

    public init() {}

    public func reset() {
        filters.removeAll()
        lastSeen.removeAll()
    }
    private var lastSeen: [Joint: Double] = [:]

    public func smooth(_ pose: Pose?, at time: Double) -> Pose? {
        guard let pose else { return nil }
        var output: [Joint: Pose.Point] = [:]
        for (joint, point) in pose.joints {
            if let last = lastSeen[joint], time - last > resetAfter {
                filters[joint] = nil
            }
            var pair = filters[joint] ?? (
                x: OneEuroFilter(minCutoff: minCutoff, beta: beta),
                y: OneEuroFilter(minCutoff: minCutoff, beta: beta)
            )
            let x = pair.x.filter(point.x, at: time)
            let y = pair.y.filter(point.y, at: time)
            filters[joint] = pair
            lastSeen[joint] = time
            output[joint] = Pose.Point(x: x, y: y, confidence: point.confidence)
        }
        return Pose(joints: output)
    }
}
