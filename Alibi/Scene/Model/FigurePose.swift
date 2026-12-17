// Scene/Model/FigurePose.swift
// Pose tables, blending and oscillators for the figures (PLAN-3D 3.4). Pure maths.
import Foundation
import simd

/// Proportions shared by `FigureBuilder` (meshes and joint rest positions) and the pose tables (hand targets).
/// Body space: origin at the feet, +Y up, the figure faces +Z, its left hand is at +X. A rig is a pure function
/// of the figure's look (`FigureSpec(look:)`); a figure's `heightScale` is applied to the whole rig node, so
/// rigs stay in unscaled body space.
struct FigureRig: Hashable, Sendable {
    /// The evasive gesture (PLAN-GAME 4.3).
    enum Habit: String, CaseIterable, Hashable, Sendable {
        case glasses, keys, bowTie, wringHands, checkWatch, smoothHair
    }

    var height: Float
    var headRadius: Float
    /// Body-space height of the head joint (the neck pivot).
    var neck: Float
    /// Widest body radius, used for hand clearance.
    var bodyRadius: Float
    var handRadius: Float
    /// Rest position of the left hand in body space; the right hand is mirrored in x.
    var handRest: SIMD3<Float>
    /// The hand that holds the figure's prop.
    var propHand: FigureJoint
    /// Rest position of the prop joint in body space.
    var propRest: SIMD3<Float>
    var habit: Habit

    /// Head-joint-space height of the head centre.
    var headCenter: Float { headRadius * 0.92 }
    var freeHand: FigureJoint { propHand == .handL ? .handR : .handL }

    /// Rest translation of a joint relative to its parent joint.
    func restPosition(_ joint: FigureJoint) -> SIMD3<Float> {
        let r = headRadius
        switch joint {
        case .root, .body: return .zero
        case .head: return [0, neck, 0]
        case .eyeL: return [0.34 * r, headCenter + 0.10 * r, 0.93 * r]
        case .eyeR: return [-0.34 * r, headCenter + 0.10 * r, 0.93 * r]
        case .browL: return [0.36 * r, headCenter + 0.40 * r, 0.88 * r]
        case .browR: return [-0.36 * r, headCenter + 0.40 * r, 0.88 * r]
        case .handL: return handRest
        case .handR: return [-handRest.x, handRest.y, handRest.z]
        case .prop: return propRest
        }
    }

    /// Body-space position of the head centre.
    var headCentreInBody: SIMD3<Float> { [0, neck + headCenter, 0] }

    /// A plain mid-height rig for figures nobody registered (test cards, unknown suspects).
    static let standard = FigureRig(height: 1.65, headRadius: 0.24, neck: 1.22, bodyRadius: 0.30, handRadius: 0.072,
                                    handRest: [0.33, 0.72, 0.07], propHand: .handR, propRest: [-0.33, 0.72, 0.1],
                                    habit: .bowTie)

    /// The rig the builder registered for a suspect (most recent build first), else `standard`.
    static func rig(for suspect: SuspectID, caseID: String? = nil) -> FigureRig {
        FigureRigs.shared.rig(for: suspect, caseID: caseID) ?? .standard
    }
}

/// The rigs of every figure the diorama builder has made, by case and suspect. The blueprint carries only the
/// node tree, so the stage looks a figure's rig up here once, when it realizes the figure. Rigs are a pure
/// function of the look, so registering the same figure twice writes the same value.
final class FigureRigs: @unchecked Sendable {
    static let shared = FigureRigs()

    private let lock = NSLock()
    private var byCase: [String: [SuspectID: FigureRig]] = [:]
    private var latest: [SuspectID: FigureRig] = [:]

    func register(_ rig: FigureRig, for suspect: SuspectID, caseID: String) {
        lock.lock()
        defer { lock.unlock() }
        byCase[caseID, default: [:]][suspect] = rig
        latest[suspect] = rig
    }

    /// The case's rig for the suspect; without a case (or an unknown one), the most recently registered.
    func rig(for suspect: SuspectID, caseID: String?) -> FigureRig? {
        lock.lock()
        defer { lock.unlock() }
        if let caseID, let rig = byCase[caseID]?[suspect] { return rig }
        return latest[suspect]
    }
}

