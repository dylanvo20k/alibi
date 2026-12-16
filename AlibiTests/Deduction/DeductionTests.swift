// AlibiTests/Deduction/DeductionTests.swift
// Deduction crafting: the authored book, the crafter, the rules, the phrasing guard and the store flow.
import Foundation
import Testing
@testable import Alibi

enum DeductionFixtures {
    static func book(filePath: String = #filePath) throws -> DeductionBook {
        let catalog = DeductionCatalog()
        let bundled = catalog.book(for: "halley-lens")
        if !bundled.deductions.isEmpty { return bundled }
        let url = URL(fileURLWithPath: filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Alibi/Resources/Deductions/halley-lens.deductions.json")
        return try DeductionCatalog.decode(Data(contentsOf: url))
    }

    static func crafter() throws -> DeductionCrafter { DeductionCrafter(book: try book()) }
}

struct DeductionBookTests {
    @Test func shippedBookValidatesAgainstTheCase() throws {
        let problems = DeductionValidator.validate(try DeductionFixtures.book(), against: try EngineFixtures.shippedHalley())
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test func shippedBookCoversEveryProofGroup() throws {
        let supported = Set(try DeductionFixtures.book().deductions.flatMap(\.supports))
        #expect(supported == [.motive, .means, .opportunity])
    }

    @Test func validatorCatchesBadReferences() throws {
        let bad = DeductionBook(caseID: "halley-lens", deductions: [
            AuthoredDeduction(id: "x", slots: [[EngineFixtures.ev("nope")], [EngineFixtures.cl("vance-sale/cover")]],
                              title: "X", text: "X.", supports: [], about: nil),
            AuthoredDeduction(id: "x", slots: [[EngineFixtures.ev("till-log")]],
                              title: "Y", text: "Y.", supports: [], about: SuspectID(rawValue: "ghost")),
        ])
        let problems = DeductionValidator.validate(bad, against: try EngineFixtures.shippedHalley())
        #expect(problems.contains("x: unknown evidence nope"))
        #expect(problems.contains("x: unknown claim vance-sale/cover"))
        #expect(problems.contains("x: duplicate id"))
        #expect(problems.contains("x: needs exactly two slots"))
        #expect(problems.contains("x: unknown suspect"))
    }

    @Test func missingSidecarMeansNoDeductions() {
        #expect(DeductionCatalog().book(for: "no-such-case").deductions.isEmpty)
    }
}

struct DeductionCrafterTests {
    private let till = EngineFixtures.evidenceEntry("till-log")
    private let vanceCover = EngineFixtures.statementEntry("vance", ["vance-gift-shop/cover"])

    @Test func tillLogAndTheCoverStoryFormTheDeductionInEitherOrder() throws {
        let crafter = try DeductionFixtures.crafter()
        for (a, b) in [(till, vanceCover), (vanceCover, till)] {
            guard case .formed(let d, let proofs) = crafter.combine(a, b) else {
                Issue.record("expected a deduction"); return
            }
            #expect(d.id == "till-alibi-fails")
            #expect(d.supports == [.opportunity])
            #expect(proofs == [EngineFixtures.ev("till-log"), EngineFixtures.cl("vance-gift-shop/cover")])
        }
    }

    @Test func aKnownDeductionIsReportedAsKnown() throws {
        let outcome = try DeductionFixtures.crafter().combine(till, vanceCover, known: ["till-alibi-fails"])
        guard case .alreadyKnown(let d) = outcome else { Issue.record("expected known"); return }
        #expect(d.id == "till-alibi-fails")
    }

    @Test func unrelatedPairsAreWarmOrCold() throws {
        let crafter = try DeductionFixtures.crafter()
        // Both items belong to some deduction, just not together.
        #expect(crafter.combine(till, EngineFixtures.evidenceEntry("coat-ticket")) == .nothing(warm: true))
        // Neither belongs to any deduction.
        let cold = crafter.combine(EngineFixtures.statementEntry("bell", ["bell-keys/truth"]),
                                   EngineFixtures.statementEntry("park", ["park-toast/truth"]))
        #expect(cold == .nothing(warm: false))
    }

