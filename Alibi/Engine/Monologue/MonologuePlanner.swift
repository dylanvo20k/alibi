import Foundation

// The detective's inner monologue, which is also the game's Sergeant (SF4): a limited hint that recaps the
// notebook and points at the next step of the cheapest route to a proven case, at the strength the player
// asks for. Everything here is pure. The brief is built only from what the player holds (notebook entries)
// and what they have heard (transcripts), plus case words the player may be told at that strength: a
// suspect's name, a topic label, an item's title, a room's title. Facts, the solution and unheard memory
// text never enter it.

/// One step of the route, worded at one strength. Nudges name nothing; directions name who or where;
/// answers name the exact move.
enum MonologueLead: Sendable, Hashable {
    // MARK: Nudges
    /// Nothing found and nobody heard yet: go and look around.
    case firstLook
    /// Something is still out in the rooms.
    case lookAgain
    /// Someone has not been asked the right question.
    case unasked
    /// A story and something in the notebook disagree.
    case doesNotSquare
    /// Something said is worth writing down.
    case worthKeeping
    /// The notebook may already hold enough.
    case enoughToClose
    /// No route fits the questions left: decide with what is there.
    case stuck

    // MARK: Directions
    /// Search this room (nil: the rooms in general).
    case searchRoom(room: String?)
    /// Talk to this suspect.
    case talkTo(suspect: SuspectID, name: String)
    /// This suspect's account of `topic` does not hold up against the notebook.
    case pressOn(suspect: SuspectID, name: String, topic: String)
    /// What this suspect said about `topic` belongs in the notebook.
    case pinFrom(suspect: SuspectID, name: String, topic: String)
    /// These items, already in hand, tell the story together.
    case reviewAndDecide(items: [String])

    // MARK: Answers
    /// Take this item (from this room, when known).
    case take(item: String, room: String?)
    /// Ask this suspect about `topic`.
    case ask(suspect: SuspectID, name: String, topic: String)
    /// Show `item` to this suspect; `story` is what the player heard them say, if anything.
    case confront(suspect: SuspectID, name: String, story: String?, item: String)
    /// Pin this suspect's statement about `topic`.
    case pin(suspect: SuspectID, name: String, topic: String)
    /// Ask this suspect anything in this approach, to win their trust (SF1).
    case warmUp(suspect: SuspectID, name: String, approach: Approach)
    /// Accuse this suspect and cite these items.
    case accuse(suspect: SuspectID, name: String, cite: [String])

    var strength: HintStrength {
        switch self {
        case .firstLook, .lookAgain, .unasked, .doesNotSquare, .worthKeeping, .enoughToClose, .stuck: .nudge
        case .searchRoom, .talkTo, .pressOn, .pinFrom, .reviewAndDecide: .direction
        case .take, .ask, .confront, .pin, .warmUp, .accuse: .answer
        }
    }

    /// The suspect the lead points at, for a "go to" button.
    var suspect: SuspectID? {
        switch self {
        case .talkTo(let id, _), .pressOn(let id, _, _), .pinFrom(let id, _, _), .ask(let id, _, _),
             .confront(let id, _, _, _), .pin(let id, _, _), .warmUp(let id, _, _): id
        case .accuse, .firstLook, .lookAgain, .unasked, .doesNotSquare, .worthKeeping, .enoughToClose, .stuck,
             .searchRoom, .reviewAndDecide, .take: nil
        }
    }

    /// Words a generated pointer must mention at least one of, so it stays on the lead. Empty: anything goes.
    var anchors: [String] {
        switch self {
        case .firstLook, .lookAgain, .unasked, .doesNotSquare, .worthKeeping, .enoughToClose, .stuck: []
        case .searchRoom(let room): room.map { [$0] } ?? []
        case .talkTo(_, let name), .warmUp(_, let name, _): [name]
        case .pressOn(_, let name, let topic), .pinFrom(_, let name, let topic): [name, topic]
        case .reviewAndDecide(let items): items
        case .take(let item, let room): [item] + (room.map { [$0] } ?? [])
        case .ask(_, let name, let topic), .pin(_, let name, let topic): [name, topic]
        case .confront(_, let name, _, let item): [name, item]
        case .accuse(_, let name, _): [name]
        }
    }

