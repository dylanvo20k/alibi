// Scene/Stage/FigureAnimationSystem.swift
import Foundation
import RealityKit
import simd

/// Eases every figure toward its target pose and layers the oscillators and the caught beat on top.
/// Mood changes can interrupt each other at any time: blending always continues from the live pose.
struct FigureAnimationSystem: System {
    static let query = EntityQuery(where: .has(FigureComponent.self))
    /// Time constant of the pose blend: about 95% of the way in 0.4 s.
    static let blendTau: Double = 0.4 / 3
    static let talkDecay: Double = 0.35

    init(scene: RealityKit.Scene) {}

    mutating func update(context: SceneUpdateContext) {
        let frozen = StageClock.frozen
        let reduceMotion = StageClock.reduceMotion
        let dt = min(max(context.deltaTime, 0), 0.1)
        for entity in context.entities(matching: Self.query, updatingSystemWhen: .rendering) {
            guard var figure = entity.components[FigureComponent.self] else { continue }
            Self.step(&figure, dt: dt, frozen: frozen, reduceMotion: reduceMotion)
            entity.components.set(figure)
        }
    }

    /// One frame for one figure. Writes joint transforms.
    @MainActor static func step(_ figure: inout FigureComponent, dt: Double, frozen: Bool, reduceMotion: Bool) {
        let target = FigurePose.resting(mood: figure.mood, activity: figure.activity,
                                        suspect: figure.suspect, subdued: figure.subdued)
        let final: FigurePose
        if frozen {
            figure.current = target
            let motion = FigurePose.motion(mood: figure.mood, activity: figure.activity, t: 0,
                                           talkEnergy: 0, reduceMotion: reduceMotion)
            final = PoseMath.add(target, motion)
        } else {
            figure.clock += dt
            let k = Float(1 - exp(-dt / blendTau))
            figure.current = FigurePose.blend(figure.current, target, t: k)
            let energy = Float(exp(-max(figure.clock - figure.lastPulse, 0) / talkDecay))
            let motion = FigurePose.motion(mood: figure.mood, activity: figure.activity,
                                           t: Float(figure.clock + figure.phaseOffset),
                                           talkEnergy: energy, reduceMotion: reduceMotion)
            let beat = CaughtBeat.pose(at: figure.clock - figure.caughtStartedAt)
            final = PoseMath.add(PoseMath.add(figure.current, motion), beat)
        }
        for (joint, entity) in figure.joints {
            guard let rest = figure.rest[joint] else { continue }
            entity.transform = PoseMath.apply(final.joints[joint] ?? .init(), to: rest)
        }
    }
}
