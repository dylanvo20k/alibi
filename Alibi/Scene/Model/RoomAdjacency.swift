// Scene/Model/RoomAdjacency.swift
// Which rooms of the diorama share a wall or a floor, from the room interiors in the layout.
import Foundation
import simd

enum RoomAdjacency {
    /// Largest gap between two interiors that still counts as one wall or slab between them (metres).
    static let maxGap: Float = 0.5
    /// Smallest overlap along the shared face for the rooms to count as touching (metres).
    static let minOverlap: Float = 0.5

    /// True when the two interiors face each other across one wall or one floor slab.
    static func touches(_ a: SceneLayout.Box, _ b: SceneLayout.Box) -> Bool {
        let gaps = (0..<3).map { axis -> Float in
            abs(a.center[axis] - b.center[axis]) - (a.size[axis] + b.size[axis]) / 2
        }
        // Separated along exactly one axis (by a thin wall), overlapping well along the other two.
        let separated = gaps.indices.filter { gaps[$0] > -minOverlap }
        guard separated.count == 1, let axis = separated.first else { return false }
        return gaps[axis] <= maxGap
    }

    /// Unordered room pairs that touch.
    static func adjacentRooms(in layout: SceneLayout) -> Set<Set<RoomID>> {
        var result = Set<Set<RoomID>>()
        let rooms = RoomID.allCases.filter { layout.rooms[$0] != nil }
        for (i, a) in rooms.enumerated() {
            for b in rooms[(i + 1)...] where touches(layout.rooms[a]!, layout.rooms[b]!) {
                result.insert([a, b])
            }
        }
        return result
    }

    /// Suspects who stand in touching rooms (never in the same room twice over), in case order.
    static func neighbouringSuspects(in layout: SceneLayout, order: [SuspectID]) -> [SuspectPair] {
        let adjacent = adjacentRooms(in: layout)
        var pairs: [SuspectPair] = []
        for (i, a) in order.enumerated() {
            for b in order[(i + 1)...] {
                guard let ra = layout.suspectRoom[a], let rb = layout.suspectRoom[b] else { continue }
                if ra == rb || adjacent.contains([ra, rb]) { pairs.append(SuspectPair(a, b)) }
            }
        }
        return pairs
    }
}