    /// A plain statement of the lead, for the model prompt and accessibility.
    var plainText: String {
        switch self {
        case .firstLook:
            "Nothing has been collected yet. The detective should look around the scene and take what they find."
        case .lookAgain:
            "Not everything in this place has made it into the notebook yet."
        case .unasked:
            "Someone here has not been asked the right question yet."
        case .doesNotSquare:
            "Something already in the notebook does not square with a story someone is telling."
        case .worthKeeping:
            "Something a suspect said is worth keeping, and it is not in the notebook yet."
        case .enoughToClose:
            "The notebook may already hold enough to close the case."
        case .stuck:
            "There are no questions left that would change the case. Review the notebook and decide."
        case .searchRoom(let room):
            if let room { "Search the \(room) again: there is something there worth taking." }
            else { "Search the rooms again: there is something there worth taking." }
        case .talkTo(_, let name):
            "\(name) knows more than they have said. Talk to \(name)."
        case .pressOn(_, let name, let topic):
            "\(name)'s account of \(topic) does not hold up against something in the notebook."
        case .pinFrom(_, let name, let topic):
            "What \(name) said about \(topic) belongs in the notebook. Pin it."
        case .reviewAndDecide(let items):
            "\(MonologuePlanner.capitalizedFirst(MonologuePlanner.theList(items))) already \(items.count == 1 ? "tells" : "tell") the story. Read the notebook again and decide."
        case .take(let item, let room):
            if let room { "Take the \(item) from the \(room)." } else { "Find the \(item) and take it." }
        case .ask(_, let name, let topic):
            "Ask \(name) about \(topic)."
        case .confront(_, let name, let story, let item):
            if let story { "\(name) said: \"\(story)\". The \(item) says otherwise. Show the \(item) to \(name)." }
            else { "Show the \(item) to \(name)." }
        case .pin(_, let name, let topic):
            "Pin \(name)'s statement about \(topic) to the notebook."
        case .warmUp(_, let name, let approach):
            switch approach {
            case .warm: "\(name) will say more to a kinder voice. Ask \(name) something, more gently."
            case .pressing: "\(name) gives way under pressure. Press \(name) harder."
            case .neutral: "\(name) answers plain questions best. Keep asking \(name), plainly."
            }
        case .accuse(_, let name, let cite):
            "Accuse \(name), and cite \(MonologuePlanner.theList(cite))."
        }
    }
}

/// What the monologue may talk about: notebook lines, the chosen lead, and the names it may use.
struct MonologueBrief: Sendable, Hashable {
    var caseTitle: String
    /// One line per notebook entry, newest last, clipped. Only text the player can already read.
    var notebook: [String]
    var lead: MonologueLead
    /// The next thing to take lies in this room and its lamp is not lit (decision D26). The lead then names
    /// the room at most, never the item, and the thought's pointer is the Sergeant's own line.
    var darkRoom: String?
    /// The next thing to take is a piece of a torn item (D38): the thought's pointer is this line, the
    /// Sergeant's own, at the strength asked for. The lead behind it names the room at most.
    var tornLine: String?
    /// A thought that can only say a room is still dark does not use one of the case's thoughts (decision
    /// D35): lighting a lamp is free, so being told to is too.
    var isFree: Bool { darkRoom != nil }
    var strength: HintStrength { lead.strength }
    /// Every line given to the voice, for grounding checks on generated text.
    var sourceText: String {
        ([caseTitle] + notebook + [lead.plainText]).joined(separator: "\n")
    }

    /// The thought as the player reads it. While a dark room is in the way, the pointer says so in fixed
    /// words whatever the voice made of the lead; a pointer at a piece of a torn item is fixed too, so it can
    /// never say what the whole will show; otherwise the thought is the voice's.
    func settled(_ thought: MonologueThought) -> MonologueThought {
        var thought = thought
        if let darkRoom {
            thought.nudge = MonologuePlanner.darkRoomLine(darkRoom)
            thought.darkRoom = darkRoom
        } else if let tornLine {
            thought.nudge = tornLine
        }
        return thought
    }
}

/// A finished thought, ready to show.
struct MonologueThought: Sendable, Hashable, Identifiable {
    enum Origin: Sendable, Hashable { case model, scripted }
    var id = UUID()
    /// Two or three sentences in the detective's voice summarizing the notebook.
    var recap: String
    /// One or two sentences pointing at the lead.
    var nudge: String
    var lead: MonologueLead
    var origin: Origin
    /// Set when the thought only says that this room is still dark (D26): thinking harder would say it again.
    var darkRoom: String?
    var strength: HintStrength { lead.strength }
}

