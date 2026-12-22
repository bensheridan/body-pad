import Foundation

/// Who is playing this round. Follow everyone while the countdown runs, then `lock` when play starts,
/// so a brief tracking dropout never changes who is in the game.
public struct Lineup {
    /// Slots taking part, fixed by `lock` (plus anyone added with `add`).
    public private(set) var slots: Set<Int> = []
    private var lastSeen: [Int: Double] = [:]

    public init() {}

    /// Call every frame with the slots that have a player in view.
    public mutating func see(_ present: Set<Int>, at time: Double) {
        for slot in present { lastSeen[slot] = time }
    }

    /// Fixes the line-up to everyone seen within the last `grace` seconds.
    public mutating func lock(at time: Double, grace: Double = 1) {
        slots = Set(lastSeen.filter { time - $0.value <= grace }.keys)
    }

    /// Someone who joined in after the start.
    public mutating func add(_ slot: Int) { slots.insert(slot) }

    /// Players in the line-up who have been out of view for longer than `grace` seconds.
    public func missing(at time: Double, grace: Double = 1) -> [Int] {
        slots.filter { time - (lastSeen[$0] ?? -.infinity) > grace }.sorted()
    }

    /// True when the whole line-up has been out of view for longer than `grace` seconds.
    public func everyoneGone(at time: Double, grace: Double) -> Bool {
        missing(at: time, grace: grace).count == slots.count
    }
}

/// Learns how high a player's head is when they stand, so squats can be measured against it.
/// Ignores jumps and squats, but relearns when the change lasts – a different person, or someone who
/// moved nearer or further away.
public struct StandingHeight {
    /// Head height in image coordinates (y grows downward); nil until the player has been seen.
    public private(set) var headY: Double?

    /// Changes smaller than this (torso lengths) are drift and are followed gently.
    public var driftLimit = 0.11
    /// A head this long above standing height isn't a jump.
    public var relearnTallerAfter = 0.7
    /// A head this long below standing height isn't a squat. Longer than any obstacle's flight,
    /// so squatting early for a garland still counts.
    public var relearnShorterAfter = 4.0
    /// Out of view this long: start again, it may be someone else.
    public var forgetAfter = 1.0

    private var lastUpdate = -Double.infinity
    private var tallerSince: Double?
    private var shorterSince: Double?

    public init() {}

    public mutating func reset() {
        headY = nil
        tallerSince = nil
        shorterSince = nil
    }

    /// Returns how far the head is below standing height, in torso lengths (negative = above).
    public mutating func update(headY y: Double, torso: Double, time: Double) -> Double {
        if time - lastUpdate > forgetAfter { reset() }
        lastUpdate = time
        guard let standing = headY else {
            headY = y
            return 0
        }
        let drop = (y - standing) / torso
        tallerSince = drop < -driftLimit ? (tallerSince ?? time) : nil
        shorterSince = drop > driftLimit ? (shorterSince ?? time) : nil

        let relearn = tallerSince.map { time - $0 >= relearnTallerAfter } ?? false
            || shorterSince.map { time - $0 >= relearnShorterAfter } ?? false
        if relearn {
            reset()
            headY = y
            return 0
        }
        if abs(drop) <= driftLimit { headY = standing + (y - standing) * 0.03 }
        return drop
    }
}
