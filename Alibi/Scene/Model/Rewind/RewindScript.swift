// Scene/Model/Rewind/RewindScript.swift
// The authored movements for The Halley Lens. Every beat names what reveals it (a statement, an
// admission, a document or the briefing) and, where there is one, the case fact it rests on; tests
// check those facts' minutes and places against the beats, and every memory and evidence ID against
// the shipped case.
import Foundation
import simd

enum RewindScript {
    /// The timeline for a case, or nil when no movements are authored for it.
    static func timeline(for caseFile: CaseFile) -> RewindTimeline? {
        guard caseFile.id == "halley-lens" else { return nil }
        let known = Set(caseFile.suspects.map(\.id))
        let segments = halleyLens.filter { known.contains($0.suspect) }
        return RewindTimeline(suspects: caseFile.suspects.map(\.id), segments: segments)
    }

    static let halleyLens: [RewindSegment] = {
        let vance = SuspectID(rawValue: "vance"), park = SuspectID(rawValue: "park"), bell = SuspectID(rawValue: "bell")
        func m(_ s: String) -> MemoryID { MemoryID(rawValue: s) }
        func f(_ s: String) -> FactID { FactID(rawValue: s) }
        func seg(_ who: SuspectID, _ start: Int, _ end: Int, _ room: RoomID, _ source: RewindSource,
                 _ fact: String? = nil) -> RewindSegment {
            RewindSegment(suspect: who, start: start, end: end, room: room, source: source, fact: fact.map(f))
        }
        var s: [RewindSegment] = []

        // Everyone mingles in the reception hall until they go up for the toast (the briefing).
        for who in [vance, park, bell] {
            s.append(seg(who, 0, 88, .reception, .briefing, "f-gala-opens"))
        }

        // Dr. Vance.
        s += [
            seg(vance, 88, 92, .domeRoom, .statement(m("vance-toast")), "f-toast"),
            // The cover: down to the gift shop to count the till until the alarm at 9:15.
            seg(vance, 92, 135, .giftShop, .statement(m("vance-whereabouts"))),
            seg(vance, 90, 135, .giftShop, .statement(m("vance-gift-shop"))),
            seg(vance, 135, 181, .domeRoom, .statement(m("vance-whereabouts")), "f-discovered"),
            // What she admits: she stayed behind in the Dome Room after the toast.
            seg(vance, 92, 102, .domeRoom, .confession(m("vance-whereabouts")), "f-lens-taken"),
            // The master key: signed out for her at 8:35, back at 9:05 (her word or Theo's).
            seg(vance, 94, 96, .keyNook, .confession(m("vance-keys")), "f-key-lent"),
            seg(vance, 124, 126, .reception, .confession(m("vance-keys")), "f-key-returned"),
            seg(vance, 94, 96, .keyNook, .confession(m("park-keys")), "f-key-lent"),
            seg(vance, 124, 126, .reception, .confession(m("park-keys")), "f-key-returned"),
            // The archive, where the lens went.
            seg(vance, 102, 108, .archive, .confession(m("vance-archive")), "f-lens-hidden"),
        ]

        // Theo Park.
        s += [
            seg(park, 88, 92, .domeRoom, .statement(m("park-toast")), "f-toast"),
            // His round: the ground floor, past the gift shop, up the east stairs, then the front doors.
            seg(park, 92, 103, .reception, .statement(m("park-whereabouts"))),
            seg(park, 103, 108, .giftShop, .statement(m("park-whereabouts")), "f-park-shop"),
            seg(park, 103, 108, .giftShop, .statement(m("park-gift-shop")), "f-park-shop"),
            seg(park, 108, 120, .eastStairs, .statement(m("park-whereabouts")), "f-park-sees-bell"),
            seg(park, 113, 117, .eastStairs, .statement(m("park-stairs")), "f-park-sees-bell"),
            seg(park, 120, 181, .reception, .statement(m("park-whereabouts")), "f-key-returned"),
            // The key log and his own admission put him at the key cabinet and the front doors.
            seg(park, 94, 96, .keyNook, .record(EvidenceID(rawValue: "key-log")), "f-key-lent"),
            seg(park, 124, 126, .reception, .record(EvidenceID(rawValue: "key-log")), "f-key-returned"),
            seg(park, 94, 96, .keyNook, .confession(m("park-keys")), "f-key-lent"),
            seg(park, 124, 126, .reception, .confession(m("park-keys")), "f-key-returned"),
        ]

        // Marcus Bell.
        s += [
            seg(bell, 88, 92, .domeRoom, .statement(m("bell-toast")), "f-toast"),
            // The cover: back in the reception hall all evening.
            seg(bell, 92, 181, .reception, .statement(m("bell-whereabouts"))),
            // The coat check ticket: the camera bag at 8:48.
            seg(bell, 107, 109, .reception, .record(EvidenceID(rawValue: "coat-ticket")), "f-bell-camera"),
            seg(bell, 107, 109, .reception, .confession(m("bell-coat-check")), "f-bell-camera"),
            // What he admits: up to the Dome Room at 8:50, down the east stairs before 9:00.
            seg(bell, 109, 114, .domeRoom, .confession(m("bell-whereabouts")), "f-bell-dome"),
            seg(bell, 114, 117, .eastStairs, .confession(m("bell-stairs")), "f-park-sees-bell"),
        ]
        return s
    }()
}

/// Where stand-ins go in a room during the rewind: a row along the front of the floor, one spot per
/// suspect, clear of the stairs and counters.
enum RewindSpots {
    static let columnSpacing: Float = 0.75
    static let depth: Float = 1.65

    /// A floor point in diorama space for a room and slot.
    static func floor(in room: RoomID, slot: Int, layout: SceneLayout) -> SIMD3<Float>? {
        guard let box = layout.rooms[room] else { return nil }
        let floorY = box.center.y - box.size.y / 2
        let column = Float(slot % 3) - 1
        let maxX = box.size.x / 2 - 0.35
        let x = min(max(column * columnSpacing, -maxX), maxX)
        let z = min(depth, box.center.z + box.size.z / 2 - 0.4)
        return SIMD3<Float>(box.center.x + x, floorY, z)
    }
}
