// Scene/Model/Reconstruction/ReconstructionScript.swift
// The true timeline of the evening as a choreographed, time-indexed script (pure value).
import Foundation
import simd

/// What happens on stage during the post-verdict reconstruction. Built once from the case facts and the
/// scene layout by `ReconstructionPlanner`; sampled each frame by the stage and each caption tick by the UI.
/// All times are seconds from the start of playback.
struct ReconstructionScript: Hashable, Sendable {
    /// Where the Halley Lens is at a moment of the replay.
    enum LensState: Hashable, Sendable {
        case onDisplay
        case carried(by: SuspectID)
        case hidden
    }

    /// One caption: one fact of the case, with what moves while it is on screen.
    struct Beat: Hashable, Sendable, Identifiable {
        var id: Int
        var fact: FactID
        /// Minutes after 19:00; nil for background facts (shown first, as "Earlier").
        var minute: Int?
        var caption: String
        var room: RoomID?
        /// Suspects named in the fact, in the order they appear in the text.
        var actors: [SuspectID]
        /// The lens state this beat leads to, applied once its actors have arrived.
        var lensAfter: LensState
        /// The scene of the beat turns alarm red (the theft is discovered).
        var alarm: Bool
        /// Rooms the camera frames for this beat (where actors start and end).
        var framedRooms: [RoomID]
        var start: Double
        /// When the last actor of the beat reaches their mark.
        var arrival: Double
        var end: Double

        /// "8:35 pm", or "Earlier" for background facts.
        var clock: String { ReconstructionScript.clockLabel(minute: minute) }
    }

    /// One walk of one figure: a polyline in scene space, travelled at constant speed with eased ends.
    struct Leg: Hashable, Sendable {
        var start: Double
        var duration: Double
        var path: [SIMD3<Float>]

        var end: Double { start + duration }
        var length: Float { ReconstructionScript.length(of: path) }
    }

    /// Where a figure stands (feet) and how it is moving at a moment of the replay.
    struct ActorPose: Hashable, Sendable {
        var feet: SIMD3<Float>
        /// Heading while walking (radians around +Y, 0 faces +Z toward the open front). Nil when standing.
        var heading: Float?
        /// Distance walked along the current leg, in steps; drives the bob and waddle.
        var stride: Float
        /// True when standing on the rest mark the figure had before the replay started.
        var atRest: Bool

        var isWalking: Bool { heading != nil }
        /// Vertical bob of a peg-doll walk.
        var hop: Float { isWalking ? 0.05 * abs(sin(stride * .pi)) : 0 }
        /// Side-to-side waddle (radians around the walking direction).
        var waddle: Float { isWalking ? 0.08 * sin(stride * .pi) : 0 }
    }

    /// Light cues for a moment of the replay.
    struct Lighting: Hashable, Sendable {
        var focus: RoomID?
        var heroOn: Bool
        var alarm: Bool
        /// Who the follow spot is on (the first actor of the beat), if anyone.
        var spotlight: SuspectID?
    }

    var beats: [Beat]
    var legs: [SuspectID: [Leg]]
    /// Feet position of each figure before the replay, where it starts and returns.
    var rest: [SuspectID: SIMD3<Float>]
    var duration: Double

    static let stepLength: Float = 0.42

    // MARK: Sampling

    /// The beat on screen at `t` (the last one whose start has passed), or nil before the first beat.
    func beatIndex(at t: Double) -> Int? {
        guard !beats.isEmpty, t >= beats[0].start else { return nil }
        var found = 0
        for (i, beat) in beats.enumerated() where beat.start <= t { found = i }
        return found
    }

    func beat(at t: Double) -> Beat? { beatIndex(at: t).map { beats[$0] } }

    func isFinished(at t: Double) -> Bool { t >= duration }

    func pose(of suspect: SuspectID, at t: Double) -> ActorPose? {
        guard let home = rest[suspect] else { return nil }
        var position = home
        for leg in legs[suspect] ?? [] {
            guard let last = leg.path.last else { continue }
            if t >= leg.end {
                position = last
                continue
            }
            if t < leg.start { break }
            let u = Float((t - leg.start) / max(leg.duration, 0.001))
            let eased = Self.easeInOut(u)
            let total = leg.length
            let (point, direction) = Self.point(along: leg.path, distance: eased * total)
            let heading = atan2(direction.x, direction.z)
            return ActorPose(feet: point, heading: heading, stride: eased * total / Self.stepLength, atRest: false)
        }
        return ActorPose(feet: position, heading: nil, stride: 0, atRest: simd_distance(position, home) < 0.01)
    }

    func lens(at t: Double) -> LensState {
        var state = LensState.onDisplay
        for beat in beats where beat.arrival <= t { state = beat.lensAfter }
        return state
    }

    /// The star-chart box lid stands open for a moment around each time the lens is put away.
    func lidOpen(at t: Double) -> Bool {
        for (i, beat) in beats.enumerated() where i > 0 && beat.lensAfter == .hidden && beats[i - 1].lensAfter != .hidden {
            if abs(t - beat.arrival) < 0.9 { return true }
        }
        return false
    }

    func lighting(at t: Double) -> Lighting {
        guard let beat = beat(at: t) else {
            return Lighting(focus: nil, heroOn: true, alarm: false, spotlight: nil)
        }
        let heroOn: Bool = if case .onDisplay = lens(at: t) { true } else { false }
        return Lighting(focus: beat.room, heroOn: heroOn, alarm: beat.alarm && t >= beat.arrival,
                        spotlight: beat.actors.first)
    }

    // MARK: Helpers

    static func clockLabel(minute: Int?) -> String {
        guard let minute else { return "Earlier" }
        let total = 19 * 60 + minute
        let hour24 = (total / 60) % 24
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let suffix = hour24 < 12 ? "am" : "pm"
        return String(format: "%d:%02d %@", hour12, total % 60, suffix)
    }

    static func easeInOut(_ x: Float) -> Float {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func length(of path: [SIMD3<Float>]) -> Float {
        zip(path, path.dropFirst()).reduce(0) { $0 + simd_distance($1.0, $1.1) }
    }

    /// The point at `distance` along a polyline and the direction of the segment it lies on.
    static func point(along path: [SIMD3<Float>], distance: Float) -> (SIMD3<Float>, SIMD3<Float>) {
        guard let first = path.first else { return (.zero, [0, 0, 1]) }
        var remaining = max(distance, 0)
        var lastDirection = SIMD3<Float>(0, 0, 1)
        for (a, b) in zip(path, path.dropFirst()) {
            let d = simd_distance(a, b)
            guard d > 0.0001 else { continue }
            lastDirection = (b - a) / d
            if remaining <= d { return (a + lastDirection * remaining, lastDirection) }
            remaining -= d
        }
        return (path.last ?? first, lastDirection)
    }
}

/// The playback handle passed to the stage: the script and when it started.
/// `fixedTime` pins playback to one moment (screenshots).
struct ReconstructionPlayback: Hashable, Sendable {
    var script: ReconstructionScript
    var startedAt: Date
    var fixedTime: Double?
    /// Changes for each new playback, so replaying the same script restarts it.
    var token: UUID

    func time(at now: Date) -> Double {
        fixedTime ?? max(now.timeIntervalSince(startedAt), 0)
    }
}
