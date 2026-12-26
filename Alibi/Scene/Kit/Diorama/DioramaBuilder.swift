// Scene/Kit/Diorama/DioramaBuilder.swift
// Turns a `DioramaSpec` into a `SceneBlueprint` (PLAN-GAME 4.2, docs/specs/KIT.md section 1). Owned by KIT.
// Wings of rooms on a column-and-storey grid go through `RoomBuilder`; the plinth, its stroke-lettered title,
// the sky and the light rig are generic; the envelope is the case's own geometry. The layout is computed from
// the finished tree, never typed in.
import Foundation
import simd

enum DioramaBuilder {
    typealias P = Palette

    /// True once `blueprint(for:caseFile:)` builds real dioramas.
    static let isAvailable = true

    /// The most rooms a wing may hold, and the most wings a diorama may have (PLAN-GAME 4.5).
    static let maxRoomsPerWing = 6
    static let maxWings = 2
    /// The wide envelope a wing may fit in: width, height and depth in metres.
    static let wingEnvelope = SIMD3<Float>(13, 7, 5.5)
    /// The tall envelope (decision D25): narrower and higher, for a tower. A tall wing has at most
    /// `tallWingColumns` columns and a storey of `tallWingStorey` metres or more.
    static let tallWingEnvelope = SIMD3<Float>(11, 12.5, 5.5)
    static let tallWingColumns = 3
    static let tallWingStorey: Float = 2.6

    /// The envelope a wing's grid fits in: the wide one when it fits, else the tall one when the wing keeps the
    /// tall wing's rules, else nil (the wing does not build).
    static func envelope(for wing: WingSpec) -> SIMD3<Float>? {
        let slack: Float = 1e-4
        if wing.width <= wingEnvelope.x + slack, wing.height <= wingEnvelope.y + slack { return wingEnvelope }
        if wing.width <= tallWingEnvelope.x + slack, wing.height <= tallWingEnvelope.y + slack,
           wing.columnWidths.count <= tallWingColumns, wing.storeyHeight >= tallWingStorey - slack {
            return tallWingEnvelope
        }
        return nil
    }

    /// True when the wing needs the tall envelope.
    static func isTall(_ wing: WingSpec) -> Bool { envelope(for: wing) == tallWingEnvelope }

    // Light intensities (RealityKit units; the stage treats them as 100%).
    static let heroIntensity: Float = 1_200_000
    static let selectionIntensity: Float = 600_000
    static let rimIntensity: Float = 6_000

    // Plinth and title.
    static let plinthInset: Float = 0.3
    static let plinthFoot: Float = 0.5
    static let titleCapHeight: Float = 0.17
    static let titleStroke: Float = 0.16

    // MARK: Validation