/// Something that turns a brief into a thought in the detective's voice. Never throws: falls back to templates.
protocol Monologuing: Sendable {
    func think(_ brief: MonologueBrief, hintNumber: Int) async -> MonologueThought
}

enum MonologuePlanner {
    static let maxNotebookLines = 8
    static let maxLineCharacters = 160
    static let maxStoryCharacters = 110

    /// The brief for a thought of `strength`. `rooms` gives the room title for each item, from the diorama's
    /// layout; without it directions speak of "the rooms". `minds` gives rapport for guarded memories (SF1).
    /// `darkRooms` gives the room title for each item that lies in a room still dark (D26). `pieces` gives
    /// the same three things for the pieces of torn items (D38): room, container and dark room.
    static func brief(caseFile: CaseFile, state: GameState, strength: HintStrength = .nudge,
                      rooms: [EvidenceID: String] = [:], minds: [SuspectID: MindSnapshot] = [:],
                      darkRooms: [EvidenceID: String] = [:], pieces: PieceSites = PieceSites()) -> MonologueBrief {
        let notebook = notebookLines(caseFile: caseFile, state: state)
        let step = HintRoute.plan(caseFile: caseFile, state: state, minds: minds)?.first
        if let step, let room = HintRoute.darkRoom(before: step, darkRooms: darkRooms, darkPieces: pieces.dark) {
            return MonologueBrief(caseTitle: caseFile.title, notebook: notebook,
                                  lead: darkRoomLead(room, strength: strength), darkRoom: room)
        }
        let lead = lead(to: step, caseFile: caseFile, state: state, strength: strength, rooms: rooms, pieces: pieces)
        var brief = MonologueBrief(caseTitle: caseFile.title, notebook: notebook, lead: lead)
        if case .piece(let piece)? = step, lead != .firstLook {
            brief.tornLine = tornLine(piece, strength: strength, state: state, pieces: pieces)
        }
        return brief
    }

    // MARK: Dark rooms (D26)

    /// What the Sergeant says while the next item lies in a dark room. He never points at the item.
    static func darkRoomLine(_ room: String) -> String {
        "\(capitalizedFirst("the \(room)")) is still dark. Light its lamp first."
    }

    /// The lead behind that line, for the voice's recap and the "go to" button: a nudge names nothing, and
    /// anything stronger names the room. It is never an answer, and the thought is free (`MonologueBrief.isFree`).
    static func darkRoomLead(_ room: String, strength: HintStrength) -> MonologueLead {
        strength == .nudge ? .lookAgain : .searchRoom(room: room)
    }

    // MARK: Torn evidence (D38)

    /// The words a lead may use for a piece of a torn item. It never borrows the piece's title or the item's:
    /// either would begin to say what the whole shows.
    static let tornPieceName = "torn piece"

    /// What the Sergeant says when the next thing to take is a piece of a torn item. A nudge: something was
    /// torn up, and how many of its pieces are in hand. A direction: the room of a missing piece. An answer:
    /// where in that room, the container if it is in one. He never says what the whole will show.
    static func tornLine(_ piece: PieceID, strength: HintStrength, state: GameState, pieces: PieceSites) -> String {
        let room = pieces.rooms[piece]
        switch strength {
        case .nudge:
            let all = state.item(of: piece).map { state.pieces(of: $0) } ?? []
            return "Something was torn up here. \(piecesInHand(all.filter(state.hasFound).count, of: all.count))"
        case .direction:
            guard let room else { return "A piece of what was torn up is still out in the rooms." }
            return "A piece of what was torn up is in the \(room)."
        case .answer:
            guard let room else { return "A piece of what was torn up is still out in the rooms. Find it and take it." }
            if let container = pieces.containers[piece] {
                return "A piece of what was torn up is in the \(room), inside \(container). Open it and take the piece."
            }
            return "A piece of what was torn up lies in the open in the \(room). Take it."
        }
    }