    @Test func sameItemOrAConclusionCannotBeCombined() throws {
        let crafter = try DeductionFixtures.crafter()
        #expect(crafter.combine(till, till) == .invalid)
        let note = NotebookEntry(id: UUID(), content: .contradiction(a: UUID(), b: UUID(), explanation: "x"))
        #expect(crafter.combine(note, till) == .invalid)
        #expect(!DeductionCrafter.canCombine(note))
    }

    @Test func aStatementWithSeveralClaimsMatchesOnAnyOfThem() throws {
        let both = EngineFixtures.statementEntry("vance", ["vance-toast/truth", "vance-whereabouts/cover"])
        guard case .formed(let d, _) = try DeductionFixtures.crafter().combine(both, till) else {
            Issue.record("expected a deduction"); return
        }
        #expect(d.id == "till-alibi-fails")
    }

    @Test func reachableListsWhatTheNotebookCouldForm() throws {
        let crafter = try DeductionFixtures.crafter()
        let reachable = crafter.reachable(from: [till, vanceCover, EngineFixtures.evidenceEntry("key-log"),
                                                 EngineFixtures.evidenceEntry("display-case")])
        #expect(reachable == ["till-alibi-fails", "key-made-the-difference"])
    }
}

struct DeductionRulesTests {
    private func crafted(_ supports: [ProofGroup.Kind]) -> CraftedDeduction {
        CraftedDeduction(id: UUID(), deduction: "d", title: "T", text: "Text.", inputs: [UUID(), UUID()],
                         proofs: [], supports: supports, origin: .authored)
    }

    @Test func aDeductionTurnsAWeakCaseIntoASolvedOne() throws {
        let caseFile = try EngineFixtures.halley()
        let vance = SuspectID(rawValue: "vance")
        let base = RulesResult(outcome: .rightCulpritWeakCase, satisfied: [.motive])
        let result = DeductionRules.augment(base, culprit: vance, with: [crafted([.opportunity])], solution: caseFile.solution)
        #expect(result.outcome == .solved)
        #expect(result.satisfied == [.motive, .opportunity])
    }

    @Test func deductionsNeverRescueTheWrongCulprit() throws {
        let caseFile = try EngineFixtures.halley()
        let base = RulesResult(outcome: .wrongCulprit, satisfied: [])
        let result = DeductionRules.augment(base, culprit: SuspectID(rawValue: "bell"),
                                            with: [crafted([.opportunity, .means])], solution: caseFile.solution)
        #expect(result.outcome == .wrongCulprit)
    }

    @Test func citationCarriesTheTextAndRoundTrips() {
        let d = crafted([.means])
        let entry = DeductionRules.citation(for: d)
        #expect(entry.id == d.id)
        guard case .contradiction(let a, let b, let text) = entry.content else { Issue.record("shape"); return }
        #expect([a, b] == d.inputs)
        #expect(text == "Text.")
        #expect(DeductionRules.deductions(in: [entry, EngineFixtures.evidenceEntry("till-log")], held: [d, crafted([])]) == [d])
    }
}

struct DeductionPhraseGuardTests {
    private let authored = "Dr. Vance held the master key from 8:35 to 9:05, and the case was opened with a key, not forced."

    @Test func acceptsARewordingThatKeepsTheFacts() {
        let candidate = "\"From 8:35 to 9:05 the master key was with Dr. Vance, and a key opened the case.\""
        #expect(DeductionPhraseGuard.accept(candidate, for: authored)
                == "From 8:35 to 9:05 the master key was with Dr. Vance, and a key opened the case.")
    }

    @Test func rejectsDroppedOrInventedTimesAndNames() {
        #expect(DeductionPhraseGuard.accept("Dr. Vance held the key from 8:35, and the case was opened.", for: authored) == nil)
        #expect(DeductionPhraseGuard.accept("Dr. Vance held the key from 8:35 to 9:05 and at 9:30.", for: authored) == nil)
        #expect(DeductionPhraseGuard.accept("She held the master key from 8:35 to 9:05.", for: authored) == nil)
        #expect(DeductionPhraseGuard.accept("", for: authored) == nil)
        #expect(DeductionPhraseGuard.accept(String(repeating: "a", count: 300), for: authored) == nil)
    }

    @Test func namesSkipHonorificsAndSentenceStarts() {
        #expect(DeductionPhraseGuard.names(in: authored) == ["Vance"])
        #expect(DeductionPhraseGuard.names(in: "When Marcus Bell reached the Dome Room it was empty.")
                == ["Marcus", "Bell", "Dome", "Room"])
    }
}

