// AlibiTests/IntentsWidgets/IntentsWidgetsTests.swift
// Pure logic behind Siri, Shortcuts, Spotlight and the case board widget.
import Foundation
import Testing
@testable import Alibi

@Suite("Deep links")
struct AlibiLinkTests {
    @Test func roundTripsEveryLink() {
        let links: [AlibiLink] = [.board, .ask(suspect: "park", question: "Where were you?"),
                                  .ask(suspect: "bell", question: nil), .evidence("till-log")]
        for link in links {
            #expect(AlibiLink(url: link.url) == link)
        }
    }

    @Test func parsesQuestionsWithSpacesAndPunctuation() throws {
        let url = try #require(URL(string: "alibi://ask?suspect=PARK&q=Where%20were%20you%20at%208:30%3F"))
        #expect(AlibiLink(url: url) == .ask(suspect: "park", question: "Where were you at 8:30?"))
    }

    @Test func emptyQuestionBecomesNil() throws {
        let url = try #require(URL(string: "alibi://ask?suspect=park&q=%20%20"))
        #expect(AlibiLink(url: url) == .ask(suspect: "park", question: nil))
    }

    @Test func clampsLongQuestions() throws {
        let long = String(repeating: "a", count: 500)
        let link = AlibiLink(url: AlibiLink.ask(suspect: "park", question: long).url)
        guard case .ask(_, let question) = link else { Issue.record("not an ask link"); return }
        #expect(question?.count == AlibiLink.questionLimit)
    }

    @Test func rejectsForeignAndMalformedLinks() throws {
        for text in ["https://example.com/ask?suspect=park", "alibi://ask", "alibi://ask?suspect=../etc",
                     "alibi://evidence/", "alibi://teleport"] {
            #expect(AlibiLink(url: try #require(URL(string: text))) == nil, "\(text)")
        }
    }
}

@Suite("Feature flag")
struct IntentsWidgetsFeatureTests {
    @Test func onByDefault() {
        #expect(IntentsWidgetsFeature.isEnabled([]))
        #expect(IntentsWidgetsFeature.isEnabled(["-AlibiForceScripted", "YES"]))
    }

    @Test func launchArgumentTurnsItOff() {
        #expect(!IntentsWidgetsFeature.isEnabled(["-AlibiFeatureintentswidgets", "NO"]))
        #expect(IntentsWidgetsFeature.isEnabled(["-AlibiFeatureintentswidgets", "YES"]))
        #expect(IntentsWidgetsFeature.isEnabled(["-AlibiFeatureintentswidgets"]))
    }

    @Test func launchLinkArgument() {
        #expect(IntentsWidgetsFeature.launchLink(in: ["-AlibiOpenLink", "alibi://board"]) == .board)
        #expect(IntentsWidgetsFeature.launchLink(in: ["-AlibiOpenLink"]) == nil)
        #expect(IntentsWidgetsFeature.launchLink(in: ["-AlibiOpenLink", "https://example.com"]) == nil)
        #expect(IntentsWidgetsFeature.launchLink(in: []) == nil)
    }
}

@Suite("Case board")
struct CaseBoardBuilderTests {
    typealias F = EngineFixtures

    private func reply(broke: [String] = []) -> SuspectReply {
        SuspectReply(text: "Hm.", claims: [], brokeMemories: broke.map { MemoryID(rawValue: $0) },
                     origin: .scripted, countsAgainstLimit: true, isPinnable: true)
    }

    @Test func noCaseIsEmptyBoard() {
        let board = CaseBoardBuilder.snapshot(caseFile: nil, state: nil, phase: .home)
        #expect(board.stage == .noCase)
        #expect(board.suspects.isEmpty)
        #expect(board.evidenceLine.isEmpty)
    }