    /// Structural problems that stop a spec from building. Empty means it builds.
    static func problems(in spec: DioramaSpec) -> [String] {
        var out: [String] = []
        if spec.wings.isEmpty { out.append("no wing") }
        if spec.wings.count > maxWings { out.append("\(spec.wings.count) wings; at most \(maxWings)") }
        var rooms: [RoomID: RoomSpec] = [:]
        var wingIDs = Set<WingID>()
        for wing in spec.wings {
            if !wingIDs.insert(wing.id).inserted { out.append("wing \(wing.id.rawValue) appears twice") }
            if wing.rooms.count > maxRoomsPerWing {
                out.append("wing \(wing.id.rawValue) has \(wing.rooms.count) rooms; at most \(maxRoomsPerWing)")
            }
            if wing.columnWidths.isEmpty || wing.storeys < 1 || wing.columnWidths.contains(where: { $0 <= 0.5 }) {
                out.append("wing \(wing.id.rawValue) has no usable grid")
                continue
            }
            if envelope(for: wing) == nil {
                out.append("wing \(wing.id.rawValue) is \(wing.width) m wide and \(wing.height) m tall in "
                    + "\(wing.columnWidths.count) columns: it fits neither the wide nor the tall envelope")
            }
            var cells = Set<SIMD2<Int32>>()
            for room in wing.rooms {
                if rooms[room.id] != nil { out.append("room \(room.id.rawValue) appears twice") }
                rooms[room.id] = room
                let span = max(room.columnSpan, 1)
                guard room.column >= 0, room.column + span <= wing.columnWidths.count,
                      room.storey >= 0, room.storey < wing.storeys else {
                    out.append("room \(room.id.rawValue) lies outside wing \(wing.id.rawValue)'s grid")
                    continue
                }
                for c in room.column..<(room.column + span) {
                    if !cells.insert(SIMD2(Int32(c), Int32(room.storey))).inserted {
                        out.append("room \(room.id.rawValue) shares a cell with another room")
                    }
                }
            }
        }
        var containers = Set<String>()
        for wing in spec.wings { for room in wing.rooms { for prop in room.props { if let o = prop.opening {
            if !containers.insert(o.id).inserted { out.append("container \(o.id) appears twice") }
        } } } }
        for f in spec.figures where rooms[f.room] == nil {
            out.append("figure \(f.look.suspect.rawValue) stands in unknown room \(f.room.rawValue)")
        }
        for e in spec.evidence {
            if rooms[e.room] == nil { out.append("evidence \(e.id.rawValue) lies in unknown room \(e.room.rawValue)") }
            if let c = e.concealedIn, !containers.contains(c) {
                out.append("evidence \(e.id.rawValue) is hidden in unknown container \(c)")
            }
        }
        var pieces = Set<PieceID>()
        for p in spec.pieces {
            if !pieces.insert(p.id).inserted { out.append("piece \(p.id.rawValue) is placed twice") }
            if rooms[p.room] == nil { out.append("piece \(p.id.rawValue) lies in unknown room \(p.room.rawValue)") }
            if let c = p.concealedIn, !containers.contains(c) {
                out.append("piece \(p.id.rawValue) is hidden in unknown container \(c)")
            }
        }
        if rooms[spec.prize.homeRoom] == nil { out.append("the prize's home room is unknown") }
        if rooms[spec.prize.hidingRoom] == nil { out.append("the prize's hiding room is unknown") }
        if !containers.contains(spec.prize.hiddenIn) { out.append("the prize's container \(spec.prize.hiddenIn) is unknown") }
        if rooms[spec.briefingRoom] == nil { out.append("the briefing room is unknown") }
        var dark = Set<RoomID>()
        for id in spec.darkRooms {
            if !dark.insert(id).inserted { out.append("dark room \(id.rawValue) is listed twice") }
            guard let room = rooms[id] else { out.append("dark room \(id.rawValue) is unknown"); continue }
            if room.lamp == nil { out.append("dark room \(id.rawValue) has no lamp to light") }
        }
        return out
    }

    /// The same, with the spec held against the case it stages (D33, D38): every piece of every torn item is
    /// placed exactly once, the pieces of one item lie in different rooms, and the torn item itself is not
    /// placed (it has no prop: it exists only once its pieces are found). A placement for a piece the case
    /// does not have is passed over, like one for an item it does not have.
    static func problems(in spec: DioramaSpec, caseFile: CaseFile) -> [String] {
        var out = problems(in: spec)
        for item in caseFile.evidence where item.isTorn {
            if spec.evidence.contains(where: { $0.id == item.id }) {
                out.append("torn item \(item.id.rawValue) is placed whole; only its pieces are placed")
            }
            var rooms: [RoomID] = []
            for piece in item.pieces ?? [] {
                // Placed twice is a problem of the spec alone, reported above.
                let placements = spec.pieces.filter { $0.id == piece.id }
                if placements.isEmpty { out.append("piece \(piece.id.rawValue) of \(item.id.rawValue) is not placed") }
                if let first = placements.first { rooms.append(first.room) }
            }
            if Set(rooms).count != rooms.count {
                out.append("the pieces of \(item.id.rawValue) must lie in different rooms")
            }
        }
        return out
    }

