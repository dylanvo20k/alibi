// AlibiTests/Catalog/CatalogHarness.swift
// Loading bundled cases with their walkthroughs, and playing moves through the real engine and the
// scripted interrogators the way the shell does: register the approach, ask or present, record the reply.
import Foundation
import Testing
@testable import Alibi

// MARK: - Loading

struct Walkthrough: Decodable {
    struct Prize: Decodable { var name: String; var home: String; var hidden: String; var container: String; var containerID: String }
    struct Staging: Decodable {
        var evidenceRooms: [String: String]
        var concealed: [String: String]
        var containers: [String: String]
        var prize: Prize
        /// The room of every piece of a torn item (D33). Absent from a case with no torn evidence.
        var pieceRooms: [String: String]?
    }
    struct Move: Decodable {
        var move: String
        var evidence: String?
        var suspect: String?
        var text: String?
        var tone: Approach?
        var expect: [String]?
        var proof: Proof?
        var breaks: [String]?
        var opens: [String]?
        var claim: String?
        var culprit: String?
        var cite: [Proof]?
    }
    struct Expected: Decodable { var outcome: Outcome; var groups: [String]; var stars: Int }
    var caseID: String
    var staging: Staging
    var pending: [String]
    var moves: [Move]
    var expected: Expected
}

struct CatalogEntry {
    var file: CaseFile
    var walkthrough: Walkthrough

    /// Evidence as found in the diorama. Until the dioramas exist every item counts as discoverable.
    var discoverable: Set<EvidenceID> { Set(file.evidence.map(\.id)) }
    var genuine: [Evidence] { file.evidence.filter { !$0.isDecoy } }
    var evidenceRooms: [EvidenceID: String] {
        Dictionary(uniqueKeysWithValues: walkthrough.staging.evidenceRooms.map { (EvidenceID(rawValue: $0), $1) })
    }
    /// The container of every concealed item. A concealed piece is in `pieceContainers`.
    var containers: [EvidenceID: String] {
        let items = Set(file.evidence.map(\.id))
        return Dictionary(uniqueKeysWithValues: walkthrough.staging.containers
            .map { (EvidenceID(rawValue: $0), $1) }.filter { items.contains($0.0) })
    }
    var pieces: [PieceID] { file.evidence.flatMap { $0.pieces ?? [] }.map(\.id) }
    var pieceRooms: [PieceID: String] {
        Dictionary(uniqueKeysWithValues: (walkthrough.staging.pieceRooms ?? [:]).map { (PieceID(rawValue: $0), $1) })
    }
    var pieceContainers: [PieceID: String] {
        let pieces = Set(pieces)
        return Dictionary(uniqueKeysWithValues: walkthrough.staging.containers
            .map { (PieceID(rawValue: $0), $1) }.filter { pieces.contains($0.0) })
    }
}

enum Catalog {
    static let bundle = Bundle.main

    /// Case IDs in the app bundle, as the game lists them.
    static func ids() -> [String] { CaseRepository(bundle: bundle).availableCaseIDs() }

    static func load(_ id: String) throws -> CatalogEntry {
        let walkName = "\(id)-walkthrough"
        let walkURL = try #require(bundle.url(forResource: walkName, withExtension: "json", subdirectory: "Walkthroughs")
            ?? bundle.url(forResource: walkName, withExtension: "json"), "no walkthrough for \(id)")
        return CatalogEntry(file: try CaseRepository(bundle: bundle).loadCase(id: id),
                            walkthrough: try JSONDecoder().decode(Walkthrough.self, from: Data(contentsOf: walkURL)))
    }
}

// MARK: - Playing

/// One game in progress, played through `SuspectMind` and `ScriptedInterrogator` exactly as the shell
/// plays it, plus `register` (the store's call site for SF1).
@MainActor
final class EngineHarness {
    struct Reply { var suspect: SuspectID; var messageID: UUID; var reply: SuspectReply }

    let caseFile: CaseFile
    private(set) var state: GameState
    private(set) var minds: [SuspectID: SuspectMind] = [:]
    private var interrogators: [SuspectID: any Interrogating] = [:]
    private(set) var replies: [Reply] = []
    /// Guarded memories opened by the last move's approach.
    private(set) var lastOpened: [MemoryID] = []

    init(_ caseFile: CaseFile, minds restored: [SuspectID: MindSnapshot] = [:], state: GameState? = nil) {
        self.caseFile = caseFile
        self.state = state ?? GameState(caseFile: caseFile)
        let provider = ScriptedAIProvider(reason: .forced, wordDelay: .zero)
        for suspect in caseFile.suspects {
            let mind = SuspectMind(suspect: suspect, caseFile: caseFile, restoring: restored[suspect.id] ?? MindSnapshot())
            minds[suspect.id] = mind
            interrogators[suspect.id] = provider.makeInterrogator(for: suspect, mind: mind, in: caseFile)
        }
        for (suspect, messages) in self.state.transcripts {
            for message in messages {
                if let reply = message.reply { replies.append(Reply(suspect: suspect, messageID: message.id, reply: reply)) }
            }
        }
    }

