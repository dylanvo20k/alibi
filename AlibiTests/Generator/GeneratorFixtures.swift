// AlibiTests/Generator/GeneratorFixtures.swift
// Shared loading and a self-play driver for the cold-case tests.
import Foundation
import Testing
@testable import Alibi

enum GeneratorFixtures {
    static let templates: [LocationTemplate] = (try? TemplateLibrary.templates()) ?? []
    static let pools: ColdCasePools = (try? TemplateLibrary.pools()) ?? .bundled
    /// Every location offered, so sweeps cover the four that wait for the diorama builder too.
    static let allLocations = ColdCaseFactory(templates: templates, pools: pools, stageable: Set(TemplateLibrary.ids))

    static func generate(_ seed: UInt64, _ template: LocationTemplate, difficulty: Int) -> GeneratedCase {
        CaseSkeleton.generate(seed: seed, template: template, pools: pools, caseID: "cold-test-\(seed)", difficulty: difficulty)
    }

    static func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "cold-cases-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    /// Every rendered claim text of a case.
    static func claimTexts(_ file: CaseFile) -> [String] { file.allClaims.map(\.text) }
}

/// Plays a route through the real `GameState`, `SuspectMind` and scripted interrogators, as the shell would.
@MainActor
final class RoutePlayer {
    struct Result {
        var outcome: Outcome
        var satisfied: Set<ProofGroup.Kind>
        var perSuspect: [SuspectID: Int]
        var questions: Int
        var caseResult: CaseResult?
    }

    let file: CaseFile
    private(set) var state: GameState
    private var interrogators: [SuspectID: any Interrogating] = [:]
    private var replies: [(messageID: UUID, claims: [ClaimID])] = []

    init(_ file: CaseFile) {
        self.file = file
        state = GameState(caseFile: file)
        let provider = ScriptedAIProvider(reason: .forced, wordDelay: .zero)
        for suspect in file.suspects {
            interrogators[suspect.id] = provider.makeInterrogator(for: suspect, mind: SuspectMind(suspect: suspect, caseFile: file),
                                                                  in: file)
        }
    }

    /// Plays every step; `accuseInstead` replaces the route's culprit (for the wrong-accusation check).
    func play(_ steps: [ColdCaseRoute.Step], accuseInstead: SuspectID? = nil) async throws -> Result {
        for (index, step) in steps.enumerated() {
            let label = "\(file.id) step \(index + 1)"
            switch step {
            case .take(let id):
                #expect(state.collect(id) != nil, "\(label): could not take \(id.rawValue)")
            case .ask(let suspect, let topic, let question):
                let reply = try await send(.question(question), to: suspect)
                let served = reply.claims.compactMap { file.claim(withID: $0)?.topic }
                #expect(served.contains(topic), "\(label): asking '\(question)' served nothing on \(topic.rawValue)")
            case .pin(let claim):
                let reply = try #require(replies.last { $0.claims.contains(claim) }, "\(label): \(claim.rawValue) never served")
                if pinnedEntry(holding: claim) == nil {
                    #expect(state.pin(messageID: reply.messageID) != nil, "\(label): could not pin \(claim.rawValue)")
                }
            case .present(let proof, let suspect):
                if case .claim(let id) = proof { #expect(pinnedEntry(holding: id) != nil, "\(label): \(id.rawValue) not pinned") }
                if case .evidence(let id) = proof { #expect(state.hasCollected(id), "\(label): \(id.rawValue) not taken") }
                let reply = try await send(.present(proof, title: "Exhibit", comment: nil), to: suspect)
                #expect(!reply.brokeMemories.isEmpty, "\(label): presenting broke nothing")
            case .accuse(let culprit, let cite):
                return try accuse(accuseInstead ?? culprit, cite: cite, label: label)
            }
        }
        Issue.record("\(file.id): the route has no accusation")
        throw CancellationError()
    }

    private func send(_ move: PlayerMove, to suspect: SuspectID) async throws -> SuspectReply {
        #expect(state.canAsk(suspect), "\(file.id): out of questions for \(suspect.rawValue)")
        let interrogator = try #require(interrogators[suspect])
        _ = state.recordPlayerMove(move, to: suspect)
        var final: SuspectReply?
        for try await event in interrogator.ask(move) {
            if case .final(let reply) = event { final = reply }
        }
        let reply = try #require(final)
        state.recordReply(reply, from: suspect)
        replies.append((try #require(state.transcripts[suspect]?.last?.id), reply.claims))
        return reply
    }

    private func pinnedEntry(holding claim: ClaimID) -> NotebookEntry? {
        state.notebook.last { entry in
            if case .statement(let statement) = entry.content { statement.claims.contains(claim) } else { false }
        }
    }

    private func accuse(_ culprit: SuspectID, cite: [Proof], label: String) throws -> Result {
        var cited: [NotebookEntry] = []
        for proof in cite {
            switch proof {
            case .evidence(let id):
                cited.append(try #require(state.notebook.first { $0.content == .evidence(id) }, "\(label): \(id.rawValue) not taken"))
            case .claim(let id):
                cited.append(try #require(pinnedEntry(holding: id), "\(label): \(id.rawValue) not pinned"))
            }
        }
        let rules = VerdictRules(caseFile: file).evaluate(Accusation(culprit: culprit, cited: cited, theory: ""))
        state.close(with: Verdict(rules: rules, motive: .established, means: .established, opportunity: .established,
                                  summary: "", irrelevantItems: [], solutionNarrative: file.solution.narrative, origin: .scripted))
        var perSuspect: [SuspectID: Int] = [:]
        for suspect in file.suspects {
            perSuspect[suspect.id] = file.questionsPerSuspect - (state.questionsLeft[suspect.id] ?? 0)
        }
        return Result(outcome: rules.outcome, satisfied: rules.satisfied, perSuspect: perSuspect,
                      questions: perSuspect.values.reduce(0, +),
                      caseResult: Scoring.result(for: file, state: state, record: PlayRecord()))
    }
}
