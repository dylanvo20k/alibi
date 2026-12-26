// AlibiTests/Sergeant/SergeantCampaignTests.swift
// The Sergeant on every bundled case: following answers blindly solves it, nudges name nothing, directions
// never name the item, and no hint prompt carries a memory, fact or solution the player has not been given.
import Foundation
import Testing
@testable import Alibi

@Suite("Sergeant on every case")
@MainActor
struct SergeantCampaignTests {
    @Test(arguments: SergeantCases.ids)
    func followingAnswersBlindlySolvesTheCase(_ id: String) async throws {
        let caseFile = try SergeantCases.load(id)
        let driver = SergeantDriver(caseFile)
        let result = try await driver.play()
        #expect(result.outcome == .solved, "\(id): \(result.outcome)")
        for suspect in caseFile.suspects {
            #expect((driver.state.questionsLeft[suspect.id] ?? 0) >= 0)
        }
        let used = caseFile.suspects.reduce(0) { $0 + caseFile.questionsPerSuspect - (driver.state.questionsLeft[$1.id] ?? 0) }
        if caseFile.meta.parQuestions > 0 {
            #expect(used <= caseFile.meta.parQuestions, "\(id): the route used \(used) questions, par \(caseFile.meta.parQuestions)")
        }
    }

    @Test(arguments: SergeantCases.ids)
    func nudgesNameNothingAndDirectionsNeverNameTheItem(_ id: String) async throws {
        let caseFile = try SergeantCases.load(id)
        let driver = SergeantDriver(caseFile)
        _ = try await driver.play()
        let names = caseFile.suspects.reduce(into: Set<String>()) { $0.formUnion(CaseVocabulary.nameTerms($1.name)) }
        let topicLabels = caseFile.topics.map { MonologuePlanner.topicLabel($0.id, in: caseFile) }
        for turn in driver.turns {
            let nudge = MonologuePlanner.lead(caseFile: caseFile, state: turn.state, strength: .nudge, minds: turn.minds)
            #expect(MonologueGuard.staysVague(nudge.plainText, caseFile: caseFile), "\(id): \(nudge.plainText)")
            #expect(!names.contains { CaseVocabulary.mentions(nudge.plainText, $0) })
            #expect(!topicLabels.contains { nudge.plainText.contains($0) }, "\(id): \(nudge.plainText)")
            #expect(MonologueGuard.staysVague(ScriptedMonologue.nudge(nudge), caseFile: caseFile),
                    "\(id): \(ScriptedMonologue.nudge(nudge))")

            let direction = MonologuePlanner.lead(caseFile: caseFile, state: turn.state, strength: .direction, minds: turn.minds)
            if case .present(let proof, _) = turn.step, case .evidence(let item) = proof {
                let title = MonologuePlanner.itemName(.evidence(item), in: caseFile)
                #expect(!direction.plainText.contains(title), "\(id): \(direction.plainText)")
            }
            if case .search(let item) = turn.step {
                let title = MonologuePlanner.itemName(.evidence(item), in: caseFile)
                #expect(!direction.plainText.contains(title), "\(id): \(direction.plainText)")
            }
            if case .piece(let piece) = turn.step {
                // At no strength does a lead to a piece borrow the piece's words or the whole item's (D38).
                let item = try #require(caseFile.evidence.first { $0.pieces?.contains { $0.id == piece } == true })
                let own = try #require(item.pieces?.first { $0.id == piece })
                for strength in [HintStrength.nudge, .direction, .answer] {
                    let brief = MonologuePlanner.brief(caseFile: caseFile, state: turn.state, strength: strength, minds: turn.minds)
                    for text in [brief.lead.plainText, brief.tornLine ?? ""] {
                        for secret in [item.title, item.detail, own.title, own.detail] {
                            #expect(!text.localizedCaseInsensitiveContains(secret), "\(id): \(text)")
                        }
                    }
                }
            }
        }
    }

    @Test(arguments: SergeantCases.ids)
    func answersSpellOutTheStep(_ id: String) async throws {
        let caseFile = try SergeantCases.load(id)
        let driver = SergeantDriver(caseFile)
        _ = try await driver.play()
        for turn in driver.turns {
            let answer = MonologuePlanner.lead(caseFile: caseFile, state: turn.state, strength: .answer, minds: turn.minds)
            let text = answer.plainText
            switch turn.step {
            case .search(let item):
                #expect(text.contains(MonologuePlanner.itemName(.evidence(item), in: caseFile)), "\(id): \(text)")
            case .piece:
                #expect(text.contains(MonologuePlanner.tornPieceName), "\(id): \(text)")
            case .ask(let suspect, let topic):
                #expect(text.contains(MonologuePlanner.name(suspect, in: caseFile)), "\(id): \(text)")
                #expect(text.contains(MonologuePlanner.topicLabel(topic, in: caseFile)), "\(id): \(text)")
            case .present(let proof, let suspect):
                #expect(text.contains(MonologuePlanner.name(suspect, in: caseFile)), "\(id): \(text)")
                #expect(text.contains(MonologuePlanner.itemName(proof, in: caseFile)), "\(id): \(text)")
            case .pin(let suspect, _), .warmUp(let suspect, _, _):
                #expect(text.contains(MonologuePlanner.name(suspect, in: caseFile)), "\(id): \(text)")
            case .accuse(let culprit, _):
                #expect(text.contains(MonologuePlanner.name(culprit, in: caseFile)), "\(id): \(text)")
            }
            #expect(answer.strength == .answer)
        }
    }

    /// PLAN-GAME 8.12: hint prompts never contain memory, fact or solution text before the verdict.
    @Test(arguments: SergeantCases.ids)
    func hintPromptsHoldNothingThePlayerWasNotGiven(_ id: String) async throws {
        let caseFile = try SergeantCases.load(id)
        let driver = SergeantDriver(caseFile)
        _ = try await driver.play()
        let solution = [caseFile.solution.narrative, caseFile.solution.motive, caseFile.solution.method,
                        caseFile.solution.confession, caseFile.solution.nonConfession].filter { !$0.isEmpty }
        for turn in driver.turns {
            let served = turn.state.transcripts.values.joined().map(\.text).joined(separator: "\n")
            let unheard = caseFile.suspects.flatMap { suspect in
                suspect.memories.flatMap { $0.allClaims(of: suspect.id) }
            }.map(\.text).filter { !served.contains($0) }
            for strength in [HintStrength.nudge, .direction, .answer] {
                let brief = MonologuePlanner.brief(caseFile: caseFile, state: turn.state, strength: strength,
                                                       minds: turn.minds)
                let prompt = LiveMonologue.prompt(for: brief) + "\n" + LiveMonologue.instructions
                for text in solution { #expect(!prompt.contains(text), "\(id): solution text in a \(strength) prompt") }
                for fact in caseFile.facts { #expect(!prompt.contains(fact.text), "\(id): fact \(fact.id.rawValue)") }
                for text in unheard { #expect(!prompt.contains(text), "\(id): unheard memory in a \(strength) prompt") }
            }
            // No confession can be briefed before a verdict.
            #expect(ConfessionBrief(caseFile: caseFile, state: turn.state) == nil)
        }
    }

    @Test(arguments: SergeantCases.ids)
    func allowanceGrowsWithDifficulty(_ id: String) throws {
        let caseFile = try SergeantCases.load(id)
        let allowance = MonologueBudget.allowance(for: caseFile)
        #expect((MonologueBudget.hintsPerCase...MonologueBudget.ceiling).contains(allowance))
        if caseFile.meta.isTutorial { #expect(allowance == MonologueBudget.hintsPerCase) }
        if caseFile.meta.difficulty >= 4 { #expect(allowance == MonologueBudget.ceiling) }
    }
}
