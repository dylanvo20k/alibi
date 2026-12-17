// Scene/Model/ShotPlanner.swift
import Foundation
import simd

/// Authored camera shots: focus + layout + view aspect + covered edges -> `CameraShot`.
/// Pure. Conventions: +Y up, the diorama's open front faces +Z, `yaw == 0` looks along -Z,
/// positive pitch looks down, field of view is vertical, NDC is -1...1 with y up.
struct ShotPlanner: Sendable {
    /// `covered` is the fraction of the view hidden at each edge (sheet, reserved regions).
    struct Covered: Hashable, Sendable {
        var top: Float = 0, bottom: Float = 0, leading: Float = 0, trailing: Float = 0
    }

    /// At least this fraction of each axis stays visible whatever `covered` says.
    static let minimumVisible: Float = 0.15
    /// Fraction of the visible half extent kept free around the framed boxes.
    static let defaultMargin: Float = 0.08

    static func shot(for focus: CameraFocus, layout: SceneLayout, aspect: Float,
                     covered: Covered) -> CameraShot {
        let (boxes, yaw, pitch, fov) = composition(for: focus, layout: layout)
        let shot = frame(boxes, yaw: radians(yaw), pitch: radians(pitch), fov: fov,
                         aspect: aspect, covered: covered)
        // A close-up framed into a small uncovered area pulls back far, and at the authored downward angle
        // the camera can rise above the room's ceiling, so the floor slab above hides the prop (QA-8).
        // Flatten the angle until the camera is back under the ceiling.
        guard case .evidence(let id) = focus, let room = layout.evidenceRoom[id], let interior = layout.rooms[room]
        else { return shot }
        let ceiling = interior.center.y + interior.size.y / 2 - ceilingClearance
        guard cameraPosition(shot).y > ceiling else { return shot }
        for flatter in stride(from: pitch - 4, through: 0, by: -4) {
            let candidate = frame(boxes, yaw: radians(yaw), pitch: radians(flatter), fov: fov,
                                  aspect: aspect, covered: covered)
            if cameraPosition(candidate).y <= ceiling { return candidate }
        }
        return frame(boxes, yaw: radians(yaw), pitch: 0, fov: fov, aspect: aspect, covered: covered)
    }

    /// How far below a room's ceiling a close-up camera must stay.
    static let ceilingClearance: Float = 0.12

    /// The boxes and angles (degrees) a focus frames.
    static func composition(for focus: CameraFocus, layout: SceneLayout)
        -> (boxes: [SceneLayout.Box], yaw: Float, pitch: Float, fov: Float) {
        switch focus {
        case .title:
            return ([layout.bounds], 24, 8, 34)
        case .overview, .cabinet:
            return ([layout.bounds], 0, 12, 34)
        case .container(let id):
            guard let box = layout.containers[id] else { return ([layout.bounds], 0, 12, 34) }
            return ([grown(box, toAtLeast: [0.9, 0.9, 0.9], keepFloor: true)], 0, 24, 30)
        case .faceToFace(let host, let visitor):
            let boxes = [host, visitor].compactMap { layout.suspects[$0] }
            return (boxes.isEmpty ? [layout.bounds] : boxes, 6, 6, 30)
        case .room(let room):
            return ([layout.rooms[room] ?? layout.bounds], 0, 10, 34)
        case .suspect(let id):
            guard let box = layout.suspects[id] else { return ([layout.bounds], 0, 12, 34) }
            return ([grown(box, toAtLeast: [1.4, 2.0, 1.4], keepFloor: true)], 8, 6, 30)
        case .evidence(let id):
            guard let box = layout.evidence[id] else { return ([layout.bounds], 0, 12, 34) }
            // Grown around the prop, not up from its base: a flat prop on a counter would otherwise sit on
            // the bottom edge of the frame, right where the sheet starts (QA-8).
            return ([grown(box, toAtLeast: [0.7, 0.7, 0.7], keepFloor: false)], 0, 28, 30)
        case .lineup:
            let boxes = Array(layout.suspects.values)
            return (boxes.isEmpty ? [layout.bounds] : boxes, 0, 8, 34)
        case .reveal(.accused):
            let boxes = Array(layout.suspects.values)
            return (boxes.isEmpty ? [layout.bounds] : boxes, 0, 8, 30)
        case .reveal(.hidingPlace):
            return ([layout.hidingRoom.flatMap { layout.rooms[$0] } ?? layout.bounds], -10, 10, 32)
        case .reveal(.prizeFound):
            return ([grown(layout.hidingPlace, toAtLeast: [1.2, 1.2, 1.2], keepFloor: true)], 0, 18, 30)
        case .reveal(.restored):
            return ([grown(layout.prizeHome, toAtLeast: [2.4, 2.4, 2.4], keepFloor: true)], 0, 10, 32)
        }
    }

    // MARK: Framing

