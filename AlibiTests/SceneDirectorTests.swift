// AlibiTests/SceneDirectorTests.swift
// The pure mapping from game state to scene snapshot (PLAN-3D 4.2 and 1.6). Owned by workstream G.
import Foundation
import Testing
@testable import Alibi

@Suite("SceneDirector")
struct SceneDirectorTests {
    let vance = SuspectID(rawValue: "vance")
    let park = SuspectID(rawValue: "park")
    let bell = SuspectID(rawValue: "bell")
    let displayCase = EvidenceID(rawValue: "display-case")
    let tillLog = EvidenceID(rawValue: "till-log")
    let keyLog = EvidenceID(rawValue: "key-log")
    let coatTicket = EvidenceID(rawValue: "coat-ticket")

    // MARK: Helpers

    func caseFile() throws -> CaseFile { try EngineFixtures.shippedHalley() }

    func input(_ phase: SceneInput.Phase = .investigation, _ caseFile: CaseFile, state: GameState? = nil) -> SceneInput {
        SceneInput(phase: phase, caseFile: caseFile, state: state ?? GameState(caseFile: caseFile),
                   selectedSuspect: nil, answeringSuspect: nil, isStreaming: false, talkPulse: 0,
                   pendingMove: nil, isJudging: false, examining: nil, focusedRoom: nil,
                   accusationOpen: false, accusationCulprit: nil, revealBeat: nil)
    }

    func reply(_ text: String = "Something.", claims: [String] = ["x/truth"], broke: [String] = [],
               origin: ReplyOrigin = .scripted) -> SuspectReply {
        SuspectReply(text: text, claims: claims.map { ClaimID(rawValue: $0) },
                     brokeMemories: broke.map { MemoryID(rawValue: $0) }, origin: origin,
                     countsAgainstLimit: true, isPinnable: !claims.isEmpty)
    }

    /// One completed exchange.
    func exchange(_ state: inout GameState, _ suspect: SuspectID, _ move: PlayerMove, _ reply: SuspectReply) {
        _ = state.recordPlayerMove(move, to: suspect)
        state.recordReply(reply, from: suspect)
    }

    func present(_ evidence: EvidenceID) -> PlayerMove { .present(.evidence(evidence), title: "item", comment: nil) }

    func mood(_ snapshot: SceneSnapshot, _ suspect: SuspectID) -> Mood? { snapshot.suspects[suspect]?.mood }

    func verdict(_ outcome: Outcome) -> Verdict {
        Verdict(rules: RulesResult(outcome: outcome, satisfied: []), motive: .partial, means: .partial,
                opportunity: .partial, summary: "s", irrelevantItems: [], solutionNarrative: "n", origin: .scripted)
    }

    // MARK: Phases and focus (4.2)

    @Test func homeIsTheTitleShot() throws {
        let c = try caseFile()
        let s = SceneDirector.snapshot(from: input(.title, c))
        #expect(s.focus == .title)
        #expect(s.lighting == .title)
        #expect(s.suspects.values.allSatisfy { $0 == SuspectVisual() })
        #expect(s.evidence.count == 5)
        #expect(s.evidence.values.allSatisfy { $0 == .undiscovered })
        #expect(s.prize == .hidden)
    }

    @Test func homeWithNoCaseIsEmpty() {
        let input = SceneInput(phase: .title, caseFile: nil, state: nil, selectedSuspect: nil, answeringSuspect: nil,
                               isStreaming: false, talkPulse: 0, pendingMove: nil, isJudging: false, examining: nil,
                               focusedRoom: nil, accusationOpen: false, accusationCulprit: nil, revealBeat: nil)
        let s = SceneDirector.snapshot(from: input)
        #expect(s == SceneSnapshot())
    }

    @Test func briefingFliesIntoTheDomeRoom() throws {
        let c = try caseFile()
        let s = SceneDirector.snapshot(from: input(.briefing, c), layout: SceneBuilder.halleyLens(caseFile: c).layout)
        #expect(s.focus == .room(.domeRoom))
        #expect(SceneDirector.snapshot(from: input(.briefing, c)).focus == .overview)   // no layout: no room names
        #expect(s.lighting == .gala)
    }

    @Test func overviewAndRoom() throws {
        let c = try caseFile()
        var i = input(.investigation, c)
        #expect(SceneDirector.snapshot(from: i).focus == .overview)
        #expect(SceneDirector.snapshot(from: i).lighting == .gala)
        i.focusedRoom = .giftShop
        #expect(SceneDirector.snapshot(from: i).focus == .room(.giftShop))
    }