    @Test func freshCaseShowsEveryoneUnquestioned() throws {
        let caseFile = try F.shippedHalley()
        let board = CaseBoardBuilder.snapshot(caseFile: caseFile, state: GameState(caseFile: caseFile),
                                              phase: .briefing)
        #expect(board.stage == .briefing)
        #expect(board.caseTitle == "The Halley Lens")
        #expect(board.suspects.map(\.id) == caseFile.suspects.map(\.id.rawValue))
        #expect(board.suspects.allSatisfy { $0.standing == .unquestioned && $0.questionsLeft == caseFile.questionsPerSuspect })
        #expect(board.evidenceFound == 0)
        #expect(board.evidenceTotal == caseFile.evidence.count)
        #expect(board.headline == "Briefing open")
    }

    @Test func tracksQuestionsCluesAndBrokenStories() throws {
        let caseFile = try F.shippedHalley()
        var state = GameState(caseFile: caseFile)
        let park = SuspectID(rawValue: "park"), vance = SuspectID(rawValue: "vance")
        _ = state.collect(EvidenceID(rawValue: "till-log"))
        _ = state.collect(EvidenceID(rawValue: "key-log"))
        _ = state.recordPlayerMove(.question("Where were you?"), to: park)
        state.recordReply(reply(), from: park)
        _ = state.recordPlayerMove(.present(F.ev("till-log"), title: "Till log", comment: nil), to: vance)
        state.recordReply(reply(broke: ["vance-where"]), from: vance)

        let board = CaseBoardBuilder.snapshot(caseFile: caseFile, state: state, phase: .investigation)
        let cards = Dictionary(uniqueKeysWithValues: board.suspects.map { ($0.id, $0) })
        #expect(board.stage == .investigating)
        #expect(board.evidenceFound == 2)
        #expect(board.evidenceLine == "2/\(caseFile.evidence.count) clues")
        #expect(cards["park"]?.standing == .questioned)
        #expect(cards["park"]?.questionsAsked == 1)
        #expect(cards["park"]?.statusText == "\(caseFile.questionsPerSuspect - 1) left")
        #expect(cards["vance"]?.standing == .storyBroken)
        #expect(cards["vance"]?.statusText == "Story broken")
        #expect(cards["bell"]?.standing == .unquestioned)
        #expect(board.headline == "1 story broken")
    }

    @Test func verdictClosesTheBoard() {
        let rules = RulesResult(outcome: .wrongCulprit, satisfied: [])
        let verdict = Verdict(rules: rules, motive: .unsupported, means: .unsupported, opportunity: .unsupported,
                              summary: "", irrelevantItems: [], solutionNarrative: "", origin: .scripted)
        #expect(CaseBoardBuilder.stage(phase: .verdict, verdict: verdict) == .wrongCulprit)
        #expect(CaseBoardBuilder.stage(phase: .investigation, verdict: nil) == .investigating)
        #expect(CaseBoardSnapshot.Stage.wrongCulprit.isClosed)
    }

    @Test func facesMatchTheDioramaFigures() {
        let vance = CaseBoardBuilder.face(for: SuspectID(rawValue: "vance"))
        #expect(vance.hair == .silverBun && vance.accessory == .glasses)
        #expect(vance.coat == Palette.hex(.vanceTeal))
        let park = CaseBoardBuilder.face(for: SuspectID(rawValue: "park"))
        #expect(park.hair == .flatCap && park.accessory == .keys)
        let stranger = CaseBoardBuilder.face(for: SuspectID(rawValue: "stranger"))
        #expect(stranger == CaseBoardBuilder.face(for: SuspectID(rawValue: "stranger")))
        #expect(stranger.hair == .short)
    }

    @Test func shortNamesSkipHonorifics() {
        #expect(CaseBoardBuilder.shortName("Dr. Imogen Vance") == "Imogen")
        #expect(CaseBoardBuilder.shortName("Theo Park") == "Theo")
        #expect(CaseBoardBuilder.shortName("Cher") == "Cher")
    }

    @Test func storeSkipsUnchangedBoards() throws {
        let defaults = try #require(UserDefaults(suiteName: "board-test-\(UUID().uuidString)"))
        let store = BoardStore(defaults: defaults)
        var board = CaseBoardSnapshot.sample
        #expect(store.save(board))
        board.updatedAt = .now
        #expect(!store.save(board), "only the timestamp changed")
        board.evidenceFound += 1
        #expect(store.save(board))
        #expect(store.load() == board)
    }
}

