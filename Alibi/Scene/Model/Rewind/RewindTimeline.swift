// Scene/Model/Rewind/RewindTimeline.swift
// "Rewind the evening": where each suspect says they were at a given minute, against where they are
// known to have been. Pure data: the stage draws a `RewindFrame`, the UI scrubs the minute.
import Foundation

/// What puts a suspect somewhere at some time. Only things the player has actually learned count.
enum RewindSource: Hashable, Sendable {
    /// Public knowledge from the briefing.
    case briefing
    /// The suspect's own account: known once any non-admission claim of this memory was served.
    case statement(MemoryID)
    /// An admission: known once the admission claim of this memory was served (the story broke).
    case confession(MemoryID)
    /// A document: known once the evidence is in the notebook.
    case record(EvidenceID)

    /// Claims are what people say; the rest is established.
    var layer: RewindLayer {
        if case .statement = self { .claimed } else { .confirmed }
    }
}

enum RewindLayer: Hashable, Sendable { case claimed, confirmed }

/// One authored beat: `suspect` was (or says they were) in `room` for minutes `start..<end`.
struct RewindSegment: Hashable, Sendable {
    var suspect: SuspectID
    var start: Int                   // minutes after 19:00, inclusive
    var end: Int                     // exclusive
    var room: RoomID
    var source: RewindSource
    /// The case fact this beat rests on, if any. Tests check its minute and place against the beat.
    var fact: FactID?

    func covers(_ minute: Int) -> Bool { minute >= start && minute < end }
    var length: Int { end - start }
}

/// Everything the player has learned so far, read from the engine state.
struct RewindKnowledge: Hashable, Sendable {
    var statements: Set<MemoryID> = []
    var confessions: Set<MemoryID> = []
    var records: Set<EvidenceID> = []

    func knows(_ source: RewindSource) -> Bool {
        switch source {
        case .briefing: true
        case .statement(let memory): statements.contains(memory)
        case .confession(let memory): confessions.contains(memory)
        case .record(let evidence): records.contains(evidence)
        }
    }

    /// Served claims from every transcript (`ClaimID` is "<memoryID>/<kind>"), broken memories, and the
    /// evidence in the notebook.
    init(state: GameState?) {
        guard let state else { return }
        for message in state.transcripts.values.joined() {
            guard let reply = message.reply else { continue }
            for claim in reply.claims {
                guard let (memory, kind) = Self.split(claim) else { continue }
                if kind == .admission { confessions.insert(memory) } else { statements.insert(memory) }
            }
            confessions.formUnion(reply.brokeMemories)
        }
        for entry in state.notebook {
            if case .evidence(let id) = entry.content { records.insert(id) }
        }
    }

    init(statements: Set<MemoryID> = [], confessions: Set<MemoryID> = [], records: Set<EvidenceID> = []) {
        self.statements = statements
        self.confessions = confessions
        self.records = records
    }

    static func split(_ claim: ClaimID) -> (MemoryID, ClaimKind)? {
        guard let slash = claim.rawValue.lastIndex(of: "/"),
              let kind = ClaimKind(rawValue: String(claim.rawValue[claim.rawValue.index(after: slash)...]))
        else { return nil }
        return (MemoryID(rawValue: String(claim.rawValue[..<slash])), kind)
    }
}

/// How one suspect stands at one minute.
enum RewindStatus: Hashable, Sendable {
    /// Nothing known: no figure is drawn.
    case unaccounted
    /// Only their own word: a ghost.
    case claimed
    /// Established, and their word (if any) agrees: a solid figure.
    case confirmed
    /// Established somewhere other than where they say: a solid figure and a red ghost.
    case contradicted
}

struct RewindFigure: Hashable, Sendable {
    var suspect: SuspectID
    var claimed: RoomID?
    var confirmed: RoomID?
    /// The stand-in spot in a room (0, 1, 2...), so two figures in one room never overlap.
    var slot: Int

    var status: RewindStatus {
        switch (claimed, confirmed) {
        case (nil, nil): .unaccounted
        case (_?, nil): .claimed
        case (let c?, let k?): c == k ? .confirmed : .contradicted
        case (nil, _?): .confirmed
        }
    }

