import Foundation
import Testing
import simd
@testable import Alibi

@Suite struct ShotPlannerTests {
    typealias Covered = ShotPlanner.Covered

    static let aspects: [(String, Float)] = [("portrait", 390.0 / 844.0), ("landscape", 844.0 / 390.0), ("square", 1)]
    static let coverings: [(String, Covered)] = [
        ("none", Covered()),
        ("bottom45", Covered(bottom: 0.45)),
        ("bottom60", Covered(bottom: 0.6)),
        ("trailing45", Covered(trailing: 0.45)),
        ("mixed", Covered(top: 0.08, bottom: 0.3, leading: 0.05, trailing: 0.1)),
    ]

    static func focuses(_ layout: SceneLayout) -> [CameraFocus] {
        var result: [CameraFocus] = [.title, .overview, .lineup]
        result += layout.rooms.keys.sorted { $0.rawValue < $1.rawValue }.map { .room($0) }
        result += layout.suspects.keys.sorted { $0.rawValue < $1.rawValue }.map { .suspect($0) }
        result += layout.evidence.keys.sorted { $0.rawValue < $1.rawValue }.map { .evidence($0) }
        result += RevealBeat.allCases.map { .reveal($0) }
        return result
    }

    static func inside(_ p: SIMD2<Float>, _ rect: (min: SIMD2<Float>, max: SIMD2<Float>), slack: Float = 1e-3) -> Bool {
        p.x >= rect.min.x - slack && p.x <= rect.max.x + slack && p.y >= rect.min.y - slack && p.y <= rect.max.y + slack
    }

    /// A close-up camera stays under its room's ceiling, so the floor above cannot hide the prop (QA-8).
    @Test func closeUpsStayUnderTheCeiling() {
        let layout = StageFixtures.shippedBlueprint().layout
        let duoOuter: Float = 466.0 / 678.0
        for aspect in Self.aspects.map(\.1) + [duoOuter] {
            for (coverName, covered) in Self.coverings {
                for (id, room) in layout.evidenceRoom {
                    let interior = try! #require(layout.rooms[room])
                    let shot = ShotPlanner.shot(for: .evidence(id), layout: layout, aspect: aspect, covered: covered)
                    let ceiling = interior.center.y + interior.size.y / 2
                    #expect(ShotPlanner.cameraPosition(shot).y < ceiling,
                            "\(id.rawValue) camera above the \(room.rawValue) ceiling (\(coverName), aspect \(aspect))")
                }
            }
        }
    }

    /// The framed boxes of every focus project inside the uncovered rectangle, for all aspects and coverings.
    @Test(arguments: [StageTestCard.layout(), StageFixtures.shippedBlueprint().layout])
    func focusTargetStaysInVisibleRect(layout: SceneLayout) {
        for (aspectName, aspect) in Self.aspects {
            for (coverName, covered) in Self.coverings {
                let rect = ShotPlanner.visibleRect(covered)
                for focus in Self.focuses(layout) {
                    let shot = ShotPlanner.shot(for: focus, layout: layout, aspect: aspect, covered: covered)
                    let boxes = ShotPlanner.composition(for: focus, layout: layout).boxes
                    for corner in ShotPlanner.corners(ShotPlanner.union(boxes)) {
                        let p = ShotPlanner.project(corner, shot: shot, aspect: aspect)
                        #expect(p != nil && Self.inside(p!, rect),
                                "\(focus) \(aspectName) \(coverName): corner \(corner) -> \(String(describing: p))")
                    }
                }
            }
        }
    }

    @Test func coveredEdgeMovesTheTargetIntoTheVisibleCentre() {
        let layout = StageTestCard.layout()
        let aspect: Float = 390.0 / 844.0
        let covered = Covered(bottom: 0.45)
        let shot = ShotPlanner.shot(for: .overview, layout: layout, aspect: aspect, covered: covered)
        let center = ShotPlanner.project(layout.bounds.center, shot: shot, aspect: aspect)!
        let rect = ShotPlanner.visibleRect(covered)
        let expected = (rect.min + rect.max) / 2
        #expect(abs(center.x - expected.x) < 0.01)
        #expect(abs(center.y - expected.y) < 0.01)
        #expect(center.y > 0.3, "the diorama moves up, above the sheet")
    }

    @Test func deterministic() {
        let layout = StageTestCard.layout()
        for focus in Self.focuses(layout) {
            let a = ShotPlanner.shot(for: focus, layout: layout, aspect: 0.7, covered: Covered(bottom: 0.3))
            let b = ShotPlanner.shot(for: focus, layout: layout, aspect: 0.7, covered: Covered(bottom: 0.3))
            #expect(a == b)
        }
    }

    @Test func framingIsTight() {
        // Grows in 4% steps, so the box fills a good part of the visible rectangle.
        let layout = StageTestCard.layout()
        let aspect: Float = 1
        let shot = ShotPlanner.shot(for: .overview, layout: layout, aspect: aspect, covered: Covered())
        let points = ShotPlanner.corners(layout.bounds).compactMap { ShotPlanner.project($0, shot: shot, aspect: aspect) }
        let width = (points.map(\.x).max() ?? 0) - (points.map(\.x).min() ?? 0)
        let height = (points.map(\.y).max() ?? 0) - (points.map(\.y).min() ?? 0)
        #expect(max(width, height) > 1.5, "the overview fills at least 75% of one axis")
    }

    @Test func coveredFractionsAreClamped() {
        let rect = ShotPlanner.visibleRect(Covered(top: 0.6, bottom: 0.9))
        #expect(rect.max.y - rect.min.y >= 2 * ShotPlanner.minimumVisible - 1e-4)
    }

    @Test func rayInvertsProjection() {
        let layout = StageTestCard.layout()
        let shot = ShotPlanner.shot(for: .room(.domeRoom), layout: layout, aspect: 0.5, covered: Covered())
        for ndc in [SIMD2<Float>(0, 0), [0.5, -0.3], [-0.8, 0.9]] {
            let ray = ShotPlanner.ray(throughNDC: ndc, shot: shot, aspect: 0.5)
            let point = ray.origin + ray.direction * 7
            let back = ShotPlanner.project(point, shot: shot, aspect: 0.5)!
            #expect(simd_distance(back, ndc) < 1e-4)
        }
    }

    @Test func yawZeroLooksAlongMinusZ() {
        let shot = CameraShot(target: .zero, yaw: 0, pitch: 0, distance: 5, fieldOfViewDegrees: 30)
        #expect(simd_distance(ShotPlanner.forward(shot), [0, 0, -1]) < 1e-5)
        #expect(simd_distance(ShotPlanner.cameraPosition(shot), [0, 0, 5]) < 1e-5)
        let down = CameraShot(target: .zero, yaw: 0, pitch: 0.3, distance: 5, fieldOfViewDegrees: 30)
        #expect(ShotPlanner.forward(down).y < 0, "positive pitch looks down")
    }

    /// Overview at 390 x 844 pt: every suspect and evidence collision centre is on screen, and the effective tap
    /// target (projected collision size, or the stage's snap disc) is at least 44 pt.
    @Test(arguments: [StageTestCard.blueprint(), StageFixtures.shippedBlueprint()])
    func overviewTapTargetsAreBigEnough(blueprint: SceneBlueprint) {
        let size = SIMD2<Float>(390, 844)
        let aspect = size.x / size.y
        let shot = ShotPlanner.shot(for: .overview, layout: blueprint.layout, aspect: aspect, covered: Covered())
        let targets = BlueprintWalk.interactables(blueprint.root)
        #expect(!targets.isEmpty)
        for item in targets {
            switch item.target {
            case .suspect, .evidence: break
            default: continue
            }
            guard let center = ShotPlanner.project(item.center, shot: shot, aspect: aspect) else {
                Issue.record("\(item.target) behind the camera"); continue
            }
            let p = ShotPlanner.viewPoint(ndc: center, viewSize: size)
            #expect(p.x > 0 && p.x < size.x && p.y > 0 && p.y < size.y, "\(item.target) on screen")
            let projected = BlueprintWalk.projectedSize(item, shot: shot, viewSize: size)
            let effective = max(min(projected.x, projected.y), 2 * StageCoordinator.snapRadius)
            #expect(effective >= 44, "\(item.target): projected \(projected)")
        }
    }
}

