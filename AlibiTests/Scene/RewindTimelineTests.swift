import Foundation
import Testing
@testable import Alibi

@Suite("Rewind timeline")
struct RewindTimelineTests {
    let vance = SuspectID(rawValue: "vance"), park = SuspectID(rawValue: "park"), bell = SuspectID(rawValue: "bell")

    func timeline() throws -> RewindTimeline {
        try #require(RewindScript.timeline(for: EngineFixtures.shippedHalley()))
    }

    func m(_ s: String) -> MemoryID { MemoryID(rawValue: s) }

    // MARK: Authoring against the case

    @Test func everyBeatNamesRealMemoriesEvidenceAndFacts() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        let memories = Dictionary(uniqueKeysWithValues: caseFile.suspects.flatMap(\.memories).map { ($0.id, $0) })
        let evidence = Set(caseFile.evidence.map(\.id))
        let facts = Dictionary(uniqueKeysWithValues: caseFile.facts.map { ($0.id, $0) })
        for segment in RewindScript.halleyLens {
            #expect(segment.start < segment.end, "\(segment)")
            switch segment.source {
            case .briefing: break
            case .statement(let id):
                let memory = try #require(memories[id], "unknown memory \(id.rawValue)")
                if case .withhold = memory.policy { Issue.record("a deflection places no one: \(id.rawValue)") }
            case .confession(let id):
                let memory = try #require(memories[id], "unknown memory \(id.rawValue)")
                if case .truthful = memory.policy { Issue.record("a truthful memory has no admission: \(id.rawValue)") }
            case .record(let id):
                #expect(evidence.contains(id), "unknown evidence \(id.rawValue)")
            }
            if let factID = segment.fact {
                let fact = try #require(facts[factID], "unknown fact \(factID.rawValue)")
                let minute = try #require(fact.minute)
                #expect(segment.covers(minute), "\(factID.rawValue) at \(minute) is outside \(segment.start)..<\(segment.end)")
                let place = try #require(fact.place)
                #expect(RoomID.rewindRoom(forPlace: place) == segment.room, "\(factID.rawValue) is in \(place)")
            }
        }
    }

    @Test func confirmedBeatsAgreeWithTheCaseFacts() throws {
        // Anything shown solid must be true: each confirmed beat with a fact sits in that fact's room.
        let caseFile = try EngineFixtures.shippedHalley()
        let facts = Dictionary(uniqueKeysWithValues: caseFile.facts.map { ($0.id, $0) })
        for segment in RewindScript.halleyLens where segment.source.layer == .confirmed {
            guard let fact = segment.fact.flatMap({ facts[$0] }), let place = fact.place else { continue }
            #expect(RoomID.rewindRoom(forPlace: place) == segment.room)
        }
    }

    @Test func onlyTheAuthoredCaseHasATimeline() throws {
        var other = try EngineFixtures.shippedHalley()
        other.id = "another-case"
        #expect(RewindScript.timeline(for: other) == nil)
    }

    // MARK: Knowledge

    @Test func knowledgeReadsServedClaimsBrokenMemoriesAndEvidence() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        var state = GameState(caseFile: caseFile)
        _ = state.recordPlayerMove(.question("Where were you?"), to: vance)
        state.recordReply(SuspectReply(text: "The gift shop.", claims: [ClaimID(rawValue: "vance-whereabouts/cover")],
                                       brokeMemories: [], origin: .scripted, countsAgainstLimit: true, isPinnable: true),
                          from: vance)
        state.recordReply(SuspectReply(text: "Fine.", claims: [ClaimID(rawValue: "bell-stairs/admission")],
                                       brokeMemories: [m("bell-whereabouts")], origin: .scripted,
                                       countsAgainstLimit: true, isPinnable: true), from: bell)
        _ = state.collect(EvidenceID(rawValue: "key-log"))
        let k = RewindKnowledge(state: state)
        #expect(k.statements == [m("vance-whereabouts")])
        #expect(k.confessions == [m("bell-stairs"), m("bell-whereabouts")])
        #expect(k.records == [EvidenceID(rawValue: "key-log")])
        #expect(RewindKnowledge(state: nil) == RewindKnowledge())
    }

    @Test func splitsClaimIDs() {
        #expect(RewindKnowledge.split(ClaimID(rawValue: "park-keys/admission"))! == (m("park-keys"), .admission))
        #expect(RewindKnowledge.split(ClaimID(rawValue: "nonsense")) == nil)
        #expect(RewindKnowledge.split(ClaimID(rawValue: "x/bogus")) == nil)
    }

    // MARK: Frames

    @Test func beforeAnythingIsSaidOnlyTheBriefingPlacesAnyone() throws {
        let t = try timeline()
        let early = t.frame(at: 30, knowing: RewindKnowledge())
        for id in [vance, park, bell] {
            #expect(early.figures[id]?.status == .confirmed)
            #expect(early.figures[id]?.solidRoom == .reception)
        }
        let late = t.frame(at: 100, knowing: RewindKnowledge())
        for id in [vance, park, bell] { #expect(late.figures[id]?.status == .unaccounted) }
    }

    @Test func aCoverStoryIsAGhostUntilItBreaks() throws {
        let t = try timeline()
        var k = RewindKnowledge(statements: [m("vance-whereabouts")])
        var f = try #require(t.frame(at: 98, knowing: k).figures[vance])
        #expect(f.status == .claimed)
        #expect(f.ghostRoom == .giftShop)
        #expect(f.solidRoom == nil)

        k.confessions.insert(m("vance-whereabouts"))
        f = try #require(t.frame(at: 98, knowing: k).figures[vance])
        #expect(f.status == .contradicted)
        #expect(f.ghostRoom == .giftShop)
        #expect(f.solidRoom == .domeRoom)
    }

    @Test func aTruthfulAccountLooksLikeAnyOtherClaim() throws {
        // Nothing about a claim's kind leaks: Theo's true round is a ghost, just like a lie.
        let t = try timeline()
        let k = RewindKnowledge(statements: [m("park-whereabouts"), m("vance-whereabouts")])
        let frame = t.frame(at: 100, knowing: k)
        #expect(frame.figures[park]?.status == .claimed)
        #expect(frame.figures[vance]?.status == .claimed)
    }

    @Test func theMostSpecificBeatWins() throws {
        let t = try timeline()
        let k = RewindKnowledge(confessions: [m("vance-whereabouts"), m("vance-keys")])
        #expect(t.frame(at: 93, knowing: k).figures[vance]?.solidRoom == .domeRoom)
        #expect(t.frame(at: 95, knowing: k).figures[vance]?.solidRoom == .keyNook)
        #expect(t.frame(at: 98, knowing: k).figures[vance]?.solidRoom == .domeRoom)
    }

    @Test func aClaimBorneOutShowsNoGhost() throws {
        let t = try timeline()
        let k = RewindKnowledge(statements: [m("bell-whereabouts")], records: [EvidenceID(rawValue: "coat-ticket")])
        let f = try #require(t.frame(at: 108, knowing: k).figures[bell])
        #expect(f.status == .confirmed)
        #expect(f.ghostRoom == nil)
        #expect(f.solidRoom == .reception)
    }

    @Test func aDocumentCanContradictAClaim() throws {
        let t = try timeline()
        let k = RewindKnowledge(statements: [m("park-whereabouts")], records: [EvidenceID(rawValue: "key-log")])
        let f = try #require(t.frame(at: 95, knowing: k).figures[park])
        #expect(f.status == .contradicted)
        #expect(f.solidRoom == .keyNook)
        #expect(f.ghostRoom == .reception)
    }

    @Test func minutesAreClampedAndSlotsAreDistinct() throws {
        let t = try timeline()
        #expect(t.frame(at: -20, knowing: RewindKnowledge()).minute == 0)
        #expect(t.frame(at: 999, knowing: RewindKnowledge()).minute == 180)
        let slots = t.frame(at: 0, knowing: RewindKnowledge()).figures.values.map(\.slot)
        #expect(Set(slots).count == 3)
    }

    @Test func marksAndContradictionMinutesFollowKnowledge() throws {
        let t = try timeline()
        #expect(t.contradictionMinutes(knowing: RewindKnowledge()).isEmpty)
        #expect(t.marks(knowing: RewindKnowledge()).isEmpty)

        let k = RewindKnowledge(statements: [m("bell-whereabouts")],
                                confessions: [m("bell-whereabouts"), m("bell-stairs")])
        #expect(t.contradictionMinutes(knowing: k) == [109])
        let marks = t.marks(knowing: k)
        #expect(marks.map(\.minute) == [92, 109, 114])
        #expect(marks.first { $0.minute == 109 }?.isContradiction == true)
        #expect(marks.first { $0.minute == 92 }?.isContradiction == false)
    }

    @Test func clockReadsAsEveningTime() {
        #expect(RewindTimeline.clock(0) == "7:00 pm")
        #expect(RewindTimeline.clock(98) == "8:38 pm")
        #expect(RewindTimeline.clock(180) == "10:00 pm")
    }

    // MARK: Spots

    @Test func spotsSitOnTheFloorInsideEachRoom() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        let layout = SceneBuilder.halleyLens(caseFile: caseFile).layout
        for room in RoomID.halleyLens {
            var seen: [SIMD3<Float>] = []
            for slot in 0..<3 {
                let p = try #require(RewindSpots.floor(in: room, slot: slot, layout: layout))
                let box = try #require(layout.rooms[room])
                #expect(abs(p.y - (box.center.y - box.size.y / 2)) < 0.001)
                #expect(abs(p.x - box.center.x) < box.size.x / 2)
                #expect(abs(p.z - box.center.z) < box.size.z / 2)
                #expect(!seen.contains(p))
                seen.append(p)
            }
        }
    }

    // MARK: Through the real game

    @Test @MainActor func theReferencePlaythroughRevealsTheLies() async throws {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                              repository: CaseRepository(), revealBeatDuration: .zero)
        try await ShellAutoplay.run(store, through: .breakBell)
        let frame = try #require(RewindFeature.frame(caseFile: store.caseFile, state: store.state, minute: 98))
        #expect(frame.figures[vance]?.status == .contradicted)
        #expect(frame.figures[vance]?.solidRoom == .domeRoom)
        #expect(frame.figures[vance]?.ghostRoom == .giftShop)
    }

    @Test @MainActor func scrubberClampsAndJumpsToTheNextLie() {
        let model = RewindModel()
        model.open(at: 500)
        #expect(model.isOpen)
        #expect(model.wholeMinute == 180)
        model.open(at: -3)
        #expect(model.wholeMinute == 0)
        model.jump(toNextOf: [98, 109])
        #expect(model.wholeMinute == 98)
        model.jump(toNextOf: [98, 109])
        #expect(model.wholeMinute == 109)
        model.jump(toNextOf: [98, 109])
        #expect(model.wholeMinute == 98)
        model.close()
        #expect(!model.isOpen)
        #expect(!model.isPlaying)
    }
}