    @Test func selectedSuspectIsLitAndListening() throws {
        var i = input(.investigation, try caseFile())
        i.focusedRoom = .keyNook
        i.selectedSuspect = park
        let s = SceneDirector.snapshot(from: i)
        #expect(s.focus == .suspect(park))
        #expect(s.lighting == .interrogation(park))
        #expect(s.suspects[park]?.isSelected == true)
        #expect(s.suspects[park]?.activity == .listening)
        #expect(s.suspects[vance]?.isSelected == false)
        #expect(s.suspects[vance]?.activity == .idle)
    }

    @Test func thinkingThenTalkingWithPulse() throws {
        var i = input(.investigation, try caseFile())
        i.selectedSuspect = park
        i.answeringSuspect = park
        i.pendingMove = .question("Where were you?")
        #expect(SceneDirector.snapshot(from: i).suspects[park]?.activity == .thinking)
        i.isStreaming = true
        i.talkPulse = 4
        let s = SceneDirector.snapshot(from: i)
        #expect(s.suspects[park]?.activity == .talking)
        #expect(s.suspects[park]?.talkPulse == 4)
        #expect(s.presented == nil)
    }

    @Test func examiningPushesIntoTheProp() throws {
        let c = try caseFile()
        var state = GameState(caseFile: c)
        _ = state.collect(keyLog)
        var i = input(.investigation, c, state: state)
        i.selectedSuspect = nil
        i.examining = tillLog
        var s = SceneDirector.snapshot(from: i)
        #expect(s.focus == .evidence(tillLog))
        #expect(s.evidence[tillLog] == .examining)
        #expect(s.evidence[keyLog] == .collected)
        #expect(s.evidence[displayCase] == .undiscovered)
        // Examining something already taken still lifts it.
        i.examining = keyLog
        s = SceneDirector.snapshot(from: i)
        #expect(s.evidence[keyLog] == .examining)
        #expect(s.evidence[tillLog] == .undiscovered)
    }

    @Test func presentingPopsUpTheProp() throws {
        let c = try caseFile()
        var i = input(.investigation, c)
        i.selectedSuspect = park
        i.answeringSuspect = park
        i.pendingMove = present(keyLog)
        let first = SceneDirector.snapshot(from: i).presented
        #expect(first?.to == park)
        #expect(first?.evidence == keyLog)
        #expect(SceneDirector.snapshot(from: i).presented == first)          // stable across recomputes

        var state = GameState(caseFile: c)
        exchange(&state, park, present(keyLog), reply())
        i.state = state
        let second = SceneDirector.snapshot(from: i).presented
        #expect(second?.token != first?.token)                               // a new presentation

        i.pendingMove = .present(.claim(ClaimID(rawValue: "a/truth")), title: "statement", comment: nil)
        #expect(SceneDirector.snapshot(from: i).presented?.evidence == nil)  // statement: paper card
        i.answeringSuspect = nil
        i.pendingMove = nil
        #expect(SceneDirector.snapshot(from: i).presented == nil)
    }

    @Test func accusationShowsTheLineup() throws {
        var i = input(.investigation, try caseFile())
        i.selectedSuspect = park
        i.accusationOpen = true
        var s = SceneDirector.snapshot(from: i)
        #expect(s.focus == .lineup)
        #expect(s.lighting == .lineup)
        #expect(s.accused == nil)
        i.accusationCulprit = bell
        s = SceneDirector.snapshot(from: i)
        #expect(s.accused == bell)
        #expect(s.suspects[bell]?.isSelected == true)
        #expect(s.suspects[park]?.isSelected == false)
    }

    @Test func judgingDropsTheHouseLights() throws {
        var i = input(.investigation, try caseFile())
        i.isJudging = true
        i.accusationCulprit = vance
        var s = SceneDirector.snapshot(from: i)
        #expect(s.focus == .lineup)
        #expect(s.lighting == .judging)
        #expect(s.accused == vance)
        // A statement comparison: lights down, focus unchanged.
        i.accusationCulprit = nil
        i.selectedSuspect = park
        s = SceneDirector.snapshot(from: i)
        #expect(s.focus == .suspect(park))
        #expect(s.lighting == .judging)
    }

    // MARK: Moods (1.6)

    @Test func calmByDefault() throws {
        let s = SceneDirector.snapshot(from: input(.investigation, try caseFile()))
        #expect([vance, park, bell].allSatisfy { mood(s, $0) == .calm })
    }

