// Engine/Timeline.swift
// SF3, the Evening Clock's data: where the notebook puts people, minute by minute, and where two things in
// it cannot both be true. Pure; the notebook in, spans out. The truth is a separate call for after the
// verdict (the replay).
import Foundation

/// One placement asserted by one notebook entry.
struct TimelineSpan: Sendable, Hashable {
    var place: Whereabouts
    /// The notebook entry that asserts it.
    var source: UUID
    /// True for a statement (someone said it), false for an item (it records it).
    var isClaim: Bool

    /// Half-open minutes; a one-minute placement (`from == to`) is one minute long.
    var minutes: Range<Int> { place.minutes }
}

/// Two notebook entries that put one person in two rooms at once.
struct TimelineConflict: Sendable, Hashable {
    var a: UUID
    var b: UUID
    /// The first minute both cannot be true (minutes after `CaseMeta.clockStart`).
    var minute: Int
    var who: SuspectID
    /// The two rooms, in the order of `a` and `b`.
    var rooms: [String]
    var explanation: String

    /// The notebook's form of the conflict, for `GameState.addContradiction(_:a:b:)`.
    var finding: ContradictionFinding {
        ContradictionFinding(relation: .contradict, explanation: explanation, isAuthored: true)
    }
}

/// What the clock strip marks: one person in two rooms at one minute, however many entries say so.
struct TimelineMark: Sendable, Hashable {
    var who: SuspectID
    var minute: Int
    var rooms: Set<String>
    /// Every conflict behind the mark, in conflict order.
    var conflicts: [TimelineConflict]
}