    /// "None of its three pieces is in hand yet.", "One of its three pieces is in hand.", "Two ... are in hand."
    static func piecesInHand(_ found: Int, of total: Int) -> String {
        let words = ["no", "one", "two", "three", "four"]
        func word(_ n: Int) -> String { n < words.count ? words[n] : "\(n)" }
        let pieces = "its \(word(total)) pieces"
        switch found {
        case 0: return "None of \(pieces) is in hand yet."
        case 1: return "One of \(pieces) is in hand."
        default: return "\(capitalizedFirst(word(found))) of \(pieces) are in hand."
        }
    }

    // MARK: Notebook recap

    static func notebookLines(caseFile: CaseFile, state: GameState) -> [String] {
        let lines = state.notebook.map { entry -> String in
            switch entry.content {
            case .evidence(let id):
                let item = caseFile.evidence.first { $0.id == id }
                return clip("\(item?.title ?? id.rawValue): \(item?.detail ?? "")", maxLineCharacters)
            case .statement(let statement):
                return clip("\(name(statement.suspect, in: caseFile)) said: \"\(statement.text)\"", maxLineCharacters)
            case .contradiction(_, _, let explanation):
                return clip("Noted conflict: \(explanation)", maxLineCharacters)
            }
        }
        return Array(lines.suffix(maxNotebookLines))
    }

    // MARK: Lead

    /// The next step of the route, worded at `strength`.
    static func lead(caseFile: CaseFile, state: GameState, strength: HintStrength = .nudge,
                     rooms: [EvidenceID: String] = [:], minds: [SuspectID: MindSnapshot] = [:],
                     pieces: PieceSites = PieceSites()) -> MonologueLead {
        lead(to: HintRoute.plan(caseFile: caseFile, state: state, minds: minds)?.first, caseFile: caseFile,
             state: state, strength: strength, rooms: rooms, pieces: pieces)
    }

    /// The lead to `step`, the route's first (nil: there is no route).
    private static func lead(to step: HintStep?, caseFile: CaseFile, state: GameState, strength: HintStrength,
                             rooms: [EvidenceID: String], pieces: PieceSites) -> MonologueLead {
        let heard = heardClaims(state)
        let evidenceFound = state.notebook.contains { if case .evidence = $0.content { true } else { false } }
        // A piece in hand is something found, though it is not an entry yet.
        if strength == .nudge, !evidenceFound, heard.isEmpty, state.foundPieces.isEmpty { return .firstLook }
        guard let step else { return .stuck }
        return word(step, strength: strength, caseFile: caseFile, state: state, heard: heard, rooms: rooms, pieces: pieces)
    }

    static func word(_ step: HintStep, strength: HintStrength, caseFile: CaseFile, state: GameState,
                     heard: [ClaimID: String], rooms: [EvidenceID: String],
                     pieces: PieceSites = PieceSites()) -> MonologueLead {
        switch step {
        case .piece(let piece):
            // The lead behind `tornLine`: an existing lead that names the room at most, never the item.
            let room = pieces.rooms[piece]
            switch strength {
            case .nudge: return .lookAgain
            case .direction: return .searchRoom(room: room)
            case .answer: return .take(item: tornPieceName, room: room)
            }
        case .search(let item):
            let room = rooms[item]
            switch strength {
            case .nudge: return .lookAgain
            case .direction: return .searchRoom(room: room)
            case .answer: return .take(item: itemName(.evidence(item), in: caseFile), room: room)
            }
        case .ask(let suspect, let topic):
            switch strength {
            case .nudge: return .unasked
            case .direction: return .talkTo(suspect: suspect, name: name(suspect, in: caseFile))
            case .answer: return .ask(suspect: suspect, name: name(suspect, in: caseFile),
                                      topic: topicLabel(topic, in: caseFile))
            }
        case .present(let proof, let suspect):
            let target = caseFile.suspects.first { $0.id == suspect }?.memories
                .first { $0.isDisclosable && $0.breakingProofs.contains(proof) }
            let topic = target.map { topicLabel($0.topic, in: caseFile) } ?? "the evening"
            switch strength {
            case .nudge: return .doesNotSquare
            case .direction: return .pressOn(suspect: suspect, name: name(suspect, in: caseFile), topic: topic)
            case .answer:
                let story = target.flatMap { memory in
                    [ClaimKind.cover, .deflection].lazy.compactMap { heard[ClaimID(memory: memory.id, kind: $0)] }.first
                }
                return .confront(suspect: suspect, name: name(suspect, in: caseFile),
                                 story: story.map { clip($0, maxStoryCharacters) }, item: itemName(proof, in: caseFile))
            }
        case .warmUp(let suspect, let approach, _):
            switch strength {
            case .nudge: return .unasked
            case .direction: return .talkTo(suspect: suspect, name: name(suspect, in: caseFile))
            case .answer: return .warmUp(suspect: suspect, name: name(suspect, in: caseFile), approach: approach)
            }
        case .pin(let suspect, let claim):
            let memory = claim.memoryID.flatMap { id in caseFile.suspects.flatMap(\.memories).first { $0.id == id } }
            let topic = memory.map { topicLabel($0.topic, in: caseFile) } ?? "the evening"
            switch strength {
            case .nudge: return .worthKeeping
            case .direction: return .pinFrom(suspect: suspect, name: name(suspect, in: caseFile), topic: topic)
            case .answer: return .pin(suspect: suspect, name: name(suspect, in: caseFile), topic: topic)
            }
        case .accuse(let culprit, let cite):
            let items = cite.map { itemName($0, in: caseFile) }
            switch strength {
            case .nudge: return .enoughToClose
            case .direction: return .reviewAndDecide(items: items)
            case .answer: return .accuse(suspect: culprit, name: name(culprit, in: caseFile), cite: items)
            }
        }
    }