    /// Frames the union of `boxes` so that it lies inside the uncovered part of the view.
    static func frame(_ boxes: [SceneLayout.Box], yaw: Float, pitch: Float, fov: Float,
                      aspect: Float, covered: Covered, margin: Float = defaultMargin) -> CameraShot {
        let box = union(boxes)
        let aspect = max(aspect, 0.05)
        let rect = visibleRect(covered)
        let rotation = orientation(yaw: yaw, pitch: pitch)
        let right = rotation.act([1, 0, 0])
        let up = rotation.act([0, 1, 0])
        let tanV = tan(radians(fov) / 2)
        let tanH = tanV * aspect
        let visibleHalf = (rect.max - rect.min) / 2
        let visibleCenter = (rect.max + rect.min) / 2
        // Bounding sphere distance for the smaller visible half-angle.
        let radius = max(simd_length(box.size) / 2, 0.05)
        let halfAngle = min(atan(tanH * visibleHalf.x), atan(tanV * visibleHalf.y))
        var distance = radius / max(sin(halfAngle), 0.01) * 0.4
        let corners = self.corners(box)
        let inner = (min: rect.min + visibleHalf * margin, max: rect.max - visibleHalf * margin)
        var shot = CameraShot(target: box.center, yaw: yaw, pitch: pitch, distance: distance, fieldOfViewDegrees: fov)
        for _ in 0..<80 {
            // Put the box centre on the centre of the visible rectangle.
            let shift = right * (visibleCenter.x * tanH * distance) + up * (visibleCenter.y * tanV * distance)
            shot = CameraShot(target: box.center - shift, yaw: yaw, pitch: pitch,
                              distance: distance, fieldOfViewDegrees: fov)
            let fits = corners.allSatisfy { corner in
                guard let p = project(corner, shot: shot, aspect: aspect) else { return false }
                return p.x >= inner.min.x && p.x <= inner.max.x && p.y >= inner.min.y && p.y <= inner.max.y
            }
            if fits { break }
            distance *= 1.04
        }
        return shot
    }

    /// Visible rectangle in NDC after removing covered edges (x: leading = -1, y: bottom = -1).
    static func visibleRect(_ covered: Covered) -> (min: SIMD2<Float>, max: SIMD2<Float>) {
        func clampPair(_ a: Float, _ b: Float) -> (Float, Float) {
            var a = min(max(a, 0), 1), b = min(max(b, 0), 1)
            let excess = a + b - (1 - minimumVisible)
            if excess > 0 {
                let total = a + b
                a -= excess * a / total
                b -= excess * b / total
            }
            return (a, b)
        }
        let (leading, trailing) = clampPair(covered.leading, covered.trailing)
        let (bottom, top) = clampPair(covered.bottom, covered.top)
        return (min: [-1 + 2 * leading, -1 + 2 * bottom], max: [1 - 2 * trailing, 1 - 2 * top])
    }

    // MARK: Camera maths (shared with the stage)

    static func orientation(yaw: Float, pitch: Float) -> simd_quatf {
        simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: -pitch, axis: [1, 0, 0])
    }

    static func forward(_ shot: CameraShot) -> SIMD3<Float> {
        orientation(yaw: shot.yaw, pitch: shot.pitch).act([0, 0, -1])
    }

    static func cameraPosition(_ shot: CameraShot) -> SIMD3<Float> {
        shot.target - forward(shot) * shot.distance
    }

    /// NDC of a world point (vertical field of view), nil when it is behind the camera.
    static func project(_ point: SIMD3<Float>, shot: CameraShot, aspect: Float) -> SIMD2<Float>? {
        let rotation = orientation(yaw: shot.yaw, pitch: shot.pitch)
        let local = rotation.inverse.act(point - cameraPosition(shot))
        guard local.z < -0.001 else { return nil }
        let tanV = tan(radians(shot.fieldOfViewDegrees) / 2)
        let depth = -local.z
        return [local.x / depth / (tanV * aspect), local.y / depth / tanV]
    }

    /// World ray through an NDC point. Inverse of `project`.
    static func ray(throughNDC ndc: SIMD2<Float>, shot: CameraShot, aspect: Float)
        -> (origin: SIMD3<Float>, direction: SIMD3<Float>) {
        let tanV = tan(radians(shot.fieldOfViewDegrees) / 2)
        let local = SIMD3<Float>(ndc.x * tanV * aspect, ndc.y * tanV, -1)
        let rotation = orientation(yaw: shot.yaw, pitch: shot.pitch)
        return (cameraPosition(shot), simd_normalize(rotation.act(local)))
    }

    /// NDC from a point in view coordinates (origin top-left, y down).
    static func ndc(viewPoint: SIMD2<Float>, viewSize: SIMD2<Float>) -> SIMD2<Float> {
        [viewPoint.x / viewSize.x * 2 - 1, 1 - viewPoint.y / viewSize.y * 2]
    }

    static func viewPoint(ndc: SIMD2<Float>, viewSize: SIMD2<Float>) -> SIMD2<Float> {
        [(ndc.x + 1) / 2 * viewSize.x, (1 - ndc.y) / 2 * viewSize.y]
    }

    // MARK: Boxes

    static func union(_ boxes: [SceneLayout.Box]) -> SceneLayout.Box {
        guard let first = boxes.first else { return .init(center: .zero, size: .one) }
        var lo = first.center - first.size / 2, hi = first.center + first.size / 2
        for box in boxes.dropFirst() {
            lo = simd_min(lo, box.center - box.size / 2)
            hi = simd_max(hi, box.center + box.size / 2)
        }
        return .init(center: (lo + hi) / 2, size: hi - lo)
    }

    static func grown(_ box: SceneLayout.Box, toAtLeast minimum: SIMD3<Float>, keepFloor: Bool) -> SceneLayout.Box {
        let size = simd_max(box.size, minimum)
        var center = box.center
        if keepFloor { center.y = box.center.y - box.size.y / 2 + size.y / 2 }
        return .init(center: center, size: size)
    }

    static func corners(_ box: SceneLayout.Box) -> [SIMD3<Float>] {
        let h = box.size / 2
        var result: [SIMD3<Float>] = []
        for x in [-h.x, h.x] { for y in [-h.y, h.y] { for z in [-h.z, h.z] { result.append(box.center + [x, y, z]) } } }
        return result
    }

    static func radians(_ degrees: Float) -> Float { degrees * .pi / 180 }
}
