import Foundation
import Testing
@testable import Alibi

@Suite struct HeadlineTests {
    typealias F = EngineFixtures
    let vance = SuspectID(rawValue: "vance")
    let bell = SuspectID(rawValue: "bell")
    let park = SuspectID(rawValue: "park")

    func verdict(_ outcome: Outcome, _ satisfied: Set<ProofGroup.Kind>) -> Verdict {
        Verdict(rules: RulesResult(outcome: outcome, satisfied: satisfied),
                motive: satisfied.contains(.motive) ? .established : .unsupported,
                means: satisfied.contains(.means) ? .established : .partial,
                opportunity: satisfied.contains(.opportunity) ? .established : .unsupported,
                summary: "s", irrelevantItems: [], solutionNarrative: "n", origin: .scripted)
    }

    var lies: [HeadlineBrief.BrokenLie] {
        [HeadlineBrief.BrokenLie(suspect: vance, speaker: "Dr. Imogen Vance", told: "I was counting the till.",
                                 truth: "I borrowed Theo's key."),
         HeadlineBrief.BrokenLie(suspect: bell, speaker: "Marcus Bell", told: "I never left the hall.",
                                 truth: "I went up for a photograph at 8:50.")]
    }

    func brief(_ outcome: Outcome, accused: SuspectID, satisfied: Set<ProofGroup.Kind> = [.motive, .means]) throws -> HeadlineBrief {
        HeadlineBrief(caseFile: try F.shippedHalley(), verdict: verdict(outcome, satisfied), accused: accused,
                      brokenLies: lies, publishedOn: Date(timeIntervalSince1970: 1_797_000_000))
    }

    func facts(_ b: HeadlineBrief) -> String { b.factLines.joined(separator: "\n") }

    func names() throws -> [String] { try F.shippedHalley().suspects.map(\.name) }

    // MARK: Flag

    @Test func flagDefaultsOnAndCanBeTurnedOff() {
        #expect(HeadlineFeature.isEnabled([]))
        #expect(HeadlineFeature.isEnabled(["-AlibiFeatureheadline", "YES"]))
        #expect(!HeadlineFeature.isEnabled(["-AlibiFeatureheadline", "NO"]))
        #expect(HeadlineFeature.isEnabled(["-AlibiFeatureheadline"]))
    }

    // MARK: Brief

    @Test func eventDropsInstructionsAndMovesToPastTense() {
        let text = "Tonight the gala ran late. At 9:15 the lens was gone. Three people had the chance to take it. Question them, and show who did it."
        #expect(HeadlineBrief.eventSummary(from: text) == "Last night the gala ran late. At 9:15 the lens was gone.")
    }

    @Test func wrongAccusationHidesTheCulprit() throws {
        let b = try brief(.wrongCulprit, accused: bell)
        #expect(b.forbiddenNames == ["Dr. Imogen Vance"])
        #expect(b.brokenLies.map(\.suspect) == [bell])
        #expect(!facts(b).contains("The detective showed"))
        let facts = b.factLines.joined(separator: "\n")
        #expect(!facts.contains("Vance"))
        #expect(!facts.contains(b.motive))
        #expect(b.pullQuote?.speaker == "Marcus Bell")
    }

    @Test func solvedBriefCarriesMotiveAndMethod() throws {
        let b = try brief(.solved, accused: vance)
        let facts = b.factLines.joined(separator: "\n")
        #expect(facts.contains(b.method))
        #expect(facts.contains("Why:"))
        #expect(b.forbiddenNames.isEmpty)
        #expect(b.pullQuote == FrontPage.PullQuote(text: "I borrowed Theo's key.", speaker: "Dr. Imogen Vance"))
        #expect(b.findings.map(\.kind) == [.motive, .means, .opportunity])
    }

    @Test func weakCaseListsWhatWasMissing() throws {
        let b = try brief(.rightCulpritWeakCase, accused: vance, satisfied: [.motive])
        #expect(b.missing == [.means, .opportunity])
        #expect(b.factLines.contains("Left unproven: means and opportunity."))
    }

