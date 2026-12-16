// Scene/Stage/MicroExpressionStage.swift
import Foundation
import RealityKit
import simd

/// A tell playing on one figure. Added by `MicroExpressionStage.apply`, removed when it has played.
struct MicroExpressionComponent: Component {
    var cue: MicroTellCue
    var rig: FigureRig
    var elapsed: Double = 0
}

/// Runs after the figure system and layers the tell on top of the pose it just wrote.
struct MicroExpressionSystem: System {
    static let query = EntityQuery(where: .has(MicroExpressionComponent.self) && .has(FigureComponent.self))
    static var dependencies: [SystemDependency] { [.after(FigureAnimationSystem.self)] }

    init(scene: RealityKit.Scene) {}

    mutating func update(context: SceneUpdateContext) {
        let frozen = StageClock.frozen
        let reduceMotion = StageClock.reduceMotion
        let dt = min(max(context.deltaTime, 0), 0.1)
        for entity in context.entities(matching: Self.query, updatingSystemWhen: .rendering) {
            guard var tell = entity.components[MicroExpressionComponent.self],
                  let figure = entity.components[FigureComponent.self] else { continue }
            if !frozen { tell.elapsed += dt }
            // Frozen screenshots show the tell at its peak.
            let local = frozen ? tell.cue.delay + 0.4 : tell.elapsed
            if let t = MicroExpression.localTime(elapsed: local, cue: tell.cue) {
                var pose = MicroExpression.pose(tell.cue.kind, at: t, rig: tell.rig)
                if reduceMotion { pose = FigurePose.blend(PoseMath.zero, pose, t: 0.6) }
                Self.layer(pose, onto: figure)
            }
            let finished = !tell.cue.loops && tell.elapsed > tell.cue.delay + MicroExpression.duration
            if finished {
                entity.components.remove(MicroExpressionComponent.self)
            } else {
                entity.components.set(tell)
            }
        }
    }

    /// Composes an additive pose onto the joint transforms the figure system set this frame.
    @MainActor static func layer(_ pose: FigurePose, onto figure: FigureComponent) {
        for (joint, delta) in pose.joints {
            guard let entity = figure.joints[joint] else { continue }
            var t = entity.transform
            t.translation += delta.offset
            t.rotation = t.rotation * PoseMath.rotation(euler: delta.euler)
            t.scale *= delta.scale
            entity.transform = t
        }
    }
}

/// Applies the body-language part of the stage options: which figure gets a tell, and the close-up.
@MainActor enum MicroExpressionStage {
    private static var registered = false

    static func register() {
        guard !registered else { return }
        registered = true
        MicroExpressionComponent.registerComponent()
        MicroExpressionSystem.registerSystem()
    }

    /// Starts a tell when a new cue arrives; clears tells from figures that no longer have one.
    static func apply(_ new: BodyLanguageStage, old: BodyLanguageStage, figures: [SuspectID: Entity]) {
        register()
        for (id, entity) in figures {
            let wanted = new.closeUp == id ? new.cue : nil
            let had = old.closeUp == id ? old.cue : nil
            guard let wanted else {
                entity.components.remove(MicroExpressionComponent.self)
                continue
            }
            guard wanted != had else { continue }
            entity.components.set(MicroExpressionComponent(cue: wanted, rig: FigureRig.rig(for: id)))
            StageDebug.emit("ALIBI_TELL \(id.rawValue) \(wanted.kind.rawValue) delay=\(wanted.delay)")
        }
    }

    /// The close-up shot, when the snapshot is already on that suspect.
    static func shot(for snapshot: SceneSnapshot, stage: BodyLanguageStage, layout: SceneLayout,
                     viewSize: SIMD2<Float>, covered: ShotPlanner.Covered) -> CameraShot? {
        guard let id = stage.closeUp, snapshot.focus == .suspect(id) else { return nil }
        var covered = covered
        covered.bottom += stage.reservedBottom / max(viewSize.y, 1)
        return MicroExpression.closeUpShot(for: id, layout: layout, aspect: viewSize.x / max(viewSize.y, 1),
                                           covered: covered)
    }
}