    // MARK: Build

    static func blueprint(for spec: DioramaSpec, caseFile: CaseFile) -> SceneBlueprint? {
        guard problems(in: spec, caseFile: caseFile).isEmpty else { return nil }
        return build(spec, caseFile: caseFile)
    }

    /// What the builder learns while it builds, for the layout.
    struct Placed {
        var rooms: [RoomID: RoomBuilder] = [:]
        var roomWing: [RoomID: WingID] = [:]
        var containers: [String: SceneLayout.Box] = [:]
        var containerFixed: [String: SceneLayout.Box] = [:]
        var containerRoom: [String: RoomID] = [:]
        var containerTitle: [String: String] = [:]
        var feet: [SuspectID: (room: RoomID, at: SIMD3<Float>)] = [:]
    }

    private static func build(_ spec: DioramaSpec, caseFile: CaseFile) -> SceneBlueprint {
        let evidenceIDs = Set(caseFile.evidence.map(\.id))
        let suspectIDs = Set(caseFile.suspects.map(\.id))
        var placed = Placed()

        // Rooms, wing by wing.
        var wingRooms: [WingID: [RoomID]] = [:]
        for wing in spec.wings {
            for room in wing.rooms {
                var builder = makeRoom(room, in: wing, placed: &placed)
                // A room that starts unlit carries a mark; the layout is read from the tree (D26).
                if spec.darkRooms.contains(room.id) { builder.actor(DarkRoomsDirector.mark(for: room.id)) }
                placed.rooms[room.id] = builder
                placed.roomWing[room.id] = wing.id
                wingRooms[wing.id, default: []].append(room.id)
            }
        }

        // Evidence: concealed items sit in their container; the plugin keeps them hidden until it opens.
        var concealing = Set(spec.evidence.filter { evidenceIDs.contains($0.id) }.compactMap(\.concealedIn))
        for e in spec.evidence where evidenceIDs.contains(e.id) {
            let parts = e.parts ?? PropBuilder.evidence(e.form)
            let scale = e.scale ?? (e.parts == nil ? PropBuilder.evidenceScale(for: e.form) : 1)
            placed.rooms[e.room]?.evidence(e.id, parts, at: e.at, yaw: e.yawDegrees, scale: scale)
        }
        // The pieces of torn items (D33): each a prop with its own tap target, concealed like an item.
        let pieceIDs = Set(caseFile.evidence.flatMap { $0.pieces ?? [] }.map(\.id))
        for p in spec.pieces where pieceIDs.contains(p.id) {
            let parts = p.parts ?? PropBuilder.evidence(p.form)
            let scale = p.scale ?? (p.parts == nil ? PropBuilder.evidenceScale(for: p.form) : 1)
            placed.rooms[p.room]?.actor(pieceNode(p.id, parts, at: p.at, yaw: p.yawDegrees, scale: scale))
            if let container = p.concealedIn { concealing.insert(container) }
        }
        // Tap boxes for containers that hide evidence (the prize's container opens only in the reveal).
        for id in concealing.sorted() {
            guard let room = placed.containerRoom[id], var builder = placed.rooms[room],
                  let box = placed.containers[id] else { continue }
            let size = simd_max(box.size + SIMD3(repeating: 0.12), SIMD3(repeating: 0.36))
            builder.actor(NodeSpec(name: "container.\(id)", position: box.center - builder.origin,
                                   role: .interactable(.container(id), collision: .box(size: size, cornerRadius: 0)),
                                   castsShadow: false))
            placed.rooms[room] = builder
        }

        // Figures, and the rigs the stage will pose them with.
        for f in spec.figures where suspectIDs.contains(f.look.suspect) {
            let figure = FigureSpec(look: f.look)
            FigureRigs.shared.register(figure.rig, for: f.look.suspect, caseID: spec.caseID)
            placed.rooms[f.room]?.figure(figure, at: f.feet, yaw: f.yawDegrees)
            placed.feet[f.look.suspect] = (f.room, f.feet)
        }

        // The diorama root: plinth and title, envelope, wings, proxies, prize and the light rig.
        var diorama = NodeSpec(name: "diorama", role: .dioramaRoot)
        diorama.children += plinth(spec)
        diorama.children += spec.envelope.nodes
        for (i, var panel) in spec.envelope.facade.enumerated() {
            if case .facade? = panel.role {} else { panel.role = .facade(left: i == 0) }
            diorama.children.append(panel)
        }
        for wing in spec.wings {
            var node = NodeSpec(name: "wing.\(wing.id.rawValue)", role: .wing(wing.id))
            node.children += spec.envelope.wingNodes[wing.id] ?? []
            for id in wingRooms[wing.id] ?? [] { if let r = placed.rooms[id] { node.children.append(r.node()) } }
            diorama.children.append(node)
        }
        if spec.wings.count > 1 {
            for wing in spec.wings {
                diorama.children.append(proxy(for: wing, given: spec.envelope.proxies[wing.id], placed: placed))
            }
        }

        // The prize, hidden at the centre of its container's fixed part.
        let hideBox = placed.containerFixed[spec.prize.hiddenIn]
            ?? SceneLayout.Box(center: placed.rooms[spec.prize.hidingRoom]?.origin ?? .zero, size: .zero)
        diorama.children.append(spec.prize.parts.group("prize", position: hideBox.center, role: .prize))

        let homeOrigin = placed.rooms[spec.prize.homeRoom]?.origin ?? .zero
        let homeCentre = homeOrigin + spec.prize.home
        let display = spec.prize.display ?? ((spec.prize.parts.bounds?.size ?? SIMD3(repeating: 0.3)) * 1.5)
        diorama.children += lightRig(homeCentre: homeCentre, spec: spec, placed: placed)

        let root = NodeSpec(name: "scene", children: [Sky.node(), Sky.moonLight(), diorama])
        let prizeHome = SceneLayout.Box(center: homeCentre, size: display)
        let layout = layout(of: root, spec: spec, placed: placed, wingRooms: wingRooms, prizeHome: prizeHome,
                            caseFile: caseFile)
        return SceneBlueprint(root: root, layout: layout, caseID: spec.caseID, theme: spec.theme)
    }