    // MARK: Helpers

    /// Every proof behind the notebook (statements expand to claims, contradictions to both statements).
    static func heldProofs(_ state: GameState) -> Set<Proof> {
        Set(state.notebook.flatMap { state.proof(for: $0) })
    }

    /// Claims served in any reply, with the text the player read the first time it was served.
    static func heardClaims(_ state: GameState) -> [ClaimID: String] {
        var heard: [ClaimID: String] = [:]
        for messages in state.transcripts.values {
            for message in messages {
                for claim in message.reply?.claims ?? [] where heard[claim] == nil {
                    heard[claim] = message.text
                }
            }
        }
        return heard
    }

    static func brokenMemories(_ state: GameState, heard: [ClaimID: String]) -> Set<MemoryID> {
        var broken = Set(state.transcripts.values.joined().flatMap { $0.reply?.brokeMemories ?? [] })
        for claim in heard.keys where claim.kind == .admission {
            if let memory = claim.memoryID { broken.insert(memory) }
        }
        return broken
    }

    static func itemName(_ proof: Proof, in caseFile: CaseFile) -> String {
        switch proof {
        case .evidence(let id):
            let title = caseFile.evidence.first { $0.id == id }?.title ?? id.rawValue
            return lowercasedFirst(title)
        case .claim(let id):
            let owner = caseFile.suspects.first { $0.memories.contains { $0.id == id.memoryID } }
            return "statement from \(owner?.name ?? "a witness")"
        }
    }

    /// The topic as a noun phrase for prose. Question-shaped labels ("Where they were") read as "their whereabouts".
    static func topicLabel(_ id: TopicID, in caseFile: CaseFile) -> String {
        let label = caseFile.topics.first { $0.id == id }?.label ?? id.rawValue
        if label.lowercased().hasPrefix("where ") { return "their whereabouts" }
        return lowercasedFirst(label)
    }

    static func name(_ id: SuspectID, in caseFile: CaseFile) -> String {
        caseFile.suspects.first { $0.id == id }?.name ?? id.rawValue
    }

    /// "Gift shop till log" -> "gift shop till log", "The Halley Lens" -> "the Halley Lens". Acronyms stay.
    static func lowercasedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        if let second = text.dropFirst().first, second.isUppercase { return text }
        return first.lowercased() + text.dropFirst()
    }

    static func clip(_ s: String, _ n: Int) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count <= n ? trimmed : String(trimmed.prefix(n - 1)) + "…"
    }

    /// "the a, the b and the c".
    static func theList(_ items: [String]) -> String {
        list(items.map { "the " + $0 })
    }

    static func capitalizedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    /// "a", "a and b", "a, b and c".
    static func list(_ items: [String]) -> String {
        switch items.count {
        case 0: ""
        case 1: items[0]
        case 2: "\(items[0]) and \(items[1])"
        default: items.dropLast().joined(separator: ", ") + " and " + items[items.count - 1]
        }
    }
}