enum Timeline {
    /// Every placement the notebook asserts. Items give their `whereabouts`; statements give, claim by claim,
    /// the cover's places for covers and deflections and the truth's for truths and admissions.
    /// Contradiction entries add nothing. Sorted by minute, then person, then notebook order.
    static func spans(notebook: [NotebookEntry], caseFile: CaseFile) -> [TimelineSpan] {
        let evidence = Dictionary(caseFile.evidence.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var memories: [MemoryID: Memory] = [:]
        for memory in caseFile.suspects.flatMap(\.memories) where memories[memory.id] == nil { memories[memory.id] = memory }
        var spans: [(order: Int, span: TimelineSpan)] = []
        for (order, entry) in notebook.enumerated() {
            var places: [Whereabouts] = []
            var isClaim = false
            switch entry.content {
            case .evidence(let id):
                guard let item = evidence[id], !item.isDecoy else { continue }
                places = item.whereabouts
            case .statement(let statement):
                isClaim = true
                for claim in statement.claims {
                    guard let id = claim.memoryID, let memory = memories[id], let kind = claim.kind else { continue }
                    places += kind == .cover || kind == .deflection ? memory.coverPlaces : memory.truthPlaces
                }
            case .contradiction:
                continue
            }
            var seen = Set<Whereabouts>()
            for place in places where seen.insert(place).inserted {
                spans.append((order, TimelineSpan(place: place, source: entry.id, isClaim: isClaim)))
            }
        }
        return spans.sorted { x, y in
            let (a, b) = (x.span.place, y.span.place)
            if a.from != b.from { return a.from < b.from }
            if a.who != b.who { return a.who.rawValue < b.who.rawValue }
            return x.order < y.order
        }.map(\.span)
    }

    /// Pairs of entries that put one person in two rooms in overlapping minutes: one conflict per pair of
    /// entries and person, at the first minute they clash. Entries never conflict with themselves.
    static func conflicts(in spans: [TimelineSpan], caseFile: CaseFile) -> [TimelineConflict] {
        var sources: [UUID] = []
        for span in spans where !sources.contains(span.source) { sources.append(span.source) }
        let rank = Dictionary(sources.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        struct Key: Hashable { var a: UUID; var b: UUID; var who: SuspectID }
        var found: [Key: (minute: Int, rooms: [String])] = [:]
        var order: [Key] = []
        for (i, x) in spans.enumerated() {
            for y in spans[(i + 1)...] {
                guard x.source != y.source, x.place.who == y.place.who, x.place.room != y.place.room,
                      x.minutes.overlaps(y.minutes) else { continue }
                let (first, second) = rank[x.source, default: 0] <= rank[y.source, default: 0] ? (x, y) : (y, x)
                let key = Key(a: first.source, b: second.source, who: x.place.who)
                let minute = max(x.minutes.lowerBound, y.minutes.lowerBound)
                if let existing = found[key], existing.minute <= minute { continue }
                if found[key] == nil { order.append(key) }
                found[key] = (minute, [first.place.room, second.place.room])
            }
        }
        let names = Dictionary(caseFile.suspects.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return order.map { key in
            let (minute, rooms) = found[key]!
            let name = names[key.who] ?? key.who.rawValue
            let explanation = "\(name) cannot be in the \(roomName(rooms[0])) and the \(roomName(rooms[1])) at "
                + "\(clock(minute, caseFile: caseFile))."
            return TimelineConflict(a: key.a, b: key.b, minute: minute, who: key.who, rooms: rooms,
                                    explanation: explanation)
        }.sorted { $0.minute != $1.minute ? $0.minute < $1.minute : $0.who.rawValue < $1.who.rawValue }
    }

    /// The conflicts grouped as the clock strip shows them: one mark per person, minute and pair of rooms.
    static func marks(in conflicts: [TimelineConflict]) -> [TimelineMark] {
        var marks: [TimelineMark] = []
        for conflict in conflicts {
            let rooms = Set(conflict.rooms)
            if let i = marks.firstIndex(where: { $0.who == conflict.who && $0.minute == conflict.minute && $0.rooms == rooms }) {
                marks[i].conflicts.append(conflict)
            } else {
                marks.append(TimelineMark(who: conflict.who, minute: conflict.minute, rooms: rooms, conflicts: [conflict]))
            }
        }
        return marks
    }

    /// Where everyone really was: facts with a room and a minute, genuine items' records, and every memory's
    /// truth. Deduplicated, sorted by minute then person. For the replay, after the verdict only.
    static func truth(caseFile: CaseFile) -> [Whereabouts] {
        var places: [Whereabouts] = []
        for fact in caseFile.facts {
            guard let room = fact.room, let minute = fact.minute else { continue }
            places += fact.who.map { Whereabouts(who: $0, room: room, from: minute, to: minute) }
        }
        places += caseFile.evidence.filter { !$0.isDecoy }.flatMap(\.whereabouts)
        places += caseFile.suspects.flatMap(\.memories).flatMap(\.truthPlaces)
        var seen = Set<Whereabouts>()
        return places.filter { seen.insert($0).inserted }.sorted { a, b in
            if a.from != b.from { return a.from < b.from }
            if a.who != b.who { return a.who.rawValue < b.who.rawValue }
            if a.to != b.to { return a.to < b.to }
            return a.room < b.room
        }
    }

    /// `truth(caseFile:)` once the case has a verdict; nothing before.
    static func truth(caseFile: CaseFile, state: GameState) -> [Whereabouts] {
        state.verdict == nil ? [] : truth(caseFile: caseFile)
    }

    // MARK: Words

    /// "8:55" for a minute after the case's clock start (12-hour, no suffix, as the cases write times).
    static func clock(_ minute: Int, caseFile: CaseFile) -> String {
        let total = ((caseFile.meta.clockStart + minute) % (24 * 60) + 24 * 60) % (24 * 60)
        let hour = (total / 60) % 12 == 0 ? 12 : (total / 60) % 12
        return "\(hour):" + String(format: "%02d", total % 60)
    }

    /// "giftShop" -> "gift shop". Room titles live in the layout; the engine only has the ID.
    static func roomName(_ id: String) -> String {
        var words: [String] = []
        var current = ""
        for character in id {
            if character.isUppercase, !current.isEmpty {
                words.append(current)
                current = ""
            }
            current.append(character)
        }
        if !current.isEmpty { words.append(current) }
        return words.map { $0.lowercased() }.joined(separator: " ")
    }
}

extension Whereabouts {
    /// Half-open minutes; a one-minute placement (`from == to`) is one minute long.
    var minutes: Range<Int> { from..<max(to, from + 1) }
}