    /// A piece's prop standing on a surface at `base` (room space), under its own tap target: what
    /// `RoomBuilder.evidence` builds for an item, with the piece's target and role.
    static func pieceNode(_ id: PieceID, _ parts: Parts, at base: SIMD3<Float>, yaw: Float, scale: Float) -> NodeSpec {
        let rot = MeshMath.rotation(yaw: yaw)
        let m = MeshMath.transform(position: base, rotation: rot, scale: SIMD3(repeating: scale))
        let corners = parts.bounds.map(MeshMath.corners(of:)) ?? [base]
        let box = MeshMath.box(around: corners.map { p in
            let v = m * SIMD4(p, 1)
            return SIMD3(v.x, v.y, v.z)
        }) ?? SceneLayout.Box(center: base, size: .zero)
        let collision = simd_max(box.size + SIMD3(repeating: 0.16), SIMD3(repeating: 0.36))
        let name = "piece.\(id.rawValue)"
        var prop = parts.group("\(name).prop", position: base - box.center, rotation: rot, role: .pieceProp(id))
        prop.scale = SIMD3(repeating: scale)
        return NodeSpec(name: name, position: box.center,
                        role: .interactable(.piece(id), collision: .box(size: collision, cornerRadius: 0)),
                        children: [prop])
    }