    @Test func nervousOnlyWhenHoldingAnUnpresentedBreaker() throws {
        #expect(input(.investigation, try caseFile()).tellsEnabled)
        let c = try caseFile()
        var state = GameState(caseFile: c)
        _ = state.collect(displayCase)                // breaks nothing
        var s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect([vance, park, bell].allSatisfy { mood(s, $0) == .calm })

        _ = state.collect(keyLog)                     // unlocks Park's withheld keys story
        s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, park) == .nervous)
        #expect(mood(s, vance) == .calm)
        #expect(mood(s, bell) == .calm)

        _ = state.collect(tillLog)                    // breaks Vance's whereabouts and gift shop stories
        s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, vance) == .nervous)
    }

    @Test func notNervousOnceShownToThem() throws {
        let c = try caseFile()
        var state = GameState(caseFile: c)
        _ = state.collect(keyLog)
        // Shown, but (artificially) no break: the tell is spent; it was a visible no-effect present.
        exchange(&state, park, present(keyLog), reply(claims: ["park-keys/deflection"]))
        let s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, park) == .evasive)
    }

    @Test func notNervousWhileBeingShown() throws {
        let c = try caseFile()
        var state = GameState(caseFile: c)
        _ = state.collect(keyLog)
        var i = input(.investigation, c, state: state)
        i.answeringSuspect = park
        i.pendingMove = present(keyLog)
        #expect(mood(SceneDirector.snapshot(from: i), park) == .calm)
    }

    @Test func notNervousOnceBroken() throws {
        let c = try caseFile()
        var state = GameState(caseFile: c)
        _ = state.collect(keyLog)
        exchange(&state, park, .question("Keys?"), reply(claims: ["park-keys/admission"], broke: ["park-keys"]))
        exchange(&state, park, .question("Anything else?"), reply(claims: ["park-toast/truth"]))
        let s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, park) == .calm)
        #expect(s.suspects[park]?.isSubdued == true)
    }

    @Test func aPinnedStatementCanBeTheTell() throws {
        let c = try caseFile()
        var state = GameState(caseFile: c)
        exchange(&state, park, .question("The gift shop?"), reply(claims: ["park-gift-shop/truth"]))
        let message = try #require(state.transcripts[park]?.last)
        _ = state.pin(messageID: message.id)
        let s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, vance) == .nervous)           // Park's account breaks Vance's gift shop story
        #expect(mood(s, park) == .calm)
    }

    @Test func tellIsOffWithoutTheBreaker() throws {
        let c = try caseFile()
        var state = GameState(caseFile: c)
        _ = state.collect(coatTicket)
        let s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, bell) == .nervous)
        #expect(mood(s, park) == .calm)
        #expect(mood(s, vance) == .calm)
    }

    @Test func aCoverStoryAloneLeavesThemCalm() throws {
        let c = try caseFile()
        var state = GameState(caseFile: c)
        exchange(&state, vance, .question("Where were you?"), reply(claims: ["vance-whereabouts/cover"]))
        exchange(&state, park, .question("Keys?"), reply(claims: ["park-keys/deflection"]))
        let s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, vance) == .calm)
        #expect(mood(s, park) == .calm)
    }

    @Test func visibleDodgesAreEvasive() throws {
        let c = try caseFile()
        let deflect = try #require(c.suspects.first { $0.id == bell }).fallbackLines.deflect

        var state = GameState(caseFile: c)
        exchange(&state, vance, .question("?"), reply(claims: ["vance-toast/truth"], origin: .fallback(.guardrail)))
        exchange(&state, park, .question("?"), reply(claims: []))
        exchange(&state, bell, .question("?"), reply(deflect, claims: ["bell-toast/truth"]))
        var s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, vance) == .evasive)           // fallback
        #expect(mood(s, park) == .evasive)            // nothing said
        #expect(mood(s, bell) == .evasive)            // deflect line

        _ = state.collect(displayCase)
        exchange(&state, vance, present(displayCase), reply(claims: ["vance-lens/truth"]))
        exchange(&state, park, .question("Toast?"), reply(claims: ["park-toast/truth"]))
        s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, vance) == .evasive)           // presented, no effect
        #expect(mood(s, park) == .calm)               // a real answer clears it

        // A new exchange in flight clears the dodge.
        var i = input(.investigation, c, state: state)
        i.answeringSuspect = vance
        i.pendingMove = .question("Again?")
        #expect(mood(SceneDirector.snapshot(from: i), vance) == .calm)
    }

    @Test func caughtHoldsUntilTheNextExchange() throws {
        let c = try caseFile()
        var state = GameState(caseFile: c)
        _ = state.collect(keyLog)
        exchange(&state, park, present(keyLog), reply(claims: ["park-keys/admission"], broke: ["park-keys"]))
        var i = input(.investigation, c, state: state)
        var s = SceneDirector.snapshot(from: i)
        #expect(mood(s, park) == .caught)
        #expect(s.suspects[park]?.isSubdued == true)
        i.selectedSuspect = park
        #expect(mood(SceneDirector.snapshot(from: i), park) == .caught)   // selection alone keeps it

        i.answeringSuspect = park
        i.pendingMove = .question("And then?")
        s = SceneDirector.snapshot(from: i)
        #expect(mood(s, park) == .calm)
        #expect(s.suspects[park]?.isSubdued == true)
        #expect(s.suspects[park]?.activity == .thinking)
    }

    @Test func caughtBeatsTheTell() throws {
        let c = try caseFile()
        var state = GameState(caseFile: c)
        _ = state.collect(tillLog)
        exchange(&state, vance, present(tillLog), reply(claims: ["vance-gift-shop/admission"], broke: ["vance-gift-shop"]))
        // vance-whereabouts is also broken by the till log and was not broken yet, but the till log was shown.
        let s = SceneDirector.snapshot(from: input(.investigation, c, state: state))
        #expect(mood(s, vance) == .caught)
    }

    // MARK: Reveal (1.3)

    func revealInput(_ c: CaseFile, outcome: Outcome, accused: SuspectID, beat: RevealBeat?) -> SceneInput {
        var state = GameState(caseFile: c)
        state.close(with: verdict(outcome))
        var i = input(.verdict, c, state: state)
        i.accusationCulprit = accused
        i.revealBeat = beat
        return i
    }

    @Test(arguments: [Outcome.solved, .rightCulpritWeakCase, .wrongCulprit])
    func revealBeats(outcome: Outcome) throws {
        let c = try caseFile()
        let culprit = c.solution.culprit
        let accused = outcome == .wrongCulprit ? bell : culprit
        let lens: [RevealBeat: PrizeLocation] = [.accused: .hidden, .hidingPlace: .hidden,
                                                 .prizeFound: .risingFromHide, .restored: .onDisplay]
        for beat in RevealBeat.allCases {
            let s = SceneDirector.snapshot(from: revealInput(c, outcome: outcome, accused: accused, beat: beat))
            #expect(s.focus == .reveal(beat))
            #expect(s.lighting == .reveal(outcome))
            #expect(s.accused == accused)
            #expect(s.prize == lens[beat])
            #expect(s.culprit == (beat == .restored ? culprit : nil))
            switch beat {
            case .accused:
                #expect(mood(s, accused) == (outcome == .solved ? .caught : .evasive))
                #expect(s.suspects[accused]?.isSelected == true)
            case .hidingPlace, .prizeFound:
                #expect(mood(s, accused) == (outcome == .solved ? .caught : .evasive))
                #expect(s.suspects[accused]?.isSelected == false)
            case .restored:
                #expect(mood(s, culprit) == .caught)
                #expect(s.suspects[culprit]?.isSelected == true)
                if outcome == .wrongCulprit {
                    #expect(mood(s, accused) == .evasive)
                    #expect(s.suspects[accused]?.isSelected == false)
                } else {
                    #expect(s.suspects[culprit]?.isSubdued == true)
                }
            }
            let others = c.suspects.map(\.id).filter { $0 != accused && $0 != (beat == .restored ? culprit : accused) }
            #expect(others.allSatisfy { mood(s, $0) == .calm })
        }
    }

    @Test func revealWithoutABeatShowsTheEnd() throws {
        let c = try caseFile()
        let s = SceneDirector.snapshot(from: revealInput(c, outcome: .solved, accused: vance, beat: nil))
        #expect(s.focus == .reveal(.restored))
        #expect(s.prize == .onDisplay)
    }

    @Test func revealKeepsTakenEvidenceTagged() throws {
        let c = try caseFile()
        var i = revealInput(c, outcome: .solved, accused: vance, beat: .hidingPlace)
        _ = i.state?.collect(tillLog)
        i.examining = tillLog                          // stale close-up is ignored after the verdict
        let s = SceneDirector.snapshot(from: i)
        #expect(s.evidence[tillLog] == .collected)
    }
}
