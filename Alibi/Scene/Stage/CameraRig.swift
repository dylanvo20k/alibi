// Scene/Stage/CameraRig.swift
import Foundation
import RealityKit
import simd

/// Pure interpolation between shots, shared with the tests.
enum ShotTween {
    static func smootherstep(_ x: Float) -> Float {
        let t = min(max(x, 0), 1)
        return t * t * t * (t * (t * 6 - 15) + 10)
    }

    static func mix(_ a: CameraShot, _ b: CameraShot, _ t: Float) -> CameraShot {
        // Shortest way round for yaw.
        var dyaw = b.yaw - a.yaw
        while dyaw > .pi { dyaw -= 2 * .pi }
        while dyaw < -.pi { dyaw += 2 * .pi }
        return CameraShot(target: simd_mix(a.target, b.target, .init(repeating: t)),
                          yaw: a.yaw + dyaw * t,
                          pitch: a.pitch + (b.pitch - a.pitch) * t,
                          distance: a.distance + (b.distance - a.distance) * t,
                          fieldOfViewDegrees: a.fieldOfViewDegrees + (b.fieldOfViewDegrees - a.fieldOfViewDegrees) * t)
    }
}

/// Owns the camera entity and moves it between authored shots.
@MainActor final class CameraRig {
    private(set) var camera: Entity
    static let moveDuration: Double = 0.6

    private(set) var live: CameraShot
    private var from: CameraShot
    private var to: CameraShot
    private var elapsed: Double = 0
    private var punchElapsed: Double = 10
    private var shakeEnabled = true
    private var clock: Double = 0
    /// Slow drift for the judging phase and the title turntable feel.
    var drift: Float = 0

    var isSettled: Bool { elapsed >= Self.moveDuration && punchElapsed >= 0.6 }
    var destination: CameraShot { to }

    init(initial: CameraShot) {
        camera = Entity()
        camera.name = "stage.camera"
        camera.components.set(PerspectiveCameraComponent(near: 0.05, far: 200,
                                                         fieldOfViewInDegrees: initial.fieldOfViewDegrees,
                                                         fieldOfViewOrientation: .vertical))
        live = initial
        from = initial
        to = initial
        elapsed = Self.moveDuration
        write(initial)
    }

    /// A fresh camera entity for a new host view. A camera entity that already drove one RealityView is not
    /// picked up by the next one (observed in the simulator), so each host gets its own. The rig keeps
    /// driving its current camera until `use(_:)` hands it this one.
    func makeCameraForNewHost() -> Entity {
        let fresh = Entity()
        fresh.name = "stage.camera"
        fresh.components.set(PerspectiveCameraComponent(near: 0.05, far: 200,
                                                        fieldOfViewInDegrees: (rendered ?? live).fieldOfViewDegrees,
                                                        fieldOfViewOrientation: .vertical))
        return fresh
    }

    /// Drives `entity` from now on (the host that owns the stage changed).
    func use(_ entity: Entity) {
        guard entity !== camera else { return }
        camera = entity
        write(rendered ?? live)
    }

    /// Starts a move from wherever the camera is now. `cut` jumps.
    func go(to shot: CameraShot, cut: Bool) {
        guard shot != to || cut else { return }
        from = live
        to = shot
        elapsed = cut ? Self.moveDuration : 0
        if cut {
            live = shot
            write(shot)
        }
    }

    /// Camera punch-in of 8% with a short shake (the caught beat).
    func punch(shake: Bool) {
        punchElapsed = 0
        shakeEnabled = shake
    }

    func tick(dt: Double) {
        clock += dt
        if elapsed < Self.moveDuration {
            elapsed = min(elapsed + dt, Self.moveDuration)
            live = ShotTween.mix(from, to, ShotTween.smootherstep(Float(elapsed / Self.moveDuration)))
        } else {
            live = to
        }
        var shot = live
        if drift > 0 {
            shot.yaw += drift * Float(sin(clock * 0.25)) * 0.06
        }
        if punchElapsed < 0.6 {
            punchElapsed += dt
            let u = Float(min(punchElapsed / 0.35, 1))
            let k = u < 0.3 ? u / 0.3 : 1 - (u - 0.3) / 0.7
            shot.fieldOfViewDegrees *= 1 - 0.08 * max(k, 0)
            if shakeEnabled, punchElapsed < 0.3 {
                let a = Float(1 - punchElapsed / 0.3) * 0.006
                shot.yaw += a * Float(sin(clock * 83))
                shot.pitch += a * Float(cos(clock * 71))
            }
        }
        write(shot)
        rendered = shot
    }

    /// The shot actually drawn this frame (with punch, shake and drift). Picking uses it.
    private(set) var rendered: CameraShot?

    private func write(_ shot: CameraShot) {
        camera.transform = Transform(scale: .one,
                                     rotation: ShotPlanner.orientation(yaw: shot.yaw, pitch: shot.pitch),
                                     translation: ShotPlanner.cameraPosition(shot))
        if var component = camera.components[PerspectiveCameraComponent.self],
           component.fieldOfViewInDegrees != shot.fieldOfViewDegrees {
            component.fieldOfViewInDegrees = shot.fieldOfViewDegrees
            camera.components.set(component)
        }
    }

    /// World ray through a point in view coordinates.
    func ray(through point: SIMD2<Float>, viewSize: SIMD2<Float>) -> (origin: SIMD3<Float>, direction: SIMD3<Float>) {
        let shot = rendered ?? live
        let ndc = ShotPlanner.ndc(viewPoint: point, viewSize: viewSize)
        return ShotPlanner.ray(throughNDC: ndc, shot: shot, aspect: viewSize.x / max(viewSize.y, 1))
    }

    func project(_ world: SIMD3<Float>, viewSize: SIMD2<Float>) -> SIMD2<Float>? {
        let shot = rendered ?? live
        guard let ndc = ShotPlanner.project(world, shot: shot, aspect: viewSize.x / max(viewSize.y, 1)) else { return nil }
        return ShotPlanner.viewPoint(ndc: ndc, viewSize: viewSize)
    }
}