    private static func makeRoom(_ room: RoomSpec, in wing: WingSpec, placed: inout Placed) -> RoomBuilder {
        let span = max(room.columnSpan, 1)
        let interior = wing.interior(column: room.column, span: span)
        let b = wing.boundaries
        let lastColumn = room.column + span == wing.columnWidths.count
        var builder = RoomBuilder(id: room.id, title: room.title, origin: wing.roomOrigin(room), width: interior.width,
                                  leftEdge: interior.x0 - b[room.column], rightEdge: b[room.column + span] - interior.x1)
        let shell = room.shell
        builder.buildShell(leftWall: shell.leftWall, rightWall: shell.rightWall || lastColumn,
                           backOpenings: shell.backOpenings, leftWindows: shell.leftWindows,
                           rightWindows: shell.rightWindows, floorHoles: shell.floorHoles)
        for prop in room.props {
            builder.place(prop.parts, at: prop.at, yaw: prop.yawDegrees)
            guard let opening = prop.opening else { continue }
            let rot = MeshMath.rotation(yaw: prop.yawDegrees)
            var moving = Parts()
            moving.append(opening.moving, at: -opening.pivot)
            builder.actor(moving.group("opening.\(opening.id)", position: prop.at + rot.act(opening.pivot),
                                       rotation: rot, role: .opening(opening.id)))
            let e = opening.openEulerDegrees * (.pi / 180)
            let turn = simd_quatf(angle: e.y, axis: [0, 1, 0]) * simd_quatf(angle: e.x, axis: [1, 0, 0])
                * simd_quatf(angle: e.z, axis: [0, 0, 1])
            builder.actor(NodeSpec(name: openPoseName(opening.id),
                                   position: prop.at + rot.act(opening.pivot) + rot.act(opening.openOffset),
                                   rotation: rot * turn, castsShadow: false))
            var whole = prop.parts
            whole.append(opening.moving)
            let toWorld = MeshMath.transform(position: builder.origin + prop.at, rotation: rot)
            // Feet sunk into the slab are not part of the container's volume.
            let floor = builder.origin.y
            if let box = whole.bounds { placed.containers[opening.id] = above(floor, transformed(box, by: toWorld)) }
            if let box = prop.parts.bounds { placed.containerFixed[opening.id] = above(floor, transformed(box, by: toWorld)) }
            placed.containerRoom[opening.id] = room.id
            placed.containerTitle[opening.id] = opening.title
        }
        if let lamp = room.lamp {
            builder.lamp(lamp.lamp, at: lamp.at, yaw: lamp.yawDegrees, intensity: lamp.intensity)
        }
        return builder
    }

    /// A box with anything below `floor` cut off.
    static func above(_ floor: Float, _ box: SceneLayout.Box) -> SceneLayout.Box {
        let lo = box.center - box.size / 2, hi = box.center + box.size / 2
        guard lo.y < floor, hi.y > floor else { return box }
        let newLo = SIMD3(lo.x, floor, lo.z)
        return SceneLayout.Box(center: (newLo + hi) / 2, size: hi - newLo)
    }

    /// The name of the empty node that holds an opening's open pose, beside the moving part.
    static func openPoseName(_ id: String) -> String { "opening.\(id).open" }

    static func transformed(_ box: SceneLayout.Box, by m: simd_float4x4) -> SceneLayout.Box {
        MeshMath.box(around: MeshMath.corners(of: box).map { p in
            let v = m * SIMD4(p, 1)
            return SIMD3(v.x, v.y, v.z)
        }) ?? box
    }

    // MARK: Plinth and title

    /// The x and z extent of every wing together (outer wall faces), and the lowest floor.
    static func footprint(_ spec: DioramaSpec) -> (lo: SIMD2<Float>, hi: SIMD2<Float>, floor: Float) {
        var lo = SIMD2<Float>(repeating: .infinity), hi = SIMD2<Float>(repeating: -.infinity)
        var floor = Float.infinity
        for wing in spec.wings {
            lo = simd_min(lo, [wing.origin.x, wing.origin.z + RoomBuilder.backFace - RoomBuilder.wallThickness])
            hi = simd_max(hi, [wing.origin.x + wing.width, wing.origin.z + RoomBuilder.front])
            floor = min(floor, wing.origin.y)
        }
        return lo.x.isFinite ? (lo, hi, floor) : ([-1, -1], [1, 1], 0)
    }

