// AlibiTests/Scene/PartsOrderTests.swift
// A blueprint never depends on the order a dictionary happens to keep its keys in. `Parts` holds its meshes in
// a dictionary keyed by material, and the box round them was once a union taken in the dictionary's order: a
// container's tap box (The Wren Chart's `frameBacking`) then differed in its last bit from launch to launch.
// The union is taken in a fixed order now; here the same props are built with their materials inserted in
// other orders and into dictionaries of other sizes, and the result must be the same to the bit.
import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct PartsOrderTests {
    /// The same meshes under the same materials, inserted in another order, and with empty meshes under
    /// `padding` other materials first, so the dictionary has another size and lays its keys out differently.
    /// An empty mesh draws nothing and has no bounds.
    static func reinserted(_ parts: Parts, order: [MaterialSpec], padding: Int) -> Parts {
        var out = Parts()
        let unused = Palette.materials.filter { parts.meshes[$0] == nil }
        for material in unused.prefix(padding) { out.add(Mesh(), material) }
        for material in order { if let mesh = parts.meshes[material] { out.add(mesh, material) } }
        return out
    }

    /// A reproducible shuffle.
    static func shuffled(_ parts: Parts, seed: UInt32) -> Parts {
        var rng = SeededRandom(seed: seed)
        var keys = parts.meshes.keys.sorted { Palette.name($0) < Palette.name($1) }
        for i in keys.indices.reversed() where i > 0 {
            keys.swapAt(i, Int(rng.next() * Float(i + 1)) % (i + 1))
        }
        return reinserted(parts, order: keys, padding: Int(rng.next() * 12))
    }

    /// Every `Parts` of a spec, reinserted.
    static func shuffled(_ spec: DioramaSpec, seed: UInt32) -> DioramaSpec {
        var spec = spec
        var next = seed
        func again(_ parts: Parts) -> Parts {
            next = next &* 1_664_525 &+ 1_013_904_223
            return shuffled(parts, seed: next | 1)
        }
        for w in spec.wings.indices { for r in spec.wings[w].rooms.indices {
            for p in spec.wings[w].rooms[r].props.indices {
                spec.wings[w].rooms[r].props[p].parts = again(spec.wings[w].rooms[r].props[p].parts)
                if let moving = spec.wings[w].rooms[r].props[p].opening?.moving {
                    spec.wings[w].rooms[r].props[p].opening?.moving = again(moving)
                }
            }
            if let lamp = spec.wings[w].rooms[r].lamp?.lamp.parts { spec.wings[w].rooms[r].lamp?.lamp.parts = again(lamp) }
        } }
        for e in spec.evidence.indices { if let parts = spec.evidence[e].parts { spec.evidence[e].parts = again(parts) } }
        for p in spec.pieces.indices { if let parts = spec.pieces[p].parts { spec.pieces[p].parts = again(parts) } }
        spec.prize.parts = again(spec.prize.parts)
        return spec
    }

    static func bits(_ box: SceneLayout.Box?) -> [UInt32] {
        guard let box else { return [] }
        return [box.center.x, box.center.y, box.center.z, box.size.x, box.size.y, box.size.z].map(\.bitPattern)
    }

    /// The frame on the Wren Chart's easel with its backing board: the prop whose box wandered.
    static func frameBacking() throws -> Parts {
        let spec = try #require(DioramaCatalog.spec(for: "wren-chart"))
        let prop = try #require(spec.wings.flatMap(\.rooms).flatMap(\.props).first { $0.opening?.id == "frameBacking" })
        var whole = prop.parts
        whole.append(try #require(prop.opening).moving)
        return whole
    }

    /// The fault itself, so the test below is known to look at something real: over this prop's meshes a union
    /// of boxes taken in one order and in another does not always come out the same to the bit.
    @Test func aUnionOfBoxesDependsOnItsOrder() throws {
        let whole = try Self.frameBacking()
        let boxes = whole.meshes.keys.sorted { Palette.name($0) < Palette.name($1) }.compactMap { whole.meshes[$0]?.bounds }
        #expect(boxes.count >= 3, "the frame and its backing use \(boxes.count) materials")
        var results = Set<[UInt32]>()
        func permute(_ rest: [SceneLayout.Box], _ taken: [SceneLayout.Box]) {
            if rest.isEmpty {
                results.insert(Self.bits(taken.reduce(nil) { MeshMath.union($0, $1) }))
                return
            }
            for i in rest.indices {
                var left = rest
                let box = left.remove(at: i)
                permute(left, taken + [box])
            }
        }
        permute(boxes, [])
        #expect(results.count > 1, "every order of the union gave the same bits: this prop no longer shows the fault")
    }

    /// The box round a prop is the same to the bit whatever order its materials went in and however large the
    /// dictionary is: the frame and its backing in every order, and every prop of the two-wing cases shuffled.
    @Test func thePartsBoxNeverDependsOnInsertionOrder() throws {
        let whole = try Self.frameBacking()
        let reference = Self.bits(whole.bounds)
        let keys = whole.meshes.keys.sorted { Palette.name($0) < Palette.name($1) }
        var orders = 0
        func permute(_ rest: [MaterialSpec], _ taken: [MaterialSpec]) {
            if rest.isEmpty {
                for padding in [0, 3, 9, 14] {
                    let again = Self.reinserted(whole, order: taken, padding: padding)
                    #expect(Self.bits(again.bounds) == reference, "order \(taken.map(Palette.name)), padding \(padding)")
                    #expect(again.materials == whole.materials && again.triangleCount == whole.triangleCount)
                }
                orders += 1
                return
            }
            for i in rest.indices {
                var left = rest
                let key = left.remove(at: i)
                permute(left, taken + [key])
            }
        }
        permute(keys, [])
        #expect(orders >= 6)
        // Padding and order really do give the dictionary another layout: across the reinsertions the keys
        // come out in more than one order.
        var layouts = Set<[String]>()
        for seed: UInt32 in 1...40 { layouts.insert(Self.shuffled(whole, seed: seed).meshes.keys.map(Palette.name)) }
        #expect(layouts.count > 1, "no reinsertion changed the dictionary's order: the test proves nothing")
    }

    /// The diorama built twice in one process, the second time with every prop's materials reinserted in a
    /// shuffled order: the two blueprints are equal, tree and layout, to the bit. All six cases, ten shuffles
    /// each (with the union taken in the dictionary's order, some of the ten moved The Wren Chart's
    /// `frameBacking` box, and none of the first three did: three were too few).
    @Test(arguments: DioramaCatalog.caseIDs)
    func aDioramaBuiltFromShuffledPartsIsTheSame(_ id: String) throws {
        let file = try CaseRepository().loadCase(id: id)
        let spec = try #require(DioramaCatalog.spec(for: id))
        let blueprint = try #require(DioramaBuilder.blueprint(for: spec, caseFile: file))
        for seed: UInt32 in [7, 1_985, 40_961, 3, 11, 101, 257, 4_099, 65_537, 9_001] {
            let again = try #require(DioramaBuilder.blueprint(for: Self.shuffled(spec, seed: seed), caseFile: file))
            #expect(again.layout.containers == blueprint.layout.containers, "\(id) seed \(seed): a container's box moved")
            #expect(again.layout == blueprint.layout, "\(id) seed \(seed): the layouts differ")
            #expect(again.root == blueprint.root, "\(id) seed \(seed): the trees differ")
        }
    }
}
