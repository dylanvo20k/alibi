// Scene/Model/Directors/DarkRoomsDirector.swift
// Dark rooms (decision D26): which rooms of the diorama show unlit, and what that keeps out of reach. Pure.
// A room is dark from the moment the case opens until the player lights its lamp; the reveal, the replay
// and the Evening Clock show every room lit. `SceneDirector` calls `direct` last.
import Foundation

struct DarkRoomsSceneInput: Sendable, Hashable {
    /// The rooms of the staged diorama that start unlit, in reading order.
    var startDark: [RoomID] = []
    /// The ones whose lamp the player has lit in this game.
    var lit: Set<RoomID> = []

    /// The rooms still dark.
    var dark: Set<RoomID> { Set(startDark).subtracting(lit) }
}

enum DarkRoomsDirector {
    /// How long a lamp takes to come up once it is lit, and the plain fade used with Reduce Motion.
    static let warmUp: Double = 0.9
    static let crossFade: Double = 0.4

    /// Writes the dark rooms into the snapshot while the case is being investigated (the briefing shows them
    /// too, so the case opens on a house with dark rooms). Nothing the scene points at may lie in the dark:
    /// a highlight on an item or container of a dark room is dropped.
    static func direct(_ input: SceneInput, layout: SceneLayout?, into snapshot: inout SceneSnapshot) {
        switch input.phase {
        case .briefing, .investigation:
            var dark = input.features.darkRooms.dark
            if let layout { dark = dark.filter { layout.rooms[$0] != nil } }
            snapshot.dark = dark
        case .title, .cabinet, .verdict:
            snapshot.dark = []
        }
        if let target = snapshot.highlight, let layout, darkRoom(of: target, dark: snapshot.dark, layout: layout) != nil {
            snapshot.highlight = nil
        }
    }

    /// The snapshot with every lamp lit, for the views of the evening that are not the player's search (the
    /// Evening Clock; the reveal and the replay are lit by their phase).
    static func lit(_ snapshot: SceneSnapshot) -> SceneSnapshot {
        var snapshot = snapshot
        snapshot.dark = []
        return snapshot
    }

    /// The dark room that keeps `target` out of reach: an item, a piece of a torn item or a container cannot
    /// be examined, taken or opened while its room is dark. Nil for everything else; a suspect standing in
    /// the dark can always be selected and questioned.
    static func darkRoom(of target: SceneTarget, dark: Set<RoomID>, evidenceRoom: [EvidenceID: RoomID],
                         containerRoom: [String: RoomID], pieceRoom: [PieceID: RoomID] = [:]) -> RoomID? {
        guard !dark.isEmpty else { return nil }
        let room: RoomID? = switch target {
        case .evidence(let id): evidenceRoom[id]
        case .piece(let id): pieceRoom[id]
        case .container(let id): containerRoom[id]
        case .room, .suspect, .background, .wing, .caseModel, .coldCaseDrawer: nil
        }
        return room.flatMap { dark.contains($0) ? $0 : nil }
    }

    static func darkRoom(of target: SceneTarget, dark: Set<RoomID>, layout: SceneLayout) -> RoomID? {
        darkRoom(of: target, dark: dark, evidenceRoom: layout.evidenceRoom, containerRoom: layout.containerRoom,
                 pieceRoom: layout.pieceRoom)
    }

    /// The level each room's lamp is given: nothing while the room is dark. The lamp keeps its place in the
    /// rig (a level of 0, not a missing one), so its unlit globe stays in view.
    static func lampLevels(_ levels: [RoomID: Float], dark: Set<RoomID>) -> [RoomID: Float] {
        guard !dark.isEmpty else { return levels }
        var levels = levels
        for room in dark where levels[room] != nil { levels[room] = 0 }
        return levels
    }

    // MARK: The mark in the blueprint

    /// The empty node the builder leaves in a room that starts unlit. A blueprint's dark rooms are read back
    /// from its tree, like the rest of what the layout knows.
    static func markName(for room: RoomID) -> String { "room.\(room.rawValue).startsDark" }

    static func mark(for room: RoomID) -> NodeSpec {
        NodeSpec(name: markName(for: room), castsShadow: false)
    }
}

extension SceneBlueprint {
    /// The rooms that start unlit (D26), in the layout's reading order.
    var darkRooms: [RoomID] {
        var marked = Set<String>()
        func visit(_ node: NodeSpec) {
            if node.name.hasSuffix(".startsDark") { marked.insert(node.name) }
            for child in node.children { visit(child) }
        }
        visit(root)
        guard !marked.isEmpty else { return [] }
        return layout.orderedRooms.filter { marked.contains(DarkRoomsDirector.markName(for: $0)) }
    }

    /// The rooms that have a lamp of their own; only these can start dark.
    var lampRooms: Set<RoomID> {
        var rooms = Set<RoomID>()
        func visit(_ node: NodeSpec) {
            if case .roomLamp(let room)? = node.light?.role { rooms.insert(room) }
            for child in node.children { visit(child) }
        }
        visit(root)
        return rooms
    }
}