    /// Two walnut tiers, brass rules and studs, and the title in brass strip capitals across the front.
    static func plinth(_ spec: DioramaSpec) -> [NodeSpec] {
        let (lo, hi, floor) = footprint(spec)
        let a = plinthInset, f = plinthFoot
        var p = Parts()
        p.block(from: [lo.x - a, floor - 0.62, lo.y - a], to: [hi.x + a, floor - RoomBuilder.slabThickness, hi.y + a],
                P.wood, bevel: 0.04)
        p.block(from: [lo.x - f, floor - 0.8, lo.y - f], to: [hi.x + f, floor - 0.6, hi.y + f], P.wood, bevel: 0.04)

        let front = hi.y + a
        let centreX = (lo.x + hi.x) / 2
        let titleY = floor - 0.41
        let title = String(spec.plinthTitle.prefix(24))
        let width = Lettering.width(title, stroke: titleStroke) * titleCapHeight
        let rule = min(max(width + 1.2, 2.4), hi.x - lo.x + 2 * a - 0.4)
        for y: Float in [floor - 0.29, floor - 0.53] {
            p.box([rule, 0.025, 0.03], P.brass, at: [centreX, y, front + 0.01], bevel: 0.008)
        }
        for sx: Float in [-1, 1] {
            p.add(MeshMath.box(size: SIMD3(repeating: 0.06), bevel: 0.018), P.brass,
                  at: [centreX + sx * (rule / 2 + 0.06), titleY, front + 0.01], rotation: MeshMath.rotation(roll: 45))
        }
        p.add(Lettering.mesh(title, capHeight: titleCapHeight, depth: 0.03, stroke: titleStroke), P.brass,
              at: [centreX, titleY, front + 0.018])
        return p.nodes(prefix: "plinth")
    }

    // MARK: Wing proxies