    func snapshots() async -> [SuspectID: MindSnapshot] {
        var out: [SuspectID: MindSnapshot] = [:]
        for (id, mind) in minds { out[id] = await mind.snapshot() }
        return out
    }

    /// Takes an item. A torn item is refused by the engine: it is taken piece by piece.
    func take(_ evidence: EvidenceID) {
        _ = state.collect(evidence)
    }

    /// Takes one piece of a torn item, as a walkthrough's `take` move names it.
    @discardableResult
    func take(piece: PieceID) -> PieceFind? {
        state.collect(piece: piece)
    }

    @discardableResult
    func ask(_ suspect: SuspectID, _ text: String, approach: Approach) async throws -> SuspectReply {
        try await send(.question(text), to: suspect, approach: approach)
    }

    @discardableResult
    func present(_ proof: Proof, to suspect: SuspectID, approach: Approach) async throws -> SuspectReply {
        try await send(.present(proof, title: "Exhibit", comment: nil), to: suspect, approach: approach)
    }

    /// Pins the latest reply that served `claim`.
    @discardableResult
    func pin(claim: ClaimID) -> NotebookEntry? {
        guard let reply = replies.last(where: { $0.reply.claims.contains(claim) }) else { return nil }
        return state.pin(messageID: reply.messageID)
    }

    /// Pins the latest reply from `suspect` serving a claim of `memory` (a plan's `pin` step).
    @discardableResult
    func pin(_ suspect: SuspectID, memory: MemoryID) -> NotebookEntry? {
        guard let reply = replies.last(where: { $0.suspect == suspect && $0.reply.claims.contains { $0.memoryID == memory } })
        else { return nil }
        return state.pin(messageID: reply.messageID)
    }

    func pinnedEntry(holding claim: ClaimID) -> NotebookEntry? {
        state.notebook.last { entry in
            if case .statement(let statement) = entry.content { statement.claims.contains(claim) } else { false }
        }
    }

    func entry(for proof: Proof) -> NotebookEntry? {
        switch proof {
        case .evidence(let id): state.notebook.first { $0.content == .evidence(id) }
        case .claim(let id): pinnedEntry(holding: id)
        }
    }

    func accuse(_ culprit: SuspectID, citing cited: [NotebookEntry]) -> RulesResult {
        let accusation = Accusation(culprit: culprit, cited: cited, theory: "")
        let rules = VerdictRules(caseFile: caseFile).evaluate(accusation)
        state.close(with: Verdict(rules: rules, motive: .partial, means: .partial, opportunity: .partial, summary: "",
                                  irrelevantItems: [], solutionNarrative: caseFile.solution.narrative, origin: .scripted))
        return rules
    }

    var questionsUsed: [SuspectID: Int] {
        Dictionary(uniqueKeysWithValues: caseFile.suspects.map { ($0.id, state.questionsUsed(by: $0.id)) })
    }

    private func send(_ move: PlayerMove, to suspect: SuspectID, approach: Approach) async throws -> SuspectReply {
        #expect(state.canAsk(suspect), "\(caseFile.id): out of questions for \(suspect.rawValue)")
        let mind = try #require(minds[suspect])
        let interrogator = try #require(interrogators[suspect])
        lastOpened = await mind.register(approach).opened
        _ = state.recordPlayerMove(move, to: suspect)
        var final: SuspectReply?
        for try await event in interrogator.ask(move) {
            if case .final(let reply) = event { final = reply }
        }
        let reply = try #require(final)
        state.recordReply(reply, from: suspect)
        let messageID = try #require(state.transcripts[suspect]?.last?.id)
        replies.append(Reply(suspect: suspect, messageID: messageID, reply: reply))
        return reply
    }
}

// MARK: - Walkthroughs and plans

@MainActor
enum CatalogPlayer {
    struct Result {
        var outcome: Outcome
        var groups: [String]
        var stars: Int
        var questions: Int
        var perSuspect: [SuspectID: Int]
    }

