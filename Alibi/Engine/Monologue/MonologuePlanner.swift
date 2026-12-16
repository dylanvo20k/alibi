import Foundation

// The detective's inner monologue: a limited hint that recaps the notebook and points at one unexplored lead.
// Everything here is pure. The brief is built only from what the player holds (notebook entries) and what they
// have heard (transcripts). The case's ground truth (facts, solution, unheard memories) never enters it; the
// case data is used only to decide which of the player's own items is worth a second look.

/// The single most useful next step, in player-visible words (names, titles and topic labels only).
enum MonologueLead: Sendable, Hashable {
    /// Nothing found yet: go and look around.
    case firstLook
    /// The player heard `story` from `suspect` and holds `item`, which does not square with it.
    case confront(suspect: SuspectID, name: String, story: String, item: String)
    /// Two pinned statements look like they cannot both be true, and they have not been compared.
    case compare(first: String, second: String)
    /// The player heard an admission and has not pinned it.
    case pin(suspect: SuspectID, name: String, topic: String)
    /// The player holds `item`, which bears on a subject `suspect` has not been asked about yet.
    case probe(suspect: SuspectID, name: String, topic: String, item: String)
    /// Someone has not been questioned at all.
    case meet(suspect: SuspectID, name: String)
    /// Evidence is still out there.
    case search(found: Int, total: Int)
    /// Nothing obvious is left: review and make the call.
    case decide

    /// The suspect the lead points at, for a "go to" button.
    var suspect: SuspectID? {
        switch self {
        case .confront(let id, _, _, _), .pin(let id, _, _), .probe(let id, _, _, _), .meet(let id, _): id
        case .firstLook, .compare, .search, .decide: nil
        }
    }

    /// Words a generated nudge must mention at least one of, so it stays on the lead. Empty: anything goes.
    var anchors: [String] {
        switch self {
        case .confront(_, let name, _, let item): [name, item]
        case .compare(let first, let second): [first, second]
        case .pin(_, let name, let topic): [name, topic]
        case .meet(_, let name): [name]
        case .probe(_, let name, let topic, let item): [name, topic, item]
        case .firstLook, .search, .decide: []
        }
    }

    /// A plain one-line statement of the lead, for the model prompt and accessibility.
    var plainText: String {
        switch self {
        case .firstLook:
            "Nothing has been collected yet. The detective should look around the scene and take what they find."
        case .confront(_, let name, let story, let item):
            "\(name) said: \"\(story)\". The detective holds the \(item), which does not square with that. Show it to \(name)."
        case .compare(let first, let second):
            "Two pinned statements, \(first) and \(second), may not both be true. Compare them in the notebook."
        case .pin(_, let name, let topic):
            "\(name) changed their story about \(topic). That statement is not pinned to the notebook yet."
        case .probe(_, let name, let topic, let item):
            "The \(item) touches on \(topic). \(name) has not been asked about \(topic) yet."
        case .meet(_, let name):
            "\(name) has not been questioned yet."
        case .search(let found, let total):
            "Only \(found) of \(total) pieces of evidence have been collected. More is out there in the rooms."
        case .decide:
            "No open lead stands out. Review the notebook and decide who to accuse and what to cite."
        }
    }
}

/// What the monologue may talk about: notebook lines, the chosen lead, and the names it may use.
struct MonologueBrief: Sendable, Hashable {
    var caseTitle: String
    /// One line per notebook entry, newest last, clipped. Only text the player can already read.
    var notebook: [String]
    var lead: MonologueLead
    /// Every line given to the voice, for grounding checks on generated text.
    var sourceText: String {
        ([caseTitle] + notebook + [lead.plainText]).joined(separator: "\n")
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
}

/// Something that turns a brief into a thought in the detective's voice. Never throws: falls back to templates.
protocol Monologuing: Sendable {
    func think(_ brief: MonologueBrief, hintNumber: Int) async -> MonologueThought
}

enum MonologuePlanner {
    static let maxNotebookLines = 8
    static let maxLineCharacters = 160
    static let maxStoryCharacters = 110

