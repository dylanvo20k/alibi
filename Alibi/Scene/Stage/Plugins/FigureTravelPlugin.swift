// Scene/Stage/Plugins/FigureTravelPlugin.swift
// SF2 Face to Face: the visitor hops along an arc to the host's guest spot and home again (a cross-fade under
// Reduce Motion, or when no clear route exists). Owned by INT.
//
// Positions are planned in layout space (`FaceToFaceStaging`) and converted through the diorama root's rest
// transform into each figure's parent space, so the turntable never skews a trip.
import Foundation
import RealityKit
import simd

@MainActor final class FigureTravelPlugin: StagePlugin {
    /// Half of a cross-fade (out, then in).
    nonisolated static let fadeHalf: Float = 0.2

    private struct Figure {
        let entity: Entity
        let restTransform: Transform
        let homeFeet: SIMD3<Float>
        /// Entity origin minus feet, in layout space.
        let offset: SIMD3<Float>
        let restYaw: Float
        let room: RoomID?
        let homeParent: Entity?
    }

    private struct Trip {
        enum Style { case hop(FaceToFaceStaging.Route), fade(from: SIMD3<Float>, to: SIMD3<Float>) }
        var style: Style
        var elapsed: Float = 0
        /// The host the figure is visiting at the end of the trip; nil when it goes home.
        var host: SuspectID?
        var finalYaw: Float
        var duration: Float {
            switch style {
            case .hop(let route): route.duration
            case .fade: 2 * FigureTravelPlugin.fadeHalf
            }
        }
    }

    private var scene: RealizedScene?
    private var layout: SceneLayout?
    private var figures: [SuspectID: Figure] = [:]
    /// Where each travelling or visiting figure's feet are now (layout space).
    private var positions: [SuspectID: SIMD3<Float>] = [:]
    private var visiting: [SuspectID: SuspectID] = [:]
    private var trips: [SuspectID: Trip] = [:]
    private var reduceMotion = false
    /// layout space -> diorama root's local space (the inverse of its rest transform).
    private var dioramaFromLayout = matrix_identity_float4x4

    func attach(to scene: RealizedScene, layout: SceneLayout) {
        self.scene = scene
        self.layout = layout
        dioramaFromLayout = scene.dioramaRoot.transformMatrix(relativeTo: scene.root).inverse
        for (target, entity) in scene.interactables {
            guard case .suspect(let id) = target, let feet = FaceToFaceStaging.feet(of: id, in: layout) else { continue }
            let origin = entity.position(relativeTo: scene.root)
            let forward = entity.convert(direction: [0, 0, 1], to: scene.root)
            figures[id] = Figure(entity: entity, restTransform: entity.transform, homeFeet: feet,
                                 offset: origin - feet, restYaw: atan2(forward.x, forward.z),
                                 room: layout.suspectRoom[id], homeParent: entity.parent)
        }
    }

    func apply(old: SceneSnapshot?, new: SceneSnapshot, options: StageOptions) {
        guard let layout else { return }
        reduceMotion = options.reduceMotion
        for (id, figure) in figures {
            let target = new.suspects[id]?.visiting
            guard target != visiting[id] else { continue }
            visiting[id] = target
            startTrip(id, figure, to: target, layout: layout)
            if options.frozen { finish(id) }
        }
    }