extension FigurePose {
    /// All ten joints at their rest transform.
    static var identity: FigurePose {
        FigurePose(joints: Dictionary(uniqueKeysWithValues: FigureJoint.allCases.map { ($0, JointPose()) }))
    }

    subscript(_ joint: FigureJoint) -> JointPose {
        get { joints[joint] ?? JointPose() }
        set { joints[joint] = newValue }
    }

    // MARK: Resting pose

    /// The resting pose of a registered suspect (see `FigureRigs`).
    static func resting(mood: Mood, activity: Activity, suspect: SuspectID, subdued: Bool) -> FigurePose {
        resting(mood: mood, activity: activity, rig: FigureRig.rig(for: suspect), subdued: subdued)
    }

    static func resting(mood: Mood, activity: Activity, rig: FigureRig, subdued: Bool) -> FigurePose {
        var p = FigurePose.identity
        let deg: Float = .pi / 180
        let free = rig.freeHand
        let headC = rig.headCentreInBody
        let r = rig.headRadius

        func handTo(_ hand: FigureJoint, _ target: SIMD3<Float>) {
            p[hand].offset = target - rig.restPosition(hand)
        }

        switch mood {
        case .calm:
            break
        case .evasive:
            p[.body].euler = [-6 * deg, 25 * deg, 0]
            p[.head].euler = [0, 20 * deg, 0]
            p[.browL].offset = [0, -0.012, 0]
            p[.browR].offset = [0, -0.012, 0]
            p[.eyeL].scale = [1, 0.8, 1]
            p[.eyeR].scale = [1, 0.8, 1]
            let side: Float = free == .handL ? 1 : -1
            switch rig.habit {
            case .glasses:
                handTo(free, headC + [side * 0.6 * r, 0.1 * r, 0.95 * r])
            case .keys:
                handTo(free, [side * (rig.bodyRadius - 0.04), rig.handRest.y - 0.02, rig.bodyRadius * 0.75])
                p[.head].euler = [24 * deg, 14 * deg * side, 0]
            case .bowTie:
                handTo(free, [side * 0.05, rig.neck - 0.03, 0.19])
            case .wringHands:
                // Both hands knot together in front of the waist; the head drops a little.
                let y = rig.handRest.y + 0.04
                let z = rig.bodyRadius + rig.handRadius * 0.7
                handTo(.handL, [0.045, y, z])
                handTo(.handR, [-0.045, y, z])
                p[.head].euler.x += 10 * deg
            case .checkWatch:
                // The free wrist comes up in front of the chest and the head turns down to it.
                handTo(free, [side * 0.1, rig.neck - 0.28, rig.bodyRadius + 0.08])
                p[.head].euler = [20 * deg, 12 * deg * side, 0]
            case .smoothHair:
                // The free hand runs over the side of the head.
                handTo(free, headC + [side * 0.95 * r, 0.35 * r, -0.15 * r])
                p[.head].euler.z = -8 * deg * side
            }
        case .nervous:
            p[.body].scale = [1.02, 0.96, 1.02]
            p[.head].euler = [4 * deg, 0, 0]
            let y = rig.handRest.y + 0.08
            let z = rig.bodyRadius + rig.handRadius * 0.6
            handTo(.handL, [0.065, y, z])
            handTo(.handR, [-0.065, y, z])
            p[.browL].offset = [0, 0.012, 0]
            p[.browR].offset = [0, 0.012, 0]
            p[.browL].euler = [0, 0, -15 * deg]
            p[.browR].euler = [0, 0, 15 * deg]
            p[.eyeL].scale = SIMD3(repeating: 1.15)
            p[.eyeR].scale = SIMD3(repeating: 1.15)
        case .caught:
            p[.body].euler = [10 * deg, 0, 0]
            p[.body].scale = [1.01, 0.98, 1.01]
            p[.head].euler = [18 * deg, 0, 0]
            p[.handL].offset = [-0.04, -0.12, 0.02]
            p[.handR].offset = [0.04, -0.12, 0.02]
            p[.browL].offset = [0, 0.006, 0]
            p[.browR].offset = [0, 0.006, 0]
            p[.browL].euler = [0, 0, -12 * deg]
            p[.browR].euler = [0, 0, 12 * deg]
            p[.eyeL].scale = SIMD3(repeating: 1.05)
            p[.eyeR].scale = SIMD3(repeating: 1.05)
        }

        if subdued && mood != .caught {
            p[.body].euler.x += 3 * deg
            p[.head].euler.x += 7 * deg
            p[.browL].offset.y -= 0.006
            p[.browR].offset.y -= 0.006
        }

        switch activity {
        case .idle:
            break
        case .listening:
            p[.body].euler.x += 3 * deg
        case .thinking:
            p[.head].euler.z += 10 * deg
            let side: Float = free == .handL ? 1 : -1
            handTo(free, headC + [side * 0.25 * r, -1.05 * r, 0.8 * r])
        case .talking:
            p[.body].euler.x += 2 * deg
            p[.handL].offset.y += 0.04
            p[.handR].offset.y += 0.04
        }

        // The prop stays in its hand.
        p[.prop].offset = p[rig.propHand].offset
        return p
    }