    @Test func surnameSkipsTitles() {
        #expect(HeadlineBrief.surname("Dr. Imogen Vance") == "Vance")
        #expect(HeadlineBrief.nameTokens("Dr. Imogen Vance") == ["Imogen", "Vance"])
    }

    @Test func datelineIsStable() throws {
        let line = try brief(.solved, accused: vance).dateline
        #expect(line.hasSuffix(", 2026"))
        #expect(line.split(separator: ",").count == 3)
    }

    // MARK: Template

    @Test(arguments: [(Outcome.solved, "vance"), (.rightCulpritWeakCase, "vance"), (.wrongCulprit, "bell"), (.wrongCulprit, "park")])
    func templatePassesTheGuard(outcome: Outcome, accused: String) async throws {
        let b = try brief(outcome, accused: SuspectID(rawValue: accused))
        let copy = TemplateFrontPageWriter.copy(for: b)
        _ = try FrontPageGuard.check(copy, against: b, allSuspectNames: try names())
        let page = await TemplateFrontPageWriter().write(b)
        #expect(page.paragraphs.count == 2)
        #expect(page.origin == .template)
        #expect(page.outcome == outcome)
    }

    @Test func templateHeadlinesNameTheAccused() throws {
        #expect(TemplateFrontPageWriter.copy(for: try brief(.solved, accused: vance)).headline == "Vance Named in Halley Lens Affair")
        #expect(TemplateFrontPageWriter.copy(for: try brief(.wrongCulprit, accused: bell)).headline.contains("Bell"))
    }

    // MARK: Guard

    func copy(headline: String = "Vance Named in Lens Theft", deck: String = "The curator is unmasked.",
              byline: String = "By Ada Finch", lead: String = "Dr. Imogen Vance was named last night.",
              follow: String = "The case held.") -> FrontPageCopy {
        FrontPageCopy(headline: headline, deck: deck, byline: byline, lead: lead, follow: follow)
    }

    @Test func guardAcceptsGroundedCopyAndTidiesIt() throws {
        let b = try brief(.solved, accused: vance)
        let checked = try FrontPageGuard.check(copy(headline: "  \"Vance  Named in Lens Theft\" "), against: b, allSuspectNames: try names())
        #expect(checked.headline == "Vance Named in Lens Theft")
    }

