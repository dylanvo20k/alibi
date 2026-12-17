// Scene/Kit/Envelopes/PromptBookEnvelope.swift
// The Orpheum Theatre's envelope (PLAN-GAME 4.2, docs/specs/DIO-prompt.md section 7): flat roofs over the
// gallery and office columns, the fly tower over the stage with flown cloths and the lit ORPHEUM sign, the
// proscenium with its valance, and the house curtain as the SF6 façade. Owned by DIO-prompt.
import Foundation
import simd

enum PromptBookEnvelope {
    typealias P = Palette

    /// Column boundaries of the wing (world x), as `PromptBookDiorama.wingShape` lays them out.
    static let columns: [Float] = [-6.2, -2.8, 2.8, 6.2]
    static let roofBottom: Float = 5.8
    static let roofTop: Float = 6.0
    static let back: Float = -2.5
    static let front: Float = 2.5
    static let wall: Float = 0.15
    /// The fly tower over the stage column: walls from the roof line to `towerTop`, a roof slab above.
    static let towerTop: Float = 8.6
    static let towerRoof: Float = 0.2
    /// The flown pieces hang behind this depth so the hero spot over the prompt desk is never shaded.
    static let flownFront: Float = -0.6
    /// The stage's floor and the proscenium opening's half width.
    static let stageFloor: Float = 3.0
    static let proscenium: Float = 2.62

    static func envelope() -> DioramaEnvelope {
        DioramaEnvelope(nodes: nodes(), facade: facade())
    }

    static func nodes() -> [NodeSpec] {
        var b = Parts()
        sideRoofs(&b)
        flyTower(&b)
        sign(&b)
        prosceniumArch(&b)
        return b.nodes(prefix: "building")
    }

    // MARK: Roofs

    /// Flat roofs over the gallery and office columns: wall slab, plywood cut edge, trim cornices, finials.
    static func sideRoofs(_ b: inout Parts) {
        let cut = RoomBuilder.cutDepth
        for c in [0, 2] {
            let x0 = columns[c], x1 = columns[c + 1]
            b.block(from: [x0, roofBottom, back], to: [x1, roofTop, front - cut], P.wall)
            b.block(from: [x0, roofBottom, front - cut], to: [x1, roofTop - 0.002, front], P.cut, bevel: 0.008)
            b.block(from: [x0 - 0.04, roofTop - 0.02, back - 0.06], to: [x1 + 0.04, roofTop + 0.1, back + 0.08], P.trim,
                    bevel: 0.03)
            let outer: Float = c == 0 ? x0 : x1
            b.block(from: [outer - 0.07, roofTop - 0.02, back - 0.06], to: [outer + 0.07, roofTop + 0.1, front - 0.05],
                    P.trim, bevel: 0.03)
            // Finials on the outer corners.
            let inward: Float = c == 0 ? 0.12 : -0.12
            for z in [back + 0.12, front - 0.2] {
                b.add(MeshMath.lathe(profile: [[0, 0], [0.11, 0], [0.11, 0.05], [0.06, 0.09], [0.09, 0.2], [0.05, 0.3],
                                               [0, 0.36]], segments: 8), P.trim, at: [outer + inward, roofTop + 0.1, z])
            }
        }
    }

    // MARK: Fly tower