    /// Where the ghost stands: the claimed room unless the claim is already borne out.
    var ghostRoom: RoomID? { status == .claimed || status == .contradicted ? claimed : nil }
    /// Where the solid figure stands.
    var solidRoom: RoomID? { confirmed }
}

/// What the stage draws for one minute of the evening.
struct RewindFrame: Hashable, Sendable {
    var minute: Int
    var figures: [SuspectID: RewindFigure]
}

struct RewindTimeline: Sendable {
    static let range = 0...180       // 7 pm to 10 pm

    var suspects: [SuspectID]
    var segments: [RewindSegment]

    /// The segment that wins at a minute in one layer: the shortest known one covering it (the most
    /// specific), and among equals the one authored last.
    func segment(for suspect: SuspectID, at minute: Int, layer: RewindLayer,
                 knowing knowledge: RewindKnowledge) -> RewindSegment? {
        var best: RewindSegment?
        for s in segments where s.suspect == suspect && s.source.layer == layer && s.covers(minute)
            && knowledge.knows(s.source) {
            if best == nil || s.length <= best!.length { best = s }
        }
        return best
    }

    func frame(at minute: Int, knowing knowledge: RewindKnowledge) -> RewindFrame {
        let m = min(max(minute, Self.range.lowerBound), Self.range.upperBound)
        var figures: [SuspectID: RewindFigure] = [:]
        for (index, id) in suspects.enumerated() {
            figures[id] = RewindFigure(
                suspect: id,
                claimed: segment(for: id, at: m, layer: .claimed, knowing: knowledge)?.room,
                confirmed: segment(for: id, at: m, layer: .confirmed, knowing: knowledge)?.room,
                slot: index)
        }
        return RewindFrame(minute: m, figures: figures)
    }

    /// Minutes worth a tick on the scrubber: where any known beat begins, and whether a contradiction
    /// starts there. Sorted, without the very start of the evening.
    func marks(knowing knowledge: RewindKnowledge) -> [RewindMark] {
        let starts = Set(segments.filter { knowledge.knows($0.source) }.map(\.start))
            .filter { Self.range.contains($0) && $0 > Self.range.lowerBound }
        return starts.sorted().map { minute in
            let frame = frame(at: minute, knowing: knowledge)
            return RewindMark(minute: minute, isContradiction: frame.figures.values.contains { $0.status == .contradicted })
        }
    }

    /// The minutes at which any known story falls apart, for "jump to the next lie".
    func contradictionMinutes(knowing knowledge: RewindKnowledge) -> [Int] {
        var result: [Int] = []
        var previous = false
        for minute in Self.range {
            let now = frame(at: minute, knowing: knowledge).figures.values.contains { $0.status == .contradicted }
            if now && !previous { result.append(minute) }
            previous = now
        }
        return result
    }

    /// "8:38 pm" for a minute after 19:00.
    static func clock(_ minute: Int) -> String {
        let total = 19 * 60 + minute
        let hour24 = total / 60, mins = total % 60
        let hour = hour24 > 12 ? hour24 - 12 : hour24
        return String(format: "%d:%02d %@", hour, mins, hour24 >= 12 ? "pm" : "am")
    }
}

struct RewindMark: Hashable, Sendable {
    var minute: Int
    var isContradiction: Bool
}

extension RoomID {
    /// Plain room name for captions.
    var rewindName: String {
        switch self {
        case .domeRoom: "Dome Room"
        case .archive: "Archive"
        case .reception: "Reception"
        case .giftShop: "Gift shop"
        case .keyNook: "Key nook"
        case .eastStairs: "East stairs"
        default: rawValue
        }
    }

    /// The diorama room for a case fact's `place`, or nil when it is not a room in the scene.
    static func rewindRoom(forPlace place: String) -> RoomID? {
        switch place.lowercased() {
        case "reception hall", "front doors", "coat check": .reception
        case "gift shop": .giftShop
        case "dome room": .domeRoom
        case "key cabinet": .keyNook
        case "archive": .archive
        case "east stairs": .eastStairs
        default: nil
        }
    }
}