    static func brief(caseFile: CaseFile, state: GameState) -> MonologueBrief {
        MonologueBrief(caseTitle: caseFile.title,
                       notebook: notebookLines(caseFile: caseFile, state: state),
                       lead: lead(caseFile: caseFile, state: state))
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

    static func lead(caseFile: CaseFile, state: GameState) -> MonologueLead {
        let held = heldProofs(state)
        let heard = heardClaims(state)
        let broken = brokenMemories(state, heard: heard)
        let evidenceFound = state.notebook.filter { if case .evidence = $0.content { true } else { false } }.count

        if evidenceFound == 0 && heard.isEmpty { return .firstLook }

        // 1. A story the player heard, and an item in hand that breaks it.
        for suspect in caseFile.suspects {
            for memory in suspect.memories where memory.isDisclosable && !broken.contains(memory.id) {
                let told = [ClaimID(memory: memory.id, kind: .cover), ClaimID(memory: memory.id, kind: .deflection)]
                guard let heardID = told.first(where: { heard[$0] != nil }), let story = heard[heardID],
                      let proof = memory.breakingProofs.first(where: held.contains) else { continue }
                return .confront(suspect: suspect.id, name: suspect.name,
                                 story: clip(story, maxStoryCharacters), item: itemName(proof, in: caseFile))
            }
        }

        // 2. Two pinned statements the case says conflict, not yet compared.
        let statements = state.notebook.compactMap { entry -> (UUID, Statement)? in
            if case .statement(let s) = entry.content { return (entry.id, s) }
            return nil
        }
        let rules = VerdictRules(caseFile: caseFile)
        for i in statements.indices {
            for j in statements.indices where j > i {
                let (ea, a) = statements[i], (eb, b) = statements[j]
                guard rules.authoredContradiction(between: a, and: b) != nil,
                      !hasContradiction(state, [ea, a.id], [eb, b.id]) else { continue }
                return .compare(first: "\(name(a.suspect, in: caseFile))'s statement",
                                second: "\(name(b.suspect, in: caseFile))'s statement")
            }
        }

        // 3. An admission heard but not pinned.
        let pinned = Set(statements.flatMap { $0.1.claims })
        for suspect in caseFile.suspects {
            for memory in suspect.memories where memory.isDisclosable {
                let admission = ClaimID(memory: memory.id, kind: .admission)
                guard heard[admission] != nil, !pinned.contains(admission) else { continue }
                return .pin(suspect: suspect.id, name: suspect.name, topic: topicLabel(memory.topic, in: caseFile))
            }
        }

        // 4. An item in hand that bears on a subject nobody has been asked about.
        for suspect in caseFile.suspects where state.questionsLeft[suspect.id, default: 0] > 0 {
            for memory in suspect.memories where memory.isDisclosable && !broken.contains(memory.id) {
                guard let proof = memory.breakingProofs.first(where: held.contains) else { continue }
                return .probe(suspect: suspect.id, name: suspect.name,
                              topic: topicLabel(memory.topic, in: caseFile), item: itemName(proof, in: caseFile))
            }
        }

        // 5. Someone not questioned yet.
        if let quiet = caseFile.suspects.first(where: { (state.transcripts[$0.id] ?? []).isEmpty }) {
            return .meet(suspect: quiet.id, name: quiet.name)
        }

        // 6. Evidence still out there.
        if evidenceFound < caseFile.evidence.count {
            return .search(found: evidenceFound, total: caseFile.evidence.count)
        }
        return .decide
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

    private static func hasContradiction(_ state: GameState, _ a: [UUID], _ b: [UUID]) -> Bool {
        state.notebook.contains { entry in
            guard case .contradiction(let x, let y, _) = entry.content else { return false }
            return (a.contains(x) && b.contains(y)) || (a.contains(y) && b.contains(x))
        }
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
}
