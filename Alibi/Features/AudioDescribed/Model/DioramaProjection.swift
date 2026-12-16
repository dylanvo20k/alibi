// Features/AudioDescribed/Model/DioramaProjection.swift
// Where each described thing appears on screen, so a VoiceOver finger exploring the stage lands on the
// figure it is touching. Uses the same authored shot maths as the stage (ShotPlanner); the turntable
// drag and the short camera punch are ignored, they spring back within a second.
import Foundation
import simd

enum DioramaProjection {
    /// Smallest frame side, in points: Apple's minimum touch target.
    static let minimumSide: Float = 44

    struct Placement: Hashable, Sendable {
        /// Frame in view points (origin top-left).
        var minX: Float, minY: Float, maxX: Float, maxY: Float
        /// Projected centre in normalized device coordinates (-1...1, y up).
        var ndc: SIMD2<Float>
        /// False when the centre falls outside the uncovered part of the view: the frame is then pinned
        /// to the nearest visible edge so the element stays reachable by swiping.
        var onScreen: Bool

        var width: Float { maxX - minX }
        var height: Float { maxY - minY }
        var midX: Float { (minX + maxX) / 2 }
        var midY: Float { (minY + maxY) / 2 }
    }

    /// The shot the stage frames for a snapshot. Mirrors `StageCoordinator.shot(for:)`.
    static func shot(for snapshot: SceneSnapshot, layout: SceneLayout, aspect: Float,
                     covered: ShotPlanner.Covered) -> CameraShot {
        switch snapshot.focus {
        case .reveal(.accused):
            if let a = snapshot.accused, layout.suspects[a] != nil {
                return ShotPlanner.shot(for: .suspect(a), layout: layout, aspect: aspect, covered: covered)
            }
        case .reveal(.restored):
            if let c = snapshot.culprit, let box = layout.suspects[c] {
                let caseBox = ShotPlanner.grown(layout.displayCase, toAtLeast: [2.4, 2.4, 2.4], keepFloor: true)
                return ShotPlanner.frame([caseBox, box], yaw: 0, pitch: ShotPlanner.radians(10), fov: 32,
                                         aspect: aspect, covered: covered)
            }
        default:
            break
        }
        return ShotPlanner.shot(for: snapshot.focus, layout: layout, aspect: aspect, covered: covered)
    }

    /// Projects a world box to a frame in a view of `viewSize` points. Nil when it is wholly behind the camera.
    static func placement(of box: SceneLayout.Box, shot: CameraShot, viewSize: SIMD2<Float>,
                          covered: ShotPlanner.Covered) -> Placement? {
        guard viewSize.x > 1, viewSize.y > 1 else { return nil }
        let aspect = viewSize.x / viewSize.y
        let points = ShotPlanner.corners(box).compactMap { ShotPlanner.project($0, shot: shot, aspect: aspect) }
        guard !points.isEmpty, let centre = ShotPlanner.project(box.center, shot: shot, aspect: aspect) else { return nil }
        let visible = ShotPlanner.visibleRect(covered)
        let onScreen = centre.x >= visible.min.x && centre.x <= visible.max.x
            && centre.y >= visible.min.y && centre.y <= visible.max.y
        // Clamp to the visible rectangle, in NDC.
        var lo = points.reduce(SIMD2<Float>(repeating: .infinity)) { simd_min($0, $1) }
        var hi = points.reduce(SIMD2<Float>(repeating: -.infinity)) { simd_max($0, $1) }
        lo = simd_clamp(lo, visible.min, visible.max)
        hi = simd_clamp(hi, visible.min, visible.max)
        let a = ShotPlanner.viewPoint(ndc: [lo.x, hi.y], viewSize: viewSize)   // top-left
        let b = ShotPlanner.viewPoint(ndc: [hi.x, lo.y], viewSize: viewSize)   // bottom-right
        var p = Placement(minX: a.x, minY: a.y, maxX: b.x, maxY: b.y, ndc: centre, onScreen: onScreen)
        p = grown(p, toAtLeast: minimumSide, within: visible, viewSize: viewSize)
        return p
    }

    /// Grows a frame about its centre to at least `side` points, kept inside the visible rectangle.
    static func grown(_ p: Placement, toAtLeast side: Float, within visible: (min: SIMD2<Float>, max: SIMD2<Float>),
                      viewSize: SIMD2<Float>) -> Placement {
        var r = p
        let topLeft = ShotPlanner.viewPoint(ndc: [visible.min.x, visible.max.y], viewSize: viewSize)
        let bottomRight = ShotPlanner.viewPoint(ndc: [visible.max.x, visible.min.y], viewSize: viewSize)
        func fit(_ lo: inout Float, _ hi: inout Float, _ bound0: Float, _ bound1: Float) {
            if hi - lo < side {
                let mid = (lo + hi) / 2
                lo = mid - side / 2
                hi = mid + side / 2
            }
            if lo < bound0 { hi += bound0 - lo; lo = bound0 }
            if hi > bound1 { lo -= hi - bound1; hi = bound1 }
            lo = max(lo, bound0)
        }
        fit(&r.minX, &r.maxX, topLeft.x, bottomRight.x)
        fit(&r.minY, &r.maxY, topLeft.y, bottomRight.y)
        return r
    }
}