    /// Plays `moves` (all of them, or the first `limit`) of the entry's walkthrough, checking each move's
    /// expectations. Returns the result when the moves reach the accusation.
    @discardableResult
    static func play(_ entry: CatalogEntry, on game: EngineHarness, limit: Int? = nil,
                     afterEachMove: ((Int) async throws -> Void)? = nil) async throws -> Result? {
        let file = entry.file
        for (index, move) in entry.walkthrough.moves.prefix(limit ?? .max).enumerated() {
            let label = "\(file.id) move \(index + 1) (\(move.move))"
            let tone = move.tone ?? .neutral
            switch move.move {
            case "take":
                let name = try #require(move.evidence)
                if game.state.item(of: PieceID(rawValue: name)) != nil {
                    #expect(game.take(piece: PieceID(rawValue: name)) != nil, "\(label): piece already taken")
                    break
                }
                let id = EvidenceID(rawValue: name)
                #expect(file.evidence.contains { $0.id == id }, "\(label): unknown item")
                #expect(!game.state.isTorn(id), "\(label): a torn item is taken piece by piece")
                game.take(id)
            case "ask":
                let suspect = SuspectID(rawValue: try #require(move.suspect))
                let reply = try await game.ask(suspect, try #require(move.text), approach: tone)
                for claim in move.expect ?? [] {
                    #expect(reply.claims.contains(ClaimID(rawValue: claim)), "\(label): \(claim) not served; got \(reply.claims.map(\.rawValue))")
                }
                #expect(game.lastOpened.map(\.rawValue) == move.opens ?? [], "\(label): opened \(game.lastOpened.map(\.rawValue))")
            case "present", "confront":
                let suspect = SuspectID(rawValue: try #require(move.suspect))
                let proof = try #require(move.proof)
                #expect(game.entry(for: proof) != nil, "\(label): \(proof) not in the notebook")
                let reply = try await game.present(proof, to: suspect, approach: tone)
                #expect(Set(reply.brokeMemories.map(\.rawValue)) == Set(move.breaks ?? []),
                        "\(label): broke \(reply.brokeMemories.map(\.rawValue))")
                #expect(game.lastOpened.map(\.rawValue) == move.opens ?? [], "\(label): opened \(game.lastOpened.map(\.rawValue))")
            case "pin":
                let claim = ClaimID(rawValue: try #require(move.claim))
                #expect(game.pin(claim: claim) != nil, "\(label): \(claim.rawValue) not pinnable")
            case "accuse":
                var cited: [NotebookEntry] = []
                for proof in try #require(move.cite) {
                    cited.append(try #require(game.entry(for: proof), "\(label): cites \(proof), not in the notebook"))
                }
                let rules = game.accuse(SuspectID(rawValue: try #require(move.culprit)), citing: cited)
                return result(entry, game: game, rules: rules)
            default:
                Issue.record("\(label): unknown move")
            }
            try await afterEachMove?(index)
        }
        return nil
    }

    /// Executes a plan blindly, by the conventions documented on `PlanStep`.
    static func execute(_ plan: [PlanStep], entry: CatalogEntry, on game: EngineHarness) async throws -> Result {
        let file = entry.file
        let temperament = Dictionary(uniqueKeysWithValues: file.suspects.map { ($0.id, $0.persona.temperament) })
        for step in plan {
            switch step {
            case .light:
                break   // lighting a lamp is the diorama's business; the engine has no rooms
            // A search and an opening take what lies there, items and pieces alike (D38), and nothing else.
            case .search(let room):
                for (id, at) in entry.evidenceRooms where at == room && entry.containers[id] == nil { game.take(id) }
                for piece in entry.pieces where entry.pieceRooms[piece] == room && entry.pieceContainers[piece] == nil {
                    game.take(piece: piece)
                }
            case .open(let container, _):
                for (id, inside) in entry.containers where inside == container { game.take(id) }
                for piece in entry.pieces where entry.pieceContainers[piece] == container { game.take(piece: piece) }
            case .ask(let suspect, let topic):
                try await game.ask(suspect, SolutionPlanner.question(about: topic, in: file),
                                   approach: temperament[suspect]?.favouredApproach ?? .neutral)
            case .warmUp(let suspect, let approach):
                try await game.ask(suspect, SolutionPlanner.warmUpQuestion, approach: approach)
            case .present(let proof, let suspect):
                #expect(game.entry(for: proof) != nil, "\(file.id): plan presents \(proof) before holding it")
                try await game.present(proof, to: suspect, approach: temperament[suspect]?.favouredApproach ?? .neutral)
            case .pin(let suspect, let memory):
                #expect(game.pin(suspect, memory: memory) != nil || game.state.notebook.contains { entry in
                    if case .statement(let s) = entry.content { s.claims.contains { $0.memoryID == memory } } else { false }
                }, "\(file.id): nothing to pin for \(memory.rawValue)")
            case .accuse:
                let cited = try #require(SolutionPlanner.citations(caseFile: file, state: game.state),
                                         "\(file.id): the plan reached the accusation without a case")
                let rules = game.accuse(file.solution.culprit, citing: cited)
                return result(entry, game: game, rules: rules)
            }
        }
        Issue.record("\(file.id): the plan has no accusation")
        throw CancellationError()
    }

    /// Stars by PLAN-GAME 1.3 for a run that never reopens and takes no answer hints.
    private static func result(_ entry: CatalogEntry, game: EngineHarness, rules: RulesResult) -> Result {
        let file = entry.file
        let perSuspect = game.questionsUsed
        let questions = perSuspect.values.reduce(0, +)
        let allFound = entry.genuine.allSatisfy { game.state.hasCollected($0.id) }
        let stars: Int = switch rules.outcome {
        case .wrongCulprit: 0
        case .rightCulpritWeakCase: 1
        case .solved:
            rules.satisfied.count == file.solution.requiredProof.count
                && questions <= file.meta.parQuestions && allFound ? 3 : 2
        }
        return Result(outcome: rules.outcome, groups: rules.satisfied.map(\.rawValue).sorted(), stars: stars,
                      questions: questions, perSuspect: perSuspect)
    }
}
