// Features/AudioDescribed/Model/DioramaScene.swift
// Plain input for describing the diorama, and the spatial vocabulary used to say where things are.
// Pure: Foundation and simd only. Everything here is what a sighted player can see on screen; nothing
// reads the case facts, memories, claim kinds or the solution.
import Foundation
import simd

/// What the describer needs, copied out of the store: the snapshot the stage renders, the layout the
/// stage was built from, and the public names of people and things.
struct DioramaScene: Sendable {
    struct Person: Hashable, Sendable {
        var id: SuspectID
        var name: String
        var role: String
    }

    struct Item: Hashable, Sendable {
        var id: EvidenceID
        var title: String
    }

    var phase: SceneInput.Phase
    var layout: SceneLayout
    var snapshot: SceneSnapshot
    var people: [Person]
    var items: [Item]
    /// The figure being questioned, for the "present" action.
    var interviewing: SuspectID?

    func person(_ id: SuspectID) -> Person? { people.first { $0.id == id } }
    func item(_ id: EvidenceID) -> Item? { items.first { $0.id == id } }

    func name(of id: SuspectID) -> String { person(id)?.name ?? id.rawValue }
    func title(of id: EvidenceID) -> String { item(id)?.title ?? "an object" }

    var evidenceFound: Int { items.filter { snapshot.evidence[$0.id] == .collected }.count }
}

/// Words for positions. The diorama's open front faces the player (+Z), x runs left to right as the
/// player sees it, +Y is up. Directions are always given from the player's side of the model.
enum DioramaSpatial {
    /// About one adult pace in the model's metres.
    static let pace: Float = 0.75

    enum Floor: String, Sendable { case upper = "upper floor", ground = "ground floor" }
    enum Wing: String, Sendable { case left, centre, right }

    static func floor(of box: SceneLayout.Box, in bounds: SceneLayout.Box) -> Floor {
        box.center.y > bounds.center.y ? .upper : .ground
    }

    static func wing(of box: SceneLayout.Box, in bounds: SceneLayout.Box) -> Wing {
        let half = max(bounds.size.x / 2, 0.01)
        let u = (box.center.x - bounds.center.x) / half
        if u < -0.25 { return .left }
        if u > 0.25 { return .right }
        return .centre
    }

    /// "upper floor, on the left".
    static func roomPlacement(_ room: RoomID, layout: SceneLayout) -> String {
        guard let box = layout.rooms[room] else { return "" }
        let level = Self.floor(of: box, in: layout.roomBounds)
        let column = Self.wing(of: box, in: layout.roomBounds)
        let side = switch column {
        case .left: "on the left"
        case .centre: "in the middle"
        case .right: "on the right"
        }
        return "\(level.rawValue), \(side)"
    }

    /// Where a point sits inside a room: "at the back on the left", "near the front, in the middle".
    static func spot(of point: SIMD3<Float>, in room: SceneLayout.Box) -> String {
        let hx = max(room.size.x / 2, 0.01), hz = max(room.size.z / 2, 0.01)
        let u = (point.x - room.center.x) / hx
        let v = (point.z - room.center.z) / hz
        let side: String? = u < -0.3 ? "on the left" : (u > 0.3 ? "on the right" : nil)
        let depth: String? = v < -0.3 ? "at the back" : (v > 0.3 ? "near the front" : nil)
        switch (depth, side) {
        case let (d?, s?): return "\(d) \(s)"
        case let (d?, nil): return "\(d), in the middle"
        case let (nil, s?): return "halfway back, \(s)"
        case (nil, nil): return "in the middle of the room"
        }
    }

    /// Floor distance in paces, rounded, at least one.
    static func paces(from a: SIMD3<Float>, to b: SIMD3<Float>) -> Int {
        let d = simd_length(SIMD2<Float>(a.x - b.x, a.z - b.z))
        return max(1, Int((d / pace).rounded()))
    }

    static func pacesPhrase(_ n: Int) -> String { n == 1 ? "one pace" : "\(n) paces" }

    /// Rooms that share a wall or a floor with `room`, as phrases: "next to the Dome Room on the right".
    static func neighbours(of room: RoomID, layout: SceneLayout) -> [String] {
        guard let box = layout.rooms[room] else { return [] }
        let all = layout.roomBounds
        var result: [String] = []
        for other in RoomID.allCases where other != room {
            guard let o = layout.rooms[other] else { continue }
            let sameFloor = floor(of: o, in: all) == floor(of: box, in: all)
            let overlapX = min(box.center.x + box.size.x / 2, o.center.x + o.size.x / 2)
                - max(box.center.x - box.size.x / 2, o.center.x - o.size.x / 2)
            let gapX = abs(o.center.x - box.center.x) - (o.size.x + box.size.x) / 2
            if sameFloor, gapX < 0.6 {
                result.append("next to the \(other.spokenName) on the \(o.center.x < box.center.x ? "left" : "right")")
            } else if !sameFloor, overlapX > min(box.size.x, o.size.x) * 0.5 {
                result.append("\(o.center.y > box.center.y ? "below" : "above") the \(other.spokenName)")
            }
        }
        return result
    }

    /// Where something appears on screen, from its normalized device coordinates (-1...1, y up).
    static func screenRegion(ndc: SIMD2<Float>) -> String {
        let row: String? = ndc.y > 0.33 ? "top" : (ndc.y < -0.33 ? "bottom" : nil)
        let column: String? = ndc.x < -0.33 ? "left" : (ndc.x > 0.33 ? "right" : nil)
        switch (row, column) {
        case let (r?, c?): return "\(r) \(c)"
        case let (r?, nil): return r
        case let (nil, c?): return c
        case (nil, nil): return "centre"
        }
    }
}

extension SceneLayout {
    /// The union of the room boxes: the building without plinth, roof and dome.
    var roomBounds: SceneLayout.Box {
        let boxes = Array(rooms.values)
        return boxes.isEmpty ? bounds : ShotPlanner.union(boxes)
    }
}

extension RoomID {
    /// The name as it reads after "the": "Dome Room", "Reception Hall".
    var spokenName: String {
        switch self {
        case .domeRoom: "Dome Room"
        case .archive: "Archive"
        case .reception: "Reception Hall"
        case .giftShop: "Gift Shop"
        case .keyNook: "Key Nook"
        case .eastStairs: "East Stairs"
        }
    }

    /// What the room is furnished with, as drawn by the scene kit (PLAN-3D 1.1). Static set dressing only.
    var furnishings: String {
        switch self {
        case .domeRoom: "a brass telescope, a lectern and a velvet rope around the display case, with the dome open to the stars above"
        case .archive: "tall bookcases, the curator's desk under a green desk lamp, and a box of star charts"
        case .reception: "the coat check with its rack of coats, two gala tables and the front doors under a chandelier"
        case .giftShop: "a lowered shutter, the till counter and a postcard rack"
        case .keyNook: "the key cabinet and the staircase climbing to the upper floor"
        case .eastStairs: "a landing round the stairwell, a wall clock and a bench under a sconce"
        }
    }

    /// Reading order: upper floor left to right, then the ground floor.
    static let readingOrder: [RoomID] = [.archive, .domeRoom, .eastStairs, .giftShop, .reception, .keyNook]
}