    /// The fly tower: side and back walls rising from the stage's walls, open at the front like every room, the
    /// grid, and three flown pieces on battens.
    static func flyTower(_ b: inout Parts) {
        let cut = RoomBuilder.cutDepth
        let x0 = columns[1] - wall / 2, x1 = columns[2] + wall / 2
        for x in [x0, x1 - wall] {
            b.block(from: [x, roofBottom, back], to: [x + wall, towerTop, front - cut], P.wall)
            b.block(from: [x, roofBottom, front - cut], to: [x + wall, towerTop, front], P.cut, bevel: 0.006)
        }
        b.block(from: [x0 + wall, roofBottom, back], to: [x1 - wall, towerTop, back + wall], P.wall)
        // Roof slab, its cut edge and a cornice on three sides.
        b.block(from: [x0, towerTop, back], to: [x1, towerTop + towerRoof, front - cut], P.wall)
        b.block(from: [x0, towerTop, front - cut], to: [x1, towerTop + towerRoof - 0.002, front], P.cut, bevel: 0.008)
        b.block(from: [x0 - 0.06, towerTop + towerRoof - 0.04, back - 0.06],
                to: [x1 + 0.06, towerTop + towerRoof + 0.08, back + 0.1], P.trim, bevel: 0.03)
        for x in [x0, x1] {
            b.block(from: [x - 0.08, towerTop + towerRoof - 0.04, back - 0.06],
                    to: [x + 0.08, towerTop + towerRoof + 0.08, front - 0.05], P.trim, bevel: 0.03)
        }
        // A string course where the tower rises out of the side roofs.
        for x in [x0, x1] {
            b.block(from: [x - 0.05, roofTop + 0.3, back - 0.04], to: [x + 0.05, roofTop + 0.42, front - 0.05], P.trim,
                    bevel: 0.02)
        }
        // The grid: beams across the top of the tower.
        let grid = towerTop - 0.3
        for z: Float in [-2.0, -1.3, -0.7] {
            b.block(from: [x0 + wall, grid - 0.08, z - 0.06], to: [x1 - wall, grid + 0.08, z + 0.06], P.wood, bevel: 0.012)
        }
        // Flown pieces: a sky cloth, a street cloth with rooftops, a velvet border; each on a batten with lines.
        let span = (x1 - x0) - 2 * wall - 0.4
        let pieces: [(z: Float, bottom: Float, top: Float, material: MaterialSpec)] = [
            (-1.95, 6.25, 8.05, P.trim), (-1.3, 6.55, 7.95, P.cut), (flownFront - 0.2, 7.35, 8.0, P.velvet),
        ]
        for piece in pieces {
            b.box([span, piece.top - piece.bottom, 0.025], piece.material, at: [0, (piece.top + piece.bottom) / 2, piece.z],
                  bevel: 0)
            b.add(MeshMath.cylinder(height: span + 0.3, radius: 0.035, segments: 8), P.wood, at: [0, piece.top + 0.03, piece.z],
                  rotation: MeshMath.rotation(roll: 90))
            for x in [-span / 2 + 0.3, 0, span / 2 - 0.3] {
                b.rod(from: [x, piece.top + 0.05, piece.z], to: [x, grid - 0.08, piece.z], radius: 0.01, P.cut, segments: 5)
            }
        }
        // The street cloth's painted rooftops, and the border's trim fringe.
        var roofs: [SIMD2<Float>] = [[-span / 2, 6.6]]
        var x = -span / 2
        var rng = SeededRandom(seed: 53)
        while x < span / 2 - 0.4 {
            let w = 0.5 + rng.next() * 0.4, eave = 6.95 + rng.next() * 0.35
            roofs += [[x, eave], [x + w / 2, eave + 0.25], [min(x + w, span / 2), eave]]
            x += w
        }
        roofs += [[span / 2, roofs.last!.y], [span / 2, 6.6]]
        b.add(PromptBookProps.panel(roofs, z0: -1.3 + 0.0125, depth: 0.01), P.wood)
        b.box([span, 0.05, 0.035], P.trim, at: [0, 7.37, flownFront - 0.2], bevel: 0)
        // A flag on the tower's back corner.
        let pole = SIMD3<Float>(x1 - 0.3, towerTop + towerRoof, back + 0.3)
        b.post(radius: 0.03, height: 1.1, P.wood, base: pole, segments: 6)
        b.add(PromptBookProps.panel([[0, 0], [0.55, 0.16], [0, 0.34]], z0: -0.01, depth: 0.02), P.velvet,
              at: pole + [0.03, 0.72, 0])
    }

    // MARK: The sign

    /// ORPHEUM in glowing stroke capitals on a walnut board in a trim frame, on the tower roof.
    static let signWord = "ORPHEUM"
    static let signCap: Float = 0.42
    static func sign(_ b: inout Parts) {
        let stroke: Float = 0.17
        let width = Lettering.width(signWord, stroke: stroke) * signCap
        let base = towerTop + towerRoof
        let centre = SIMD3<Float>(0, base + 0.62, 1.2)
        let board = SIMD2<Float>(width + 0.5, signCap + 0.34)
        b.box([board.x, board.y, 0.08], P.wood, at: centre, bevel: 0.02)
        b.box([board.x + 0.1, 0.07, 0.12], P.trim, at: centre + [0, board.y / 2 + 0.03, 0], bevel: 0.02)
        b.box([board.x + 0.1, 0.07, 0.12], P.trim, at: centre - [0, board.y / 2 + 0.03, 0], bevel: 0.02)
        for s: Float in [-1, 1] {
            b.block(from: [s * (board.x / 2 - 0.25) - 0.05, base, centre.z - 0.05],
                    to: [s * (board.x / 2 - 0.25) + 0.05, centre.y - board.y / 2, centre.z + 0.05], P.trim, bevel: 0.015)
            b.add(PromptBookProps.ball(0.07), P.glow, at: [s * (board.x / 2 + 0.12), centre.y, centre.z])
        }
        b.add(Lettering.mesh(signWord, capHeight: signCap, depth: 0.04, stroke: stroke), P.glow, at: centre + [0, 0, 0.06])
    }

    // MARK: Proscenium