    // MARK: Blending

    static func blend(_ a: FigurePose, _ b: FigurePose, t: Float) -> FigurePose {
        let t = t.isNaN ? 0 : min(max(t, 0), 1)
        let s = 1 - t
        var out = FigurePose(joints: [:])
        for joint in Set(a.joints.keys).union(b.joints.keys) {
            let x = a[joint], y = b[joint]
            out.joints[joint] = JointPose(offset: x.offset * s + y.offset * t,
                                          euler: x.euler * s + y.euler * t,
                                          scale: x.scale * s + y.scale * t)
        }
        return out
    }

    // MARK: Oscillators

    /// Smooth bump of height 1 centred on `centre`, zero outside `centre ± halfWidth`.
    static func bump(_ phase: Float, centre: Float, halfWidth: Float) -> Float {
        let d = abs(phase - centre)
        guard d < halfWidth else { return 0 }
        return 0.5 * (1 + cos(.pi * d / halfWidth))
    }

    static func motion(mood: Mood, activity: Activity, t: Float, talkEnergy: Float, reduceMotion: Bool) -> FigurePose {
        let k: Float = reduceMotion ? 0.5 : 1
        let energy = min(max(talkEnergy.isNaN ? 0 : talkEnergy, 0), 1)
        let tau = 2 * Float.pi
        func wave(_ hz: Float) -> Float { sin(tau * hz * t) }
        func phase(_ period: Float) -> Float { t - period * (t / period).rounded(.down) }
        var p = FigurePose.identity

        // Breathing and idle sway.
        let breath: (amp: Float, hz: Float) = switch mood {
        case .calm: (0.012, 0.25)
        case .evasive: (0.012, 0.3)
        case .nervous: (0.008, 0.9)
        case .caught: (0.022, 0.18)
        }
        p[.body].scale.y = 1 + k * breath.amp * wave(breath.hz)
        p[.body].euler.z = k * 0.012 * wave(0.11)

        // Blink: a short closing bump in the middle of each cycle (zero at t = 0).
        let blinkPeriod: Float = mood == .nervous ? 2.2 : 4
        let blink = bump(phase(blinkPeriod), centre: blinkPeriod / 2, halfWidth: 0.08)
        p[.eyeL].scale.y = 1 - k * 0.85 * blink
        p[.eyeR].scale.y = 1 - k * 0.85 * blink

        var hand = SIMD3<Float>.zero
        switch mood {
        case .calm:
            break
        case .evasive:
            // Glance back towards the camera every 2.5 s, then away again.
            p[.head].euler.y = -k * 0.5 * bump(phase(2.5), centre: 1.25, halfWidth: 0.45)
        case .nervous:
            let w = tau * 1.6 * t
            hand += k * 0.012 * SIMD3(sin(w), 0, 1 - cos(w))
            p[.body].euler.z += k * 0.006 * wave(9)
            p[.head].euler.z = k * 0.01 * wave(7)
        case .caught:
            p[.head].euler.x = k * 0.03 * wave(0.18)
        }

        switch activity {
        case .idle:
            break
        case .listening:
            p[.head].euler.x += k * 0.03 * wave(0.5)
        case .thinking:
            p[.head].euler.z += k * 0.025 * wave(0.3)
        case .talking:
            p[.head].euler.x += k * 0.07 * energy * wave(3.2)
            hand.y += k * 0.025 * energy * abs(wave(2.4))
        }

        p[.handL].offset = hand
        p[.handR].offset = hand
        p[.prop].offset = hand
        return p
    }
}
