import Foundation
import Testing
@testable import Alibi

@Suite struct VerdictRulesTests {
    typealias F = EngineFixtures
    let vance = SuspectID(rawValue: "vance")

    func rules() throws -> VerdictRules { VerdictRules(caseFile: try F.halley()) }

    @Test func referenceSolutionIsSolved() throws {
        let accusation = Accusation(culprit: vance, cited: [
            F.evidenceEntry("sale-memo"),
            F.statementEntry("park", ["park-keys/admission"]),
            F.statementEntry("vance", ["vance-whereabouts/admission"]),
        ], theory: "She borrowed the key to stop the sale.")
        let result = try rules().evaluate(accusation)
        #expect(result.outcome == .solved)
        #expect(result.satisfied == [.motive, .means, .opportunity])
    }

    @Test func twoGroupsAreEnough() throws {
        let accusation = Accusation(culprit: vance, cited: [
            F.evidenceEntry("sale-memo"),
            F.statementEntry("vance", ["vance-gift-shop/admission", "vance-toast/truth"]),
        ], theory: "")
        let result = try rules().evaluate(accusation)
        #expect(result == RulesResult(outcome: .solved, satisfied: [.motive, .opportunity]))
    }

    @Test func oneGroupIsWeak() throws {
        let accusation = Accusation(culprit: vance, cited: [
            F.evidenceEntry("sale-memo"),
            F.evidenceEntry("till-log"),
            F.statementEntry("vance", ["vance-whereabouts/cover"]),
        ], theory: "")
        let result = try rules().evaluate(accusation)
        #expect(result == RulesResult(outcome: .rightCulpritWeakCase, satisfied: [.motive]))
    }

    @Test func nothingRelevantIsWeak() throws {
        let accusation = Accusation(culprit: vance, cited: [F.evidenceEntry("coat-ticket")], theory: "")
        #expect(try rules().evaluate(accusation) == RulesResult(outcome: .rightCulpritWeakCase, satisfied: []))
    }

    @Test func wrongCulpritStillReportsGroups() throws {
        let accusation = Accusation(culprit: SuspectID(rawValue: "bell"), cited: [
            F.evidenceEntry("sale-memo"),
            F.statementEntry("park", ["park-keys/admission"]),
        ], theory: "")
        let result = try rules().evaluate(accusation)
        #expect(result == RulesResult(outcome: .wrongCulprit, satisfied: [.motive, .means]))
    }

    @Test func contradictionEntryResolvesThroughCitedStatements() throws {
        let a = F.statementEntry("vance", ["vance-keys/admission"])
        let b = F.statementEntry("park", ["park-sale/truth"])
        guard case .statement(let sb) = b.content else { return }
        let note = NotebookEntry(id: UUID(), content: .contradiction(a: a.id, b: sb.id, explanation: "x"))
        let r = try rules()
        // Alone, the note cannot be resolved.
        #expect(r.evaluate(Accusation(culprit: vance, cited: [note], theory: "")).satisfied == [])
        let result = r.evaluate(Accusation(culprit: vance, cited: [note, a, b], theory: ""))
        #expect(result.outcome == .solved)
        #expect(r.groups(satisfiedBy: note, context: [a, b]) == [.means, .motive])
        #expect(r.groups(satisfiedBy: F.evidenceEntry("coat-ticket")) == [])
    }

    @Test func authoredContradictionEitherOrder() throws {
        let r = try rules()
        let cover = Statement(id: UUID(), suspect: vance, text: "t", claims: [F.cid("vance-toast/truth"), F.cid("vance-whereabouts/cover")])
        let dark = Statement(id: UUID(), suspect: SuspectID(rawValue: "park"), text: "t", claims: [F.cid("park-gift-shop/truth")])
        let unrelated = Statement(id: UUID(), suspect: vance, text: "t", claims: [F.cid("vance-lens/truth")])
        #expect(r.authoredContradiction(between: cover, and: dark)?.a == F.cid("vance-whereabouts/cover"))
        #expect(r.authoredContradiction(between: dark, and: cover)?.b == F.cid("park-gift-shop/truth"))
        #expect(r.authoredContradiction(between: cover, and: unrelated) == nil)
        #expect(r.authoredContradiction(between: dark, and: dark) == nil)
    }

    @Test func everyAuthoredContradictionIsFound() throws {
        let c = try F.halley()
        let r = VerdictRules(caseFile: c)
        for pair in c.contradictions {
            let a = Statement(id: UUID(), suspect: vance, text: "", claims: [pair.a])
            let b = Statement(id: UUID(), suspect: vance, text: "", claims: [pair.b])
            #expect(r.authoredContradiction(between: a, and: b)?.explanation == pair.explanation)
        }
    }
}