    /// Trim pilasters over the two partitions, a header with a segmental arch and a medallion, and the crimson
    /// valance's swags behind the arch.
    static let archSpring: Float = 5.32
    static let archCrown: Float = 5.72
    static func archY(_ x: Float) -> Float {
        let t = x / proscenium
        return archSpring + (archCrown - archSpring) * (1 - t * t)
    }

    static func prosceniumArch(_ b: inout Parts) {
        let z0 = front, depth: Float = 0.14
        for side: Float in [-1, 1] {
            let cx = side * columns[2]
            b.block(from: [cx - 0.18, stageFloor, z0], to: [cx + 0.18, archSpring, z0 + depth], P.trim, bevel: 0.015)
            b.block(from: [cx - 0.23, stageFloor - 0.02, z0], to: [cx + 0.23, stageFloor + 0.22, z0 + depth + 0.04], P.trim,
                    bevel: 0.02)
            b.block(from: [cx - 0.24, archSpring - 0.2, z0], to: [cx + 0.24, archSpring, z0 + depth + 0.05], P.trim,
                    bevel: 0.02)
            // A recessed velvet panel down each pilaster.
            b.block(from: [cx - 0.09, stageFloor + 0.4, z0 + depth], to: [cx + 0.09, archSpring - 0.4, z0 + depth + 0.012],
                    P.velvet, bevel: 0)
        }
        // Header: straight above, the arch below.
        let outer = columns[2] + 0.24, top: Float = 6.42
        var header: [SIMD2<Float>] = [[-outer, top], [-outer, archSpring - 0.2], [-proscenium, archSpring - 0.2]]
        header += (0...12).map { i in
            let x = -proscenium + 2 * proscenium * Float(i) / 12
            return [x, archY(x)]
        }
        header += [[proscenium, archSpring - 0.2], [outer, archSpring - 0.2], [outer, top]]
        b.add(PromptBookProps.panel(header, z0: z0, depth: depth, chamfer: 0.02), P.trim)
        b.block(from: [-outer - 0.06, top - 0.04, z0 - 0.02], to: [outer + 0.06, top + 0.08, z0 + depth + 0.06], P.trim,
                bevel: 0.025)
        // Medallion on the crown.
        let medal = SIMD3<Float>(0, top + 0.06, z0 + depth + 0.02)
        b.add(MeshMath.cylinder(height: 0.06, radius: 0.36, segments: 16, bevel: 0.015), P.trim, at: medal,
              rotation: MeshMath.rotation(pitch: 90))
        b.add(MeshMath.cylinder(height: 0.04, radius: 0.24, segments: 16, bevel: 0.01), P.velvet, at: medal + [0, 0, 0.03],
              rotation: MeshMath.rotation(pitch: 90))
        // Valance: crimson swags following the arch, just behind it.
        let swags = 7
        for i in 0..<swags {
            let w = 2 * proscenium / Float(swags)
            let cx = -proscenium + w * (Float(i) + 0.5)
            let y = archY(cx) + 0.04
            let swag: [SIMD2<Float>] = (0...6).map { k in
                let a = Float.pi * Float(k) / 6
                return [-(w / 2 + 0.03) * cos(a), -0.26 * sin(a)]
            }
            b.add(PromptBookProps.panel(swag, z0: z0 - 0.07, depth: 0.05), P.velvet, at: [cx, y, 0])
        }
    }

    // MARK: Façade (SF6)

    /// How far each curtain half is turned about its hinge in the authored (open) pose: the left half by
    /// +`facadeOpenYaw` degrees, the right by -`facadeOpenYaw`. At yaw 0 the halves meet at x 0 and close the
    /// proscenium.
    static let facadeOpenYaw: Float = 90
    static let curtainZ: Float = 2.42
    static let curtainHeight: Float = 2.72

    /// The house curtain: two pleated velvet halves hinged at the proscenium's sides, authored open (drawn into
    /// the stage along its side walls). Each half is one mesh in one material, about 100 triangles.
    static func facade() -> [NodeSpec] {
        [true, false].map { left in
            let s: Float = left ? 1 : -1
            var m = Mesh()
            m.append(MeshMath.box(size: [proscenium, curtainHeight, 0.03], bevel: 0)
                .transformed(by: MeshMath.transform(position: [s * proscenium / 2, curtainHeight / 2, 0])))
            let pleats = 6
            for k in 0..<pleats {
                let x = s * proscenium * (Float(k) + 0.5) / Float(pleats)
                m.append(MeshMath.box(size: [0.12, curtainHeight, 0.07], bevel: 0)
                    .transformed(by: MeshMath.transform(position: [x, curtainHeight / 2, 0.02])))
            }
            return NodeSpec(name: left ? "facade.left" : "facade.right",
                            position: [-s * proscenium, stageFloor, curtainZ],
                            rotation: MeshMath.rotation(yaw: s * facadeOpenYaw),
                            shape: m.shape, material: P.velvet, role: .facade(left: left))
        }
    }
}