    @Test func guardRejectsTheHiddenCulprit() throws {
        let b = try brief(.wrongCulprit, accused: bell)
        #expect(throws: FrontPageGuard.Rejection.forbiddenName("Vance")) {
            try FrontPageGuard.check(copy(headline: "Bell Cleared", lead: "Bell was cleared. VANCE is next."),
                                     against: b, allSuspectNames: try names())
        }
    }

    @Test func guardRejectsSuspectInByline() throws {
        let b = try brief(.solved, accused: vance)
        #expect(throws: FrontPageGuard.Rejection.unknownSuspect("Park")) {
            try FrontPageGuard.check(copy(byline: "By Ada Park"), against: b, allSuspectNames: try names())
        }
    }

    @Test func guardRequiresTheAccused() throws {
        let b = try brief(.solved, accused: vance)
        #expect(throws: FrontPageGuard.Rejection.accusedMissing) {
            try FrontPageGuard.check(copy(headline: "Lens Found", lead: "A thief was named."), against: b, allSuspectNames: try names())
        }
    }

    @Test func guardRejectsInventedTimes() throws {
        let b = try brief(.solved, accused: vance)
        #expect(throws: FrontPageGuard.Rejection.unknownTime("10:42")) {
            try FrontPageGuard.check(copy(follow: "At 10:42 she fled."), against: b, allSuspectNames: try names())
        }
        // Times from the facts are fine.
        _ = try FrontPageGuard.check(copy(follow: "At 9:15 the case was found open."), against: b, allSuspectNames: try names())
    }

    @Test func guardRejectsClaimsOfConviction() throws {
        let b = try brief(.rightCulpritWeakCase, accused: vance, satisfied: [])
        #expect(throws: FrontPageGuard.Rejection.wrongOutcome) {
            try FrontPageGuard.check(copy(follow: "She confessed at once."), against: b, allSuspectNames: try names())
        }
    }

    @Test func guardRejectsEmptyAndOverlongFields() throws {
        let b = try brief(.solved, accused: vance)
        #expect(throws: FrontPageGuard.Rejection.empty("deck")) {
            try FrontPageGuard.check(copy(deck: "  "), against: b, allSuspectNames: try names())
        }
        #expect(throws: FrontPageGuard.Rejection.tooLong("headline")) {
            try FrontPageGuard.check(copy(headline: "Vance " + String(repeating: "x", count: 100)), against: b, allSuspectNames: try names())
        }
    }

    @Test func wordMatchIsWholeWordAndCaseAware() {
        #expect(FrontPageGuard.containsWord("Park", in: "Theo Park said"))
        #expect(FrontPageGuard.containsWord("Park", in: "PARK SPEAKS"))
        #expect(!FrontPageGuard.containsWord("Park", in: "a walk in the park"))
        #expect(!FrontPageGuard.containsWord("Bell", in: "Bellamy"))
    }

    // MARK: Every case (SGT)

    /// The paper of every bundled case, in all three outcomes and against every wrong suspect, passes the guard.
    @Test(arguments: ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart", "fairweather-cup",
                      "ludgate-negative"])
    func everyCasesTemplatePassesTheGuard(_ id: String) async throws {
        let caseFile = try CaseRepository().loadCase(id: id)
        let culprit = caseFile.solution.culprit
        let names = caseFile.suspects.map(\.name)
        var cases: [(Outcome, SuspectID)] = [(.solved, culprit), (.rightCulpritWeakCase, culprit)]
        cases += caseFile.suspects.filter { $0.id != culprit }.map { (.wrongCulprit, $0.id) }
        for (outcome, accused) in cases {
            let satisfied: Set<ProofGroup.Kind> = outcome == .rightCulpritWeakCase ? [.motive] : [.motive, .means, .opportunity]
            let b = HeadlineBrief(caseFile: caseFile, verdict: verdict(outcome, satisfied), accused: accused,
                                  brokenLies: [], publishedOn: Date(timeIntervalSince1970: 1_797_000_000))
            let copy = TemplateFrontPageWriter.copy(for: b)
            #expect(throws: Never.self, "\(id) \(outcome) \(accused.rawValue)") {
                _ = try FrontPageGuard.check(copy, against: b, allSuspectNames: names)
            }
            for word in CaseVocabulary.bannedWords {
                let all = [copy.headline, copy.deck, copy.lead, copy.follow].joined(separator: " ")
                #expect(!CaseVocabulary.mentions(all, word), "\(id): '\(word)' in the paper")
            }
            let page = await TemplateFrontPageWriter().write(b)
            #expect(page.masthead == HeadlineBrief.masthead(for: caseFile.meta, caseID: caseFile.id))
            #expect(page.dateline.hasPrefix(caseFile.meta.location))
        }
    }

    @Test func mastheadsComeFromTheCaseLocation() throws {
        var meta = CaseMeta.unlisted
        meta.order = 1
        meta.location = "Pinecrest Observatory"
        #expect(HeadlineBrief.masthead(for: meta, caseID: "a") == "The Pinecrest Ledger")
        meta.order = 2
        meta.location = "The Aurora Limited, Halvard Pass"
        #expect(HeadlineBrief.masthead(for: meta, caseID: "a") == "The Halvard Courier")
        meta.location = ""
        #expect(HeadlineBrief.masthead(for: meta, caseID: "a") == HeadlineBrief.defaultMasthead)
        meta.order = 0
        meta.location = "Harrowgate Hall"
        let generated = HeadlineBrief.masthead(for: meta, caseID: "cold-2026-12-16")
        #expect(generated.hasPrefix("The Harrowgate "))
        #expect(generated == HeadlineBrief.masthead(for: meta, caseID: "cold-2026-12-16"))
    }

    /// Eight campaign cases, eight titles; the first five are the ones the shipped papers already carry.
    @Test func everyCampaignCaseGetsItsOwnMastheadTitle() {
        #expect(HeadlineBrief.mastheadTitles
                == ["Ledger", "Courier", "Gazette", "Herald", "Chronicle", "Beacon", "Dispatch", "Examiner"])
        #expect(Set(HeadlineBrief.mastheadTitles).count == 8)
        var meta = CaseMeta.unlisted
        meta.location = "Harbour Town"
        let papers = (1...8).map { order -> String in
            meta.order = order
            return HeadlineBrief.masthead(for: meta, caseID: "case-\(order)")
        }
        #expect(papers == ["The Harbour Ledger", "The Harbour Courier", "The Harbour Gazette", "The Harbour Herald",
                           "The Harbour Chronicle", "The Harbour Beacon", "The Harbour Dispatch", "The Harbour Examiner"])
    }

    @Test func theFirstFiveCasesKeepTheirMastheads() throws {
        let expected = [
            "halley-lens": "The Pinecrest Ledger",
            "kestrel-violin": "The Halvard Courier",
            "prompt-book": "The Orpheum Gazette",
            "ghost-orchid": "The Thornfield Herald",
            "wren-chart": "The Harrowgate Chronicle",
        ]
        for (id, masthead) in expected {
            let file = try CaseRepository().loadCase(id: id)
            #expect(HeadlineBrief.masthead(for: file.meta, caseID: file.id) == masthead, "\(id)")
        }
    }

    @Test func caseSixNoLongerSharesCaseOnesTitle() throws {
        let six = try CaseRepository().loadCase(id: "fairweather-cup")
        #expect(six.meta.order == 6)
        #expect(HeadlineBrief.masthead(for: six.meta, caseID: six.id) == "The Gull Beacon")
    }

    /// D34: case 7's Morning Paper is the paper in its own story.
    @Test func caseSevensPaperIsTheLudgateDispatch() throws {
        let seven = try CaseRepository().loadCase(id: "ludgate-negative")
        #expect(seven.meta.order == 7)
        #expect(seven.meta.location == "Ludgate Print Works")
        #expect(HeadlineBrief.masthead(for: seven.meta, caseID: seven.id) == "The Ludgate Dispatch")
    }

    /// A generated case still draws from the first five titles, so a cold case's paper keeps the name it
    /// had before the campaign grew.
    @Test func generatedCasesKeepTheirMastheads() {
        var meta = CaseMeta.unlisted
        meta.order = 0
        meta.location = "Harrowgate Hall"
        let firstFive = Set(HeadlineBrief.mastheadTitles.prefix(HeadlineBrief.generatedMastheadTitles))
        #expect(firstFive == ["Ledger", "Courier", "Gazette", "Herald", "Chronicle"])
        for day in 1...28 {
            let id = String(format: "cold-2026-12-%02d", day)
            let masthead = HeadlineBrief.masthead(for: meta, caseID: id)
            let title = String(masthead.dropFirst("The Harrowgate ".count))
            #expect(masthead.hasPrefix("The Harrowgate ") && firstFive.contains(title), "\(id): \(masthead)")
            let hash = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
            #expect(title == HeadlineBrief.mastheadTitles[hash % 5], "\(id) keeps the title it had with five titles")
        }
    }

    @Test func everyCampaignPaperHasItsOwnMasthead() throws {
        let ids = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart", "fairweather-cup",
                   "ludgate-negative"]
        let mastheads = try ids.map { id in
            let file = try CaseRepository().loadCase(id: id)
            return HeadlineBrief.masthead(for: file.meta, caseID: file.id)
        }
        #expect(Set(mastheads).count == ids.count, "\(mastheads)")
    }
}