    /// The inactive wing's stand-in: the envelope's proxy when it gives one, else a generated one (the wing's
    /// outer box, a roof slab and a lit window per room). Either way it carries a `.wing` tap box.
    static func proxy(for wing: WingSpec, given: [NodeSpec]?, placed: Placed) -> NodeSpec {
        let t = RoomBuilder.wallThickness
        let x0 = wing.origin.x, x1 = wing.origin.x + wing.width
        let z0 = wing.origin.z + RoomBuilder.backFace - t, z1 = wing.origin.z + RoomBuilder.front
        let y0 = wing.origin.y - RoomBuilder.slabThickness, y1 = wing.origin.y + wing.height
        var children: [NodeSpec]
        if let given, !given.isEmpty {
            children = given
        } else {
            var p = Parts()
            p.block(from: [x0, y0, z0], to: [x1, y1 - 0.2, z1], P.wall, bevel: 0.04)
            p.block(from: [x0 - 0.08, y1 - 0.2, z0 - 0.08], to: [x1 + 0.08, y1, z1 + 0.08], P.trim, bevel: 0.03)
            for room in wing.rooms {
                guard let builder = placed.rooms[room.id] else { continue }
                let o = builder.origin
                let w = min(builder.width * 0.45, 1.6)
                p.box([w, 1.1, 0.02], P.glow, at: [o.x, o.y + 1.5, z1 + 0.012], bevel: 0)
            }
            children = p.nodes(prefix: "wingProxy.\(wing.id.rawValue)", castsShadow: false)
        }
        let box = SceneLayout.Box(center: [(x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2], size: [x1 - x0, y1 - y0, z1 - z0])
        children.append(NodeSpec(name: "wingProxy.\(wing.id.rawValue).hit", position: box.center,
                                 role: .interactable(.wing(wing.id), collision: .box(size: box.size, cornerRadius: 0)),
                                 castsShadow: false))
        return NodeSpec(name: "wingProxy.\(wing.id.rawValue)", role: .wingProxy(wing.id), castsShadow: false,
                        children: children)
    }

    // MARK: Lights

    /// Hero spot over the prize's home; selection spot and rim start on the first figure (the stage re-aims
    /// them at whoever is selected).
    static func lightRig(homeCentre: SIMD3<Float>, spec: DioramaSpec, placed: Placed) -> [NodeSpec] {
        let heroAt = homeCentre + [0, 2.5, 0.6]
        var out = [NodeSpec(
            name: "light.hero", position: heroAt, rotation: MeshMath.look(along: homeCentre - heroAt),
            light: LightSpec(kind: .spot(innerDegrees: 10, outerDegrees: 19, radius: 7), role: .hero, color: .paper,
                             intensity: heroIntensity, castsShadow: true))]
        let first = spec.figures.first.flatMap { f in placed.rooms[f.room].map { $0.origin + f.feet } }
        let feet = first ?? homeCentre
        let selAt = feet + [0, 2.6, 1.7]
        out.append(NodeSpec(
            name: "light.selection", position: selAt, rotation: MeshMath.look(along: feet + [0, 1.1, 0] - selAt),
            light: LightSpec(kind: .spot(innerDegrees: 14, outerDegrees: 26, radius: 7), role: .selection, color: .paper,
                             intensity: selectionIntensity, castsShadow: false)))
        out.append(NodeSpec(
            name: "light.rim", position: feet + [0, 1.75, -0.6],
            light: LightSpec(kind: .point(radius: 1.8), role: .rim, color: .lampWarm, intensity: rimIntensity,
                             castsShadow: false)))
        return out
    }

    // MARK: Layout

    private static func layout(of root: NodeSpec, spec: DioramaSpec, placed: Placed, wingRooms: [WingID: [RoomID]],
                               prizeHome: SceneLayout.Box, caseFile: CaseFile) -> SceneLayout {
        var suspects: [SuspectID: SceneLayout.Box] = [:]
        var suspectRoom: [SuspectID: RoomID] = [:]
        var evidence: [EvidenceID: SceneLayout.Box] = [:]
        var evidenceRoom: [EvidenceID: RoomID] = [:]
        var pieces: [PieceID: SceneLayout.Box] = [:]
        var pieceRoom: [PieceID: RoomID] = [:]
        var wingBounds: [WingID: SceneLayout.Box] = [:]
        var bounds: SceneLayout.Box?

        func visit(_ node: NodeSpec, _ parent: simd_float4x4, room: RoomID?) {
            let world = parent * MeshMath.transform(of: node)
            var room = room
            switch node.role {
            case .roomShell(let id)?: room = id
            case .dioramaRoot?: bounds = MeshMath.worldBounds(of: node, parent: parent)
            case .wing(let id)?: wingBounds[id] = MeshMath.worldBounds(of: node, parent: parent)
            case .interactable(.suspect(let id), _)?:
                suspects[id] = MeshMath.worldBounds(of: node, parent: parent)
                suspectRoom[id] = room
            case .evidenceProp(let id)?:
                evidence[id] = MeshMath.worldBounds(of: node, parent: parent)
                evidenceRoom[id] = room
            case .pieceProp(let id)?:
                pieces[id] = MeshMath.worldBounds(of: node, parent: parent)
                pieceRoom[id] = room
            default: break
            }
            for child in node.children { visit(child, world, room: room) }
        }
        visit(root, matrix_identity_float4x4, room: nil)

        var roomBoxes: [RoomID: SceneLayout.Box] = [:]
        var titles: [RoomID: String] = [:]
        for (id, r) in placed.rooms {
            roomBoxes[id] = r.interior
            titles[id] = r.title
        }
        let order = spec.wings.flatMap { $0.rooms.map(\.id) }
        let evidenceIDs = Set(caseFile.evidence.map(\.id))
        var evidenceContainer: [EvidenceID: String] = [:]
        for e in spec.evidence where evidenceIDs.contains(e.id) {
            if let c = e.concealedIn { evidenceContainer[e.id] = c }
        }
        var pieceContainer: [PieceID: String] = [:]
        for p in spec.pieces where pieces[p.id] != nil {
            if let c = p.concealedIn { pieceContainer[p.id] = c }
        }
        let hiding = placed.containers[spec.prize.hiddenIn]
            ?? SceneLayout.Box(center: roomBoxes[spec.prize.hidingRoom]?.center ?? .zero, size: SIMD3(repeating: 0.4))
        var layout = SceneLayout(
            bounds: bounds ?? SceneLayout.Box(center: .zero, size: .one), rooms: roomBoxes,
            suspects: suspects, suspectRoom: suspectRoom, evidence: evidence, evidenceRoom: evidenceRoom,
            hidingPlace: hiding, prizeHome: prizeHome,
            roomOrder: order, roomTitles: titles,
            wings: spec.wings.map(\.id), wingBounds: wingBounds,
            wingTitles: Dictionary(uniqueKeysWithValues: spec.wings.map { ($0.id, $0.title) }),
            roomWing: placed.roomWing,
            guestSpot: guestSpots(placed: placed, suspects: Set(suspects.keys),
                                  props: Array(evidence.values) + Array(pieces.values)),
            evidenceContainer: evidenceContainer, containers: placed.containers, containerRoom: placed.containerRoom,
            hidingContainer: spec.prize.hiddenIn, prizeRoom: spec.prize.homeRoom, hidingRoom: spec.prize.hidingRoom,
            briefingRoom: spec.briefingRoom)
        layout.containerTitles = placed.containerTitle
        layout.pieces = pieces
        layout.pieceRoom = pieceRoom
        layout.pieceContainer = pieceContainer
        return layout
    }

    // MARK: Guest spots (SF2)

    /// How far beside its host a visitor stands, how far inside the walls, and how clear of others.
    static let guestOffset: Float = 0.85
    static let guestWallMargin: Float = 0.35
    static let guestClearance: Float = 0.75

    /// For each figure: the first clear floor point beside it (right, left, in front, then diagonals).
    private static func guestSpots(placed: Placed, suspects: Set<SuspectID>,
                                   props: [SceneLayout.Box]) -> [SuspectID: SIMD3<Float>] {
        var out: [SuspectID: SIMD3<Float>] = [:]
        let others = placed.feet.filter { suspects.contains($0.key) }
        for (id, home) in others.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            guard let room = placed.rooms[home.room] else { continue }
            let d = guestOffset, e = guestOffset * 0.7
            let offsets: [SIMD3<Float>] = [SIMD3(d, 0, 0), SIMD3(-d, 0, 0), SIMD3(0, 0, d), SIMD3(e, 0, e),
                                           SIMD3(-e, 0, e), SIMD3(0, 0, -d)]
            let candidates = offsets.map { home.at + $0 }
            let halfWidth = room.width / 2 - guestWallMargin
            func clear(_ p: SIMD3<Float>) -> Bool {
                guard abs(p.x) <= halfWidth, p.z >= RoomBuilder.backFace + guestWallMargin,
                      p.z <= RoomBuilder.front - guestWallMargin else { return false }
                let world = room.origin + p
                for (other, o) in others where other != id {
                    let ow = (placed.rooms[o.room]?.origin ?? .zero) + o.at
                    if simd_distance(SIMD2(world.x, world.z), SIMD2(ow.x, ow.z)) < guestClearance { return false }
                }
                for box in props where abs(box.center.y - world.y) < 2.5 {
                    if simd_distance(SIMD2(world.x, world.z), SIMD2(box.center.x, box.center.z)) < guestClearance * 0.6 {
                        return false
                    }
                }
                return room.isClearFloor(at: p, radius: 0.22)
            }
            let spot = candidates.first(where: clear) ?? candidates[2]
            out[id] = room.origin + spot
        }
        return out
    }
}

extension PropBuilder {
    /// Forms are built at 1:1 and shown a little larger than life; the display case is already full size.
    static func evidenceScale(for form: EvidenceForm) -> Float {
        form == .displayCase ? 1 : evidenceScale
    }
}