struct DeductionFeatureFlagTests {
    @Test func onByDefaultAndOffWhenTheLaunchArgumentSaysSo() throws {
        let defaults = try #require(UserDefaults(suiteName: "deduction-flag-\(UUID().uuidString)"))
        #expect(DeductionCraftFeature.isEnabled(defaults))
        defaults.set(false, forKey: DeductionCraftFeature.launchKey)
        #expect(!DeductionCraftFeature.isEnabled(defaults))
    }
}

@MainActor
struct DeductionStoreTests {
    private func store() throws -> GameStore {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository())
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        return store
    }

    private func pinnedStatement(_ store: GameStore, from suspect: String, asking question: String) async throws -> NotebookEntry {
        let id = SuspectID(rawValue: suspect)
        store.select(id)
        store.draft = question
        store.send()
        await store.activeTurn?.value
        let reply = try #require(store.transcript(for: id).last)
        store.pin(messageID: reply.id)
        return try #require(store.statementEntries.last)
    }

    @Test func craftPresentAndCiteADeduction() async throws {
        let store = try store()
        #expect(store.deductionsEnabled)
        store.take(EvidenceID(rawValue: "till-log"))
        store.take(EvidenceID(rawValue: "sale-memo"))
        let cover = try await pinnedStatement(store, from: "vance", asking: "Where were you after the toast?")
        let till = try #require(store.notebook.first { $0.content == .evidence(EvidenceID(rawValue: "till-log")) })

        let outcome = await store.craft(cover, till)
        guard case .formed(let authored, _) = outcome else { Issue.record("expected a deduction, got \(outcome)"); return }
        #expect(authored.id == "till-alibi-fails")
        let deduction = try #require(store.deductions.first)
        #expect(deduction.text == authored.text)
        #expect(deduction.origin == .authored)

        // A second attempt with the same pair is already known and adds nothing.
        #expect(await store.craft(till, cover) == .alreadyKnown(authored))
        #expect(store.deductions.count == 1)

        // Presenting the deduction presents the till log, which breaks Vance's cover story.
        let before = store.questionsLeft(for: SuspectID(rawValue: "vance"))
        store.present(deduction)
        await store.activeTurn?.value
        let transcript = store.transcript(for: SuspectID(rawValue: "vance"))
        let presented = try #require(transcript.dropLast().last)
        #expect(presented.presented == .evidence(EvidenceID(rawValue: "till-log")))
        #expect(presented.text == deduction.text)
        #expect(transcript.last?.reply?.brokeMemories.isEmpty == false)
        #expect(store.questionsLeft(for: SuspectID(rawValue: "vance")) <= before)

        // The deduction alone proves opportunity; with the sale memo the case is solved.
        let memo = try #require(store.notebook.first { $0.content == .evidence(EvidenceID(rawValue: "sale-memo")) })
        let citation = try #require(store.deductionCitation(id: deduction.id))
        #expect(store.title(for: citation) == "Deduction: \(deduction.title)")
        await store.accuse(Accusation(culprit: SuspectID(rawValue: "vance"), cited: [citation, memo], theory: ""))
        let verdict = try #require(store.state?.verdict)
        #expect(verdict.rules.outcome == .solved)
        #expect(verdict.rules.satisfied == [.motive, .opportunity])
        #expect(verdict.opportunity == .established)
    }

    @Test func withoutTheDeductionTheSameCaseIsWeak() async throws {
        let store = try store()
        store.take(EvidenceID(rawValue: "till-log"))
        store.take(EvidenceID(rawValue: "sale-memo"))
        let cited = store.notebook.filter { if case .evidence = $0.content { true } else { false } }
        await store.accuse(Accusation(culprit: SuspectID(rawValue: "vance"), cited: cited, theory: ""))
        #expect(store.state?.verdict?.rules.outcome == .rightCulpritWeakCase)
    }

    @Test func restartClearsDeductions() async throws {
        let store = try store()
        store.take(EvidenceID(rawValue: "key-log"))
        store.take(EvidenceID(rawValue: "display-case"))
        let items = store.craftableEntries
        #expect(items.count == 2)
        _ = await store.craft(items[0], items[1])
        #expect(store.deductions.count == 1)
        store.restart()
        #expect(store.deductions.isEmpty)
        #expect(!store.deductionsEnabled)
    }
}
