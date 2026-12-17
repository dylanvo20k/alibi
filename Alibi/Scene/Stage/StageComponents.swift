// Scene/Stage/StageComponents.swift
import Foundation
import RealityKit
import simd

/// Marks an entity the player can tap. Picking walks up to the nearest ancestor carrying one.
struct InteractableComponent: Component {
    var target: SceneTarget
}

/// Acting state of one figure. Read and written each frame by `FigureAnimationSystem`.
struct FigureComponent: Component {
    var suspect: SuspectID
    /// The figure's proportions and habit, looked up once when the figure is realized.
    var rig: FigureRig = .standard
    var rest: [FigureJoint: Transform]
    var joints: [FigureJoint: Entity]
    var current: FigurePose
    var mood: Mood = .calm
    var activity: Activity = .idle
    var subdued = false
    var lastPulse: Double = -100
    var caughtStartedAt: Double = -100
    var clock: Double = 0
    /// Phase offset so figures do not breathe in sync.
    var phaseOffset: Double = 0
}

/// The blueprint's light description, kept on the light entity so the rig can find and scale it.
struct LightRoleComponent: Component {
    var spec: LightSpec
}

/// A sparkle over an undiscovered evidence prop.
struct GlintComponent: Component {
    var phase: Double
}

/// Shared switches read by the figure system (one stage per app).
@MainActor enum StageClock {
    static var frozen = false
    static var reduceMotion = false
}

@MainActor enum StageRegistration {
    private static var done = false
    static func registerAll() {
        guard !done else { return }
        done = true
        InteractableComponent.registerComponent()
        FigureComponent.registerComponent()
        GlintComponent.registerComponent()
        LightRoleComponent.registerComponent()
        FigureAnimationSystem.registerSystem()
    }
}

/// Pure pose maths shared by the system and the tests.
enum PoseMath {
    static func rotation(euler: SIMD3<Float>) -> simd_quatf {
        simd_quatf(angle: euler.y, axis: [0, 1, 0])
            * simd_quatf(angle: euler.x, axis: [1, 0, 0])
            * simd_quatf(angle: euler.z, axis: [0, 0, 1])
    }

    /// Additive combination: offsets and eulers add, scales multiply.
    static func add(_ a: FigurePose.JointPose, _ b: FigurePose.JointPose) -> FigurePose.JointPose {
        .init(offset: a.offset + b.offset, euler: a.euler + b.euler, scale: a.scale * b.scale)
    }

    static func add(_ a: FigurePose, _ b: FigurePose) -> FigurePose {
        var joints = a.joints
        for (joint, pose) in b.joints {
            joints[joint] = add(joints[joint] ?? .init(), pose)
        }
        return FigurePose(joints: joints)
    }

    static func apply(_ pose: FigurePose.JointPose, to rest: Transform) -> Transform {
        Transform(scale: rest.scale * pose.scale,
                  rotation: rest.rotation * rotation(euler: pose.euler),
                  translation: rest.translation + pose.offset)
    }

    static let zero = FigurePose(joints: [:])
}

/// The one-shot recoil of the caught beat, additive on top of the resting pose.
/// 0...0.25 s: hop back 12 cm with squash and stretch, hands fly up, eyes widen.
/// 0.25...0.6 s: settles back to zero. The slump is the `.caught` resting pose.
enum CaughtBeat {
    static let duration: Double = 0.6
    static let recoil: Double = 0.25

    static func pose(at t: Double) -> FigurePose {
        guard t >= 0, t < duration else { return PoseMath.zero }
        // Envelope rises fast to 1 at `recoil`, then eases back to 0 at `duration`.
        let k: Float
        if t < recoil {
            let u = Float(t / recoil)
            k = u * u * (3 - 2 * u)
        } else {
            let u = Float((t - recoil) / (duration - recoil))
            k = 1 - u * u * (3 - 2 * u)
        }
        // Squash early, stretch at the top of the hop.
        let hop = Float(sin(min(t / recoil, 1) * .pi))
        let squash: Float = t < recoil * 0.4 ? -0.06 : 0.05
        var joints: [FigureJoint: FigurePose.JointPose] = [:]
        joints[.root] = .init(offset: [0, 0.06 * hop * k, -0.12 * k], euler: [-0.12 * k, 0, 0], scale: .one)
        joints[.body] = .init(offset: .zero, euler: .zero,
                              scale: [1 - squash * 0.5 * k, 1 + squash * k, 1 - squash * 0.5 * k])
        joints[.handL] = .init(offset: [-0.05 * k, 0.28 * k, 0.04 * k], euler: [0, 0, 0.5 * k], scale: .one)
        joints[.handR] = .init(offset: [0.05 * k, 0.28 * k, 0.04 * k], euler: [0, 0, -0.5 * k], scale: .one)
        joints[.eyeL] = .init(offset: .zero, euler: .zero, scale: .one * (1 + 0.4 * k))
        joints[.eyeR] = .init(offset: .zero, euler: .zero, scale: .one * (1 + 0.4 * k))
        joints[.browL] = .init(offset: [0, 0.03 * k, 0], euler: .zero, scale: .one)
        joints[.browR] = .init(offset: [0, 0.03 * k, 0], euler: .zero, scale: .one)
        return FigurePose(joints: joints)
    }
}
