// Scene/Model/MicroExpression.swift
// Body-language tells: short, additive micro-expressions played on a figure during an answer, and the
// close-up the camera holds while the player watches for them. Pure maths, no clock, no game state.
import Foundation
import simd

/// The three readable tells. Each figure has one it falls back on most (its habit), so a player can learn it.
enum MicroTellKind: String, CaseIterable, Codable, Sendable {
    case eyeDart, handFidget, postureShift
}

/// One tell to play. `token` changes for every reply, so the same kind twice in a row still replays.
struct MicroTellCue: Hashable, Sendable {
    var kind: MicroTellKind
    /// Seconds after the cue first reaches the stage before the tell starts.
    var delay: Double
    var token: Int
    /// Debug screenshots: repeat the tell instead of playing it once.
    var loops = false
}

/// What the body-language feature asks of the stage: hold a close-up on a figure, and maybe play a tell on it.
struct BodyLanguageStage: Hashable, Sendable {
    var closeUp: SuspectID?
    var cue: MicroTellCue?
    /// Points at the bottom of the view the close-up should keep the face clear of (the watch bar).
    var reservedBottom: Float = 0

    static let off = BodyLanguageStage()
}

enum MicroExpression {
    /// Length of one tell, in seconds.
    static let duration: Double = 1.1
    /// Pause between repeats when a debug cue loops.
    static let loopGap: Double = 0.6

    /// Time into the current play of a cue, or nil when nothing should play at `elapsed` seconds after the
    /// cue arrived.
    static func localTime(elapsed: Double, cue: MicroTellCue) -> Double? {
        let t = elapsed - cue.delay
        guard t >= 0 else { return nil }
        if cue.loops {
            let period = duration + loopGap
            let local = t - period * (t / period).rounded(.down)
            return local < duration ? local : nil
        }
        return t < duration ? t : nil
    }

    /// Envelope: quick attack, a hold, then a softer release. 0 outside `0..<duration`.
    static func envelope(_ t: Double) -> Float {
        guard t >= 0, t < duration else { return 0 }
        let attack = 0.16, release = 0.4
        if t < attack { return smooth(Float(t / attack)) }
        if t > duration - release { return smooth(Float((duration - t) / release)) }
        return 1
    }

    /// The additive pose of a tell at `t` seconds into it, for a figure with `rig`. Zero outside the tell.
    static func pose(_ kind: MicroTellKind, at t: Double, rig: FigureRig) -> FigurePose {
        let k = envelope(t)
        guard k > 0 else { return FigurePose(joints: [:]) }
        var p = FigurePose(joints: [:])
        let r = rig.headRadius
        let tau = 2 * Float.pi
        let tf = Float(t)
        switch kind {
        case .eyeDart:
            // Eyes flick to the side and back twice, the head follows a little late, brows pinch.
            let dart = Float(sin(tau * 2.2 * tf)) >= 0 ? Float(1) : -0.55
            let side = 0.3 * r * k * dart
            p[.eyeL] = .init(offset: [side, 0.02 * r * k, 0], euler: .zero, scale: [1, 1 - 0.18 * k, 1])
            p[.eyeR] = .init(offset: [side, 0.02 * r * k, 0], euler: .zero, scale: [1, 1 - 0.18 * k, 1])
            p[.head] = .init(offset: .zero, euler: [0, 0.22 * k * dart, 0], scale: .one)
            p[.browL] = .init(offset: [0, -0.008 * k, 0], euler: [0, 0, 0.12 * k], scale: .one)
            p[.browR] = .init(offset: [0, -0.008 * k, 0], euler: [0, 0, -0.12 * k], scale: .one)
        case .handFidget:
            // The free hand comes up towards the collar and rubs in small fast circles; the eyes drop.
            let hand = rig.freeHand
            let side: Float = hand == .handL ? 1 : -1
            let target = SIMD3<Float>(side * 0.08, rig.neck - 0.10, rig.bodyRadius * 0.85)
            let lift = (target - rig.restPosition(hand)) * k
            let w = tau * 4.5 * tf
            let rub = SIMD3<Float>(cos(w), sin(w), 0) * 0.018 * k
            p[hand] = .init(offset: lift + rub, euler: [0, 0, side * 0.4 * k], scale: .one)
            p[.head] = .init(offset: .zero, euler: [0.14 * k, -side * 0.08 * k, 0], scale: .one)
            p[.eyeL] = .init(offset: [0, -0.06 * r * k, 0], euler: .zero, scale: [1, 1 - 0.3 * k, 1])
            p[.eyeR] = .init(offset: [0, -0.06 * r * k, 0], euler: .zero, scale: [1, 1 - 0.3 * k, 1])
            if hand == rig.propHand { p[.prop] = p[hand] }
        case .postureShift:
            // Weight moves to one side and the shoulders square up, then a sway back.
            let sway = Float(sin(tau * 0.9 * tf))
            p[.root] = .init(offset: [0.05 * k * sway, 0, -0.03 * k], euler: [0, 0, -0.05 * k * sway], scale: .one)
            p[.body] = .init(offset: .zero, euler: [-0.06 * k, 0.12 * k * sway, 0.04 * k * sway],
                             scale: [1 - 0.02 * k, 1 + 0.035 * k, 1 - 0.02 * k])
            p[.head] = .init(offset: .zero, euler: [-0.05 * k, -0.1 * k * sway, 0], scale: .one)
            p[.handL] = .init(offset: [0, -0.04 * k, 0], euler: .zero, scale: .one)
            p[.handR] = .init(offset: [0, -0.04 * k, 0], euler: .zero, scale: .one)
            p[.prop] = p[rig.propHand]
        }
        return p
    }

    // MARK: Close-up

    /// The box a close-up frames: head and shoulders of a figure whose rest bounds are `figure`.
    static func closeUpBox(figure: SceneLayout.Box) -> SceneLayout.Box {
        let top = figure.center.y + figure.size.y / 2
        let height: Float = 0.72
        let width = max(min(figure.size.x, 0.8), 0.6)
        return .init(center: [figure.center.x, top - height / 2 + 0.02, figure.center.z],
                     size: [width, height, 0.4])
    }

    /// A tight, slightly low and turned shot on the face and hands, framed in the uncovered part of the view.
    static func closeUpShot(for suspect: SuspectID, layout: SceneLayout, aspect: Float,
                            covered: ShotPlanner.Covered) -> CameraShot? {
        guard let figure = layout.suspects[suspect] else { return nil }
        return ShotPlanner.frame([closeUpBox(figure: figure)], yaw: ShotPlanner.radians(10),
                                 pitch: ShotPlanner.radians(3), fov: 26, aspect: aspect, covered: covered,
                                 margin: 0.05)
    }

    private static func smooth(_ u: Float) -> Float {
        let u = min(max(u, 0), 1)
        return u * u * (3 - 2 * u)
    }
}