@Suite("Routing")
struct RoutePlannerTests {
    private func context(_ phase: GameStore.Phase, closed: Bool = false) -> RouteContext {
        RouteContext(phase: phase, openCaseID: phase == .home ? nil : "halley-lens", isClosed: closed,
                     suspects: ["vance", "park", "bell"], evidence: ["till-log"], defaultCaseID: "halley-lens")
    }

    @Test func askFromHomeOpensTheCaseAndTypesTheQuestion() {
        let steps = RoutePlanner.plan(.ask(suspect: "park", question: "Where were you?"), in: context(.home))
        #expect(steps == [.startCase("halley-lens"), .beginInvestigation, .select(SuspectID(rawValue: "park")),
                          .fillDraft("Where were you?")])
    }

    @Test func askMidCaseOnlySelects() {
        #expect(RoutePlanner.plan(.ask(suspect: "bell", question: nil), in: context(.investigation))
                == [.select(SuspectID(rawValue: "bell"))])
        #expect(RoutePlanner.plan(.ask(suspect: "bell", question: nil), in: context(.briefing))
                == [.beginInvestigation, .select(SuspectID(rawValue: "bell"))])
    }

    @Test func unknownSuspectFallsBackToThePeopleList() {
        #expect(RoutePlanner.plan(.ask(suspect: "nobody", question: "Hi"), in: context(.investigation)) == [.showPeople])
    }

    @Test func closedCaseIgnoresQuestionsAndClues() {
        #expect(RoutePlanner.plan(.ask(suspect: "park", question: "Hi"), in: context(.verdict, closed: true)).isEmpty)
        #expect(RoutePlanner.plan(.evidence("till-log"), in: context(.verdict, closed: true)).isEmpty)
        #expect(RoutePlanner.plan(.board, in: context(.verdict, closed: true)).isEmpty)
    }

    @Test func evidenceLinksExamineKnownClues() {
        #expect(RoutePlanner.plan(.evidence("till-log"), in: context(.investigation))
                == [.examine(EvidenceID(rawValue: "till-log"))])
        #expect(RoutePlanner.plan(.evidence("forged"), in: context(.investigation)).isEmpty)
    }
}

@Suite("Siri names and Spotlight")
struct SuspectDirectoryTests {
    @Test func matchesFirstLastAndFullNames() {
        #expect(SuspectDirectory.matches("Theo Park", id: "park", query: "Theo"))
        #expect(SuspectDirectory.matches("Theo Park", id: "park", query: "theo park"))
        #expect(SuspectDirectory.matches("Dr. Imogen Vance", id: "vance", query: "Dr Vance"))
        #expect(!SuspectDirectory.matches("Theo Park", id: "park", query: "Marcus"))
        #expect(!SuspectDirectory.matches("Theo Park", id: "park", query: "the"))
    }

    @Test func nicknamesAreFirstAndLastNames() {
        #expect(SuspectDirectory.nicknames(for: "Dr. Imogen Vance") == ["Imogen", "Vance"])
    }

    @Test func spotlightIndexesOnlyWhatThePlayerHas() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        var state = GameState(caseFile: caseFile)
        _ = state.collect(EvidenceID(rawValue: "till-log"))
        let board = CaseBoardBuilder.snapshot(caseFile: caseFile, state: state, phase: .investigation)
        let entries = CaseSpotlight.entries(caseFile: caseFile, board: board,
                                            collected: CaseSpotlight.collectedEvidence(in: state))
        #expect(entries.count == 1 + caseFile.suspects.count + 1)
        #expect(entries.first?.title == "Case file: The Halley Lens")
        #expect(entries.contains { $0.id == "alibi://evidence/till-log" })
        #expect(!entries.contains { $0.id == "alibi://evidence/key-log" })
        for entry in entries {
            #expect(AlibiLink(url: try #require(URL(string: entry.id))) != nil)
            #expect(!entry.detail.contains(caseFile.solution.motive))
        }
    }
}
