// AlibiTests/Sergeant/SergeantDriver.swift
// Plays a case by following the Sergeant blindly: at every turn take the route's first step, which is what
// an answer-strength hint spells out, through the real engine and the scripted interrogators.
import Foundation
import Testing
@testable import Alibi

enum SergeantCases {
    /// Every bundled case, in campaign order. Loaded through the repository: most have no diorama yet.
    static let ids = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart", "fairweather-cup",
                      "ludgate-negative"]

    static func load(_ id: String) throws -> CaseFile {
        try CaseRepository().loadCase(id: id)
    }
}

@MainActor
final class SergeantDriver {
    struct Turn {
        var state: GameState
        var minds: [SuspectID: MindSnapshot]
        var step: HintStep
    }

    let caseFile: CaseFile
    private(set) var state: GameState
    private(set) var turns: [Turn] = []
    private var interrogators: [SuspectID: any Interrogating] = [:]
    private var minds: [SuspectID: SuspectMind] = [:]
    private let matcher: TopicMatcher

    init(_ caseFile: CaseFile) {
        self.caseFile = caseFile
        state = GameState(caseFile: caseFile)
        matcher = TopicMatcher(topics: caseFile.topics)
        let provider = ScriptedAIProvider(reason: .forced, wordDelay: .zero)
        for suspect in caseFile.suspects {
            let mind = SuspectMind(suspect: suspect, caseFile: caseFile)
            minds[suspect.id] = mind
            interrogators[suspect.id] = provider.makeInterrogator(for: suspect, mind: mind, in: caseFile)
        }
    }

    /// Follows the route until it accuses. Returns the rules' result of that accusation.
    func play(maxTurns: Int = 80) async throws -> RulesResult {
        for _ in 0..<maxTurns {
            let snapshots = await snapshots()
            let route = try #require(HintRoute.plan(caseFile: caseFile, state: state, minds: snapshots),
                                     "\(caseFile.id): no route")
            let step = try #require(route.first)
            turns.append(Turn(state: state, minds: snapshots, step: step))
            switch step {
            case .search(let item):
                #expect(state.collect(item) != nil, "\(caseFile.id): \(item.rawValue) already taken")
            case .piece(let piece):
                #expect(state.collect(piece: piece) != nil, "\(caseFile.id): piece \(piece.rawValue) already taken")
            case .ask(let suspect, let topic):
                _ = try await send(.question(question(about: topic)), to: suspect)
            case .present(let proof, let suspect):
                #expect(entry(holding: proof) != nil, "\(caseFile.id): presenting something not in the notebook")
                let reply = try await send(.present(proof, title: "Exhibit", comment: nil), to: suspect)
                #expect(!reply.brokeMemories.isEmpty, "\(caseFile.id): presenting \(proof) to \(suspect.rawValue) broke nothing")
            case .warmUp(let suspect, let approach, let level):
                _ = try await send(.question(SolutionPlanner.warmUpQuestion), to: suspect, approach: approach)
                let rapport = await minds[suspect]?.snapshot().rapport ?? 0
                #expect(rapport >= level, "\(caseFile.id): warming \(suspect.rawValue) reached \(rapport), not \(level)")
            case .pin(let suspect, let claim):
                let message = try #require(state.transcripts[suspect]?.last { $0.reply?.claims.contains(claim) == true },
                                           "\(caseFile.id): \(claim.rawValue) never served")
                #expect(state.pin(messageID: message.id) != nil, "\(caseFile.id): \(claim.rawValue) not pinnable")
            case .accuse(let culprit, let cite):
                let cited = try cite.map { proof in try #require(entry(holding: proof), "\(caseFile.id): cites \(proof)") }
                return VerdictRules(caseFile: caseFile).evaluate(Accusation(culprit: culprit, cited: cited, theory: ""))
            }
        }
        Issue.record("\(caseFile.id): the route never reached an accusation")
        throw CancellationError()
    }

    /// A question the matcher reads as `topic` first: a keyword of the topic, else its label.
    func question(about topic: TopicID) -> String {
        let keywords = caseFile.topics.first { $0.id == topic }?.keywords ?? []
        for keyword in keywords.sorted(by: { $0.count > $1.count }) {
            let text = "Tell me about the \(keyword)."
            if matcher.topics(in: text).first == topic { return text }
        }
        return caseFile.topics.first { $0.id == topic }?.label ?? topic.rawValue
    }

    func entry(holding proof: Proof) -> NotebookEntry? {
        state.notebook.last { entry in
            switch (entry.content, proof) {
            case (.evidence(let a), .evidence(let b)): a == b
            case (.statement(let statement), .claim(let claim)): statement.claims.contains(claim)
            default: false
            }
        }
    }

    /// Every mind's snapshot, as the store keeps them.
    func snapshots() async -> [SuspectID: MindSnapshot] {
        var result: [SuspectID: MindSnapshot] = [:]
        for (id, mind) in minds { result[id] = await mind.snapshot() }
        return result
    }

    /// Sends a move as the store does: rapport moves first (neutral unless the route says otherwise).
    private func send(_ move: PlayerMove, to suspect: SuspectID, approach: Approach = .neutral) async throws -> SuspectReply {
        #expect(state.canAsk(suspect), "\(caseFile.id): out of questions for \(suspect.rawValue)")
        let interrogator = try #require(interrogators[suspect])
        _ = await minds[suspect]?.register(approach)
        _ = state.recordPlayerMove(move, to: suspect)
        var final: SuspectReply?
        for try await event in interrogator.ask(move) {
            if case .final(let reply) = event { final = reply }
        }
        let reply = try #require(final)
        state.recordReply(reply, from: suspect)
        return reply
    }
}