/// The shipped diorama, built from the shipped case (bundle first, then the source tree).
enum StageFixtures {
    static func shippedBlueprint(filePath: String = #filePath) -> SceneBlueprint {
        let caseFile: CaseFile
        if let file = try? CaseRepository().loadCase(id: "halley-lens") {
            caseFile = file
        } else {
            let url = URL(fileURLWithPath: filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Alibi/Resources/Cases/halley-lens.json")
            caseFile = try! CaseRepository.decode(Data(contentsOf: url))
        }
        return SceneBuilder.halleyLens(caseFile: caseFile)
    }
}

/// Pure walk over a blueprint for world positions of interactables (shared with RealizerTests).
enum BlueprintWalk {
    struct Item {
        var target: SceneTarget
        var center: SIMD3<Float>
        var halfExtents: SIMD3<Float>
    }

    static func interactables(_ root: NodeSpec) -> [Item] {
        var items: [Item] = []
        func visit(_ node: NodeSpec, _ parent: simd_float4x4) {
            var translation = matrix_identity_float4x4
            translation.columns.3 = SIMD4(node.position, 1)
            let local = translation * simd_float4x4(node.rotation) * simd_float4x4(diagonal: SIMD4(node.scale, 1))
            let world = parent * local
            if case .interactable(let target, let shape)? = node.role {
                let box = StageGeometry.bounds(shape)
                let c = world * SIMD4(box.center, 1)
                func len(_ v: SIMD4<Float>) -> Float { simd_length(SIMD3(v.x, v.y, v.z)) }
                let scale = SIMD3(len(world.columns.0), len(world.columns.1), len(world.columns.2))
                items.append(Item(target: target, center: SIMD3(c.x, c.y, c.z), halfExtents: box.size / 2 * scale))
            }
            for child in node.children { visit(child, world) }
        }
        visit(root, matrix_identity_float4x4)
        return items
    }

    /// Screen-space size (points) of the item's bounding box.
    static func projectedSize(_ item: Item, shot: CameraShot, viewSize: SIMD2<Float>) -> SIMD2<Float> {
        let aspect = viewSize.x / viewSize.y
        let box = SceneLayout.Box(center: item.center, size: item.halfExtents * 2)
        let points = ShotPlanner.corners(box).compactMap { ShotPlanner.project($0, shot: shot, aspect: aspect) }
            .map { ShotPlanner.viewPoint(ndc: $0, viewSize: viewSize) }
        guard !points.isEmpty else { return .zero }
        return [(points.map(\.x).max()! - points.map(\.x).min()!), (points.map(\.y).max()! - points.map(\.y).min()!)]
    }
}