    #if DEBUG
    /// Debug only: `-AlibiTravelSlowdown <factor>` plays trips slower, so a hop can be captured mid-air.
    private static let slowdown: Float = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.lastIndex(of: "-AlibiTravelSlowdown"), index + 1 < arguments.count,
              let value = Float(arguments[index + 1]), value >= 1 else { return 1 }
        return value
    }()
    #else
    private static let slowdown: Float = 1
    #endif

    func update(deltaTime: Float) {
        guard !trips.isEmpty else { return }
        for id in Array(trips.keys) {
            guard var trip = trips[id], let figure = figures[id] else { continue }
            trip.elapsed += deltaTime / Self.slowdown
            trips[id] = trip
            if trip.elapsed >= trip.duration {
                finish(id)
                continue
            }
            switch trip.style {
            case .hop(let route):
                let (feet, direction) = route.sample(at: trip.elapsed)
                let heading = simd_length(SIMD2(direction.x, direction.z)) > 0.05
                    ? atan2(direction.x, direction.z) : trip.finalYaw
                place(figure, feet: feet, yaw: heading, lean: 0.12)
                positions[id] = feet
            case .fade(let from, let to):
                let half = Self.fadeHalf
                let firstHalf = trip.elapsed < half
                let feet = firstHalf ? from : to
                place(figure, feet: feet, yaw: firstHalf ? currentYaw(figure) : trip.finalYaw, lean: 0)
                setOpacity(figure.entity, firstHalf ? 1 - trip.elapsed / half : (trip.elapsed - half) / half)
                positions[id] = feet
            }
        }
    }

    // MARK: Trips

    private func startTrip(_ id: SuspectID, _ figure: Figure, to host: SuspectID?, layout: SceneLayout) {
        let start = positions[id] ?? figure.homeFeet
        let destination: SIMD3<Float>
        let endRoom: RoomID?
        let finalYaw: Float
        if let host, let spot = FaceToFaceStaging.guestSpot(for: host, in: layout) {
            destination = spot
            endRoom = layout.suspectRoom[host]
            let hostFeet = FaceToFaceStaging.feet(of: host, in: layout) ?? spot
            finalYaw = FaceToFaceStaging.yaw(from: spot, to: hostFeet)
        } else {
            destination = figure.homeFeet
            endRoom = figure.room
            finalYaw = figure.restYaw
        }
        let startRoom = room(containing: start, layout: layout) ?? figure.room
        let crossesWings = startRoom.flatMap { layout.roomWing[$0] } != endRoom.flatMap { layout.roomWing[$0] }
        let route = reduceMotion || crossesWings ? nil
            : FaceToFaceStaging.route(from: start, in: startRoom, to: destination, in: endRoom, layout: layout,
                                      ignoring: [id])
        if host != nil, crossesWings { reparentForVisit(figure) }
        trips[id] = Trip(style: route.map { .hop($0) } ?? .fade(from: start, to: destination),
                         host: host, finalYaw: finalYaw)
        positions[id] = start
    }

    private func finish(_ id: SuspectID) {
        guard let trip = trips.removeValue(forKey: id), let figure = figures[id] else { return }
        setOpacity(figure.entity, 1)
        if trip.host == nil {
            // Home: put the figure back exactly as it was built.
            if let parent = figure.homeParent, figure.entity.parent !== parent {
                figure.entity.setParent(parent, preservingWorldTransform: false)
            }
            figure.entity.transform = figure.restTransform
            positions[id] = nil
        } else {
            let end: SIMD3<Float> = switch trip.style {
            case .hop(let route): route.legs.isEmpty ? (positions[id] ?? figure.homeFeet) : route.end
            case .fade(_, let to): to
            }
            place(figure, feet: end, yaw: trip.finalYaw, lean: 0)
            positions[id] = end
        }
    }

    // MARK: Placement

    /// Puts the figure's feet at a layout-space point, turned to `yaw`, leaning forward by `lean` radians.
    private func place(_ figure: Figure, feet: SIMD3<Float>, yaw: Float, lean: Float) {
        guard let scene, let parent = figure.entity.parent else { return }
        let parentFromDiorama = parent.transformMatrix(relativeTo: scene.dioramaRoot).inverse
        let toParent = parentFromDiorama * dioramaFromLayout
        let origin = feet + figure.offset
        let local = toParent * SIMD4<Float>(origin, 1)
        let worldRotation = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: lean, axis: [1, 0, 0])
        let parentRotation = simd_quatf(toParent)
        var transform = figure.entity.transform
        transform.translation = SIMD3(local.x, local.y, local.z)
        transform.rotation = simd_normalize(parentRotation * worldRotation)
        figure.entity.transform = transform
    }

    private func currentYaw(_ figure: Figure) -> Float {
        guard let scene else { return figure.restYaw }
        let forward = figure.entity.convert(direction: [0, 0, 1], to: scene.dioramaRoot)
        return atan2(forward.x, forward.z)
    }

    private func setOpacity(_ entity: Entity, _ value: Float) {
        let clamped = min(max(value, 0), 1)
        if clamped >= 1 {
            entity.components.remove(OpacityComponent.self)
        } else {
            entity.components.set(OpacityComponent(opacity: clamped))
        }
    }

    /// A visitor from another wing is parented under the diorama root, so hiding its own wing does not hide it.
    private func reparentForVisit(_ figure: Figure) {
        guard let scene, figure.entity.parent !== scene.dioramaRoot else { return }
        figure.entity.setParent(scene.dioramaRoot, preservingWorldTransform: true)
    }

    private func room(containing feet: SIMD3<Float>, layout: SceneLayout) -> RoomID? {
        layout.orderedRooms.first { id in
            layout.rooms[id].map { FaceToFaceStaging.contains($0, feet + [0, 0.05, 0], margin: 0.01) } ?? false
        }
    }
}
