import Foundation

/// Tracks several players in one camera view by giving each a fixed region of the screen.
///
/// Players stand side by side facing the TV. In the mirrored view they see, slot 0 is the
/// leftmost region, slot 1 the next, and so on. Assigning by region (rather than trying to
/// follow identities) means players never swap as long as they stay on their own side, which
/// is what party games want anyway.
public final class PlayerTracker {
    public let slotCount: Int

    /// Smoothed pose per slot, nil when nobody is in that region.
    public private(set) var poses: [Pose?]

    /// Mirrored horizontal centre (0…1) of each slot's player, for UI hints like "move left".
    public private(set) var centers: [Double?]

    private let smoothers: [PoseSmoother]
    private var lastSeen: [Double]

    /// A slot keeps its last pose this long through a brief detection dropout.
    public var dropoutGrace = 0.25

    public init(slots: Int) {
        slotCount = max(1, slots)
        poses = Array(repeating: nil, count: slotCount)
        centers = Array(repeating: nil, count: slotCount)
        smoothers = (0..<slotCount).map { _ in PoseSmoother() }
        lastSeen = Array(repeating: -Double.infinity, count: slotCount)
    }

    /// Feed every person detected in a frame (from `PoseEstimator.estimateAll`).
    @discardableResult
    public func update(detected: [Pose], time: Double) -> [Pose?] {
        var best: [(pose: Pose, center: Double)?] = Array(repeating: nil, count: slotCount)

        for pose in detected {
            guard let rawCenter = pose.centerX else { continue }
            let mirrored = 1 - rawCenter
            let slot: Int
            if slotCount == 1 {
                slot = 0
            } else {
                slot = min(max(Int(mirrored * Double(slotCount)), 0), slotCount - 1)
            }
            // Two people in one region: with one slot keep the most central person,
            // otherwise the bigger (closer) one.
            if let current = best[slot] {
                let keepCurrent = slotCount == 1
                    ? abs(current.center - 0.5) <= abs(mirrored - 0.5)
                    : current.pose.height >= pose.height
                if keepCurrent { continue }
            }
            best[slot] = (pose, mirrored)
        }

        for slot in 0..<slotCount {
            if let found = best[slot] {
                poses[slot] = smoothers[slot].smooth(found.pose, at: time)
                centers[slot] = found.center
                lastSeen[slot] = time
            } else if time - lastSeen[slot] > dropoutGrace {
                poses[slot] = nil
                centers[slot] = nil
                smoothers[slot].reset()
            }
        }
        return poses
    }

    public func reset() {
        for slot in 0..<slotCount {
            poses[slot] = nil
            centers[slot] = nil
            lastSeen[slot] = -Double.infinity
            smoothers[slot].reset()
        }
    }
}

/// Follows everyone in view (no fixed slots), giving each person a stable id and their own smoothing.
/// For effects that apply to whoever is there – hats, outlines – rather than to numbered players.
public final class CrowdTracker {
    public struct Person {
        public let id: Int
        public let pose: Pose
    }

    private struct Track {
        let id: Int
        var center: Double
        var lastSeen: Double
        let smoother: PoseSmoother
        var pose: Pose
    }

    /// Detections further apart than this (fraction of frame width) are treated as different people.
    public var matchDistance = 0.12
    /// A person is kept through dropouts shorter than this.
    public var dropoutGrace = 0.3
    public var maxPeople = 8

    private var tracks: [Track] = []
    private var nextID = 0

    public init() {}

    /// Returns everyone, ordered left to right as seen in the mirrored view.
    @discardableResult
    public func update(detected: [Pose], time: Double) -> [Person] {
        var unmatched = Array(tracks.indices)
        var updated: [Track] = []

        for pose in detected.prefix(maxPeople) {
            guard let center = pose.centerX ?? pose[.nose]?.x else { continue }
            let nearest = unmatched.min { abs(tracks[$0].center - center) < abs(tracks[$1].center - center) }
            if let index = nearest, abs(tracks[index].center - center) < matchDistance {
                unmatched.removeAll { $0 == index }
                var track = tracks[index]
                track.center = center
                track.lastSeen = time
                track.pose = track.smoother.smooth(pose, at: time) ?? pose
                updated.append(track)
            } else {
                let smoother = PoseSmoother()
                updated.append(Track(id: nextID, center: center, lastSeen: time, smoother: smoother,
                                     pose: smoother.smooth(pose, at: time) ?? pose))
                nextID += 1
            }
        }
        for index in unmatched where time - tracks[index].lastSeen <= dropoutGrace {
            updated.append(tracks[index])
        }
        tracks = updated
        // Larger raw x is further left once mirrored.
        return tracks.sorted { $0.center > $1.center }.map { Person(id: $0.id, pose: $0.pose) }
    }

    public func reset() {
        tracks.removeAll()
    }
}
