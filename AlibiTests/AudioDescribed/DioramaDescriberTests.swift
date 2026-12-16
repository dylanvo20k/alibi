// AlibiTests/AudioDescribed/DioramaDescriberTests.swift
// The accessible diorama: elements, spatial words, projection, narration facts, the guard and the cues.
import Foundation
import Testing
import simd
@testable import Alibi

@Suite("Audio-described diorama")
struct DioramaDescriberTests {
    let vance = SuspectID(rawValue: "vance")
    let park = SuspectID(rawValue: "park")
    let bell = SuspectID(rawValue: "bell")
    let keyLog = EvidenceID(rawValue: "key-log")
    let coatTicket = EvidenceID(rawValue: "coat-ticket")
    let saleMemo = EvidenceID(rawValue: "sale-memo")

    func scene(_ phase: SceneInput.Phase = .investigation,
               _ edit: (inout SceneSnapshot) -> Void = { _ in }) throws -> DioramaScene {
        let caseFile = try EngineFixtures.shippedHalley()
        let layout = SceneBuilder.halleyLens(caseFile: caseFile).layout
        var snapshot = SceneSnapshot()
        snapshot.focus = phase == .home ? .title : .overview
        snapshot.lighting = .gala
        for s in caseFile.suspects { snapshot.suspects[s.id] = SuspectVisual() }
        for e in caseFile.evidence { snapshot.evidence[e.id] = .undiscovered }
        edit(&snapshot)
        return DioramaScene(phase: phase, layout: layout, snapshot: snapshot,
                            people: caseFile.suspects.map { .init(id: $0.id, name: $0.name, role: $0.role) },
                            items: caseFile.evidence.map { .init(id: $0.id, title: $0.title) },
                            interviewing: nil)
    }

    // MARK: Flag

    @Test func featureIsOnByDefaultAndCanBeTurnedOff() {
        #expect(AudioDescribedFeature.isEnabled([]))
        #expect(AudioDescribedFeature.isEnabled(["-AlibiFeatureaudiodescribed", "YES"]))
        #expect(!AudioDescribedFeature.isEnabled(["-AlibiFeatureaudiodescribed", "NO"]))
        #expect(!AudioDescribedFeature.isEnabled(["-AlibiFeatureaudiodescribed", "false"]))
        #expect(AudioDescribedFeature.isEnabled(["-AlibiFeatureaudiodescribed"]))
    }

    // MARK: Elements

    @Test func everyRoomFigureAndPropHasAnElementInReadingOrder() throws {
        let s = try scene()
        let elements = DioramaDescriber.elements(for: s)
        #expect(elements.filter { $0.kind == .room }.count == RoomID.allCases.count)
        #expect(elements.filter { $0.kind == .figure }.count == s.people.count)
        #expect(elements.filter { $0.kind == .evidence }.count == s.items.count)
        #expect(Set(elements.map(\.id)).count == elements.count)
        // Upper floor first, left to right; every figure and prop follows its own room.
        let rooms = elements.filter { $0.kind == .room }.compactMap(\.room)
        #expect(rooms == RoomID.readingOrder)
        var current: RoomID?
        for e in elements {
            if e.kind == .room { current = e.room } else { #expect(e.room == current) }
        }
    }

    @Test func titleShotIsOneBuildingElement() throws {
        let elements = DioramaDescriber.elements(for: try scene(.home))
        #expect(elements.count == 1)
        #expect(elements[0].kind == .building)
        #expect(!elements[0].isActionable)
    }

    @Test func figureSaysWhereTheyStandAndWhatTheyAreDoing() throws {
        let s = try scene { $0.suspects[SuspectID(rawValue: "park")]?.mood = .nervous }
        let park = try #require(DioramaDescriber.figureElement(park, s))
        #expect(park.label == "Theo Park, night caretaker")
        #expect(park.value.contains("In the Key Nook"))
        #expect(park.value.contains("key cabinet log"))
        #expect(park.value.contains("Fidgeting"))
        #expect(park.hint == "Turns to them to ask questions.")
        #expect(park.isActionable)
    }

    @Test func descriptionsNeverJudge() throws {
        let s = try scene { snapshot in
            for id in snapshot.suspects.keys { snapshot.suspects[id]?.mood = .caught }
        }
        for e in DioramaDescriber.elements(for: s) {
            let text = (e.label + " " + e.value).lowercased()
            for word in ["guilty", "lying", "culprit", "thief"] { #expect(!text.contains(word), "\(e.id): \(word)") }
        }
    }

    @Test func lineupHintNamesTheAccusation() throws {
        let s = try scene { $0.focus = .lineup; $0.lighting = .lineup; $0.accused = SuspectID(rawValue: "bell") }
        let bell = try #require(DioramaDescriber.figureElement(bell, s))
        #expect(bell.hint == "Names them in your accusation.")
        #expect(bell.value.contains("your accused"))
        // Rooms and props cannot be entered from the lineup.
        let room = DioramaDescriber.roomElement(.reception, s)
        #expect(!room.isActionable)
    }

    @Test func evidenceStatesReadDifferently() throws {
        let s = try scene {
            $0.evidence[EvidenceID(rawValue: "key-log")] = .collected
            $0.evidence[EvidenceID(rawValue: "coat-ticket")] = .examining
        }
        let log = try #require(DioramaDescriber.evidenceElement(keyLog, s))
        let ticket = try #require(DioramaDescriber.evidenceElement(coatTicket, s))
        let memo = try #require(DioramaDescriber.evidenceElement(saleMemo, s))
        #expect(log.value.contains("in your notebook"))
        #expect(ticket.value.contains("close look"))
        #expect(!ticket.isActionable)
        #expect(memo.value.contains("not examined yet"))
        #expect(memo.value.contains("In the Archive"))
    }

    @Test func roomsKnowTheirNeighbours() throws {
        let layout = try scene().layout
        #expect(DioramaSpatial.roomPlacement(.archive, layout: layout) == "upper floor, on the left")
        #expect(DioramaSpatial.roomPlacement(.reception, layout: layout) == "ground floor, in the middle")
        let dome = DioramaSpatial.neighbours(of: .domeRoom, layout: layout)
        #expect(dome.contains("next to the Archive on the left"))
        #expect(dome.contains("next to the East Stairs on the right"))
        #expect(dome.contains("above the Reception Hall"))
    }

    // MARK: Spatial words

    @Test func spotsAndPaces() {
        let room = SceneLayout.Box(center: [0, 1.5, 0], size: [4, 3, 4])
        #expect(DioramaSpatial.spot(of: [-1.5, 0, -1.5], in: room) == "at the back on the left")
        #expect(DioramaSpatial.spot(of: [0, 0, 1.5], in: room) == "near the front, in the middle")
        #expect(DioramaSpatial.spot(of: [0, 0, 0], in: room) == "in the middle of the room")
        #expect(DioramaSpatial.paces(from: [0, 0, 0], to: [1.5, 2, 0]) == 2)
        #expect(DioramaSpatial.paces(from: [0, 0, 0], to: [0.1, 0, 0]) == 1)
        #expect(DioramaSpatial.screenRegion(ndc: [-0.8, 0.8]) == "top left")
        #expect(DioramaSpatial.screenRegion(ndc: [0, 0]) == "centre")
        #expect(DioramaSpatial.screenRegion(ndc: [0.9, -0.1]) == "right")
    }

    @Test func lowercasedFirstKeepsNamesAndAcronyms() {
        #expect("Board sale memo".lowercasedFirst == "board sale memo")
        #expect("Dr. Vance".lowercasedFirst == "Dr. Vance")
        #expect("TV".lowercasedFirst == "TV")
    }

    // MARK: Projection

    @Test func projectedFramesSitInsideTheVisiblePartOfTheView() throws {
        let s = try scene()
        let size = SIMD2<Float>(440, 956)
        let covered = ShotPlanner.Covered(top: 0.1, bottom: 0.3)
        let shot = DioramaProjection.shot(for: s.snapshot, layout: s.layout, aspect: size.x / size.y, covered: covered)
        let visibleBottom = size.y * (1 - 0.3)
        for e in DioramaDescriber.elements(for: s) {
            let p = try #require(DioramaProjection.placement(of: e.box, shot: shot, viewSize: size, covered: covered))
            #expect(p.onScreen, "\(e.id) should be in the overview shot")
            #expect(p.width >= DioramaProjection.minimumSide - 0.01)
            #expect(p.height >= DioramaProjection.minimumSide - 0.01)
            #expect(p.minY >= size.y * 0.1 - 0.5 && p.maxY <= visibleBottom + 0.5, "\(e.id) \(p)")
        }
        // Upper-floor rooms appear above ground-floor ones; left rooms left of right ones.
        let archive = try #require(DioramaProjection.placement(of: s.layout.rooms[.archive]!, shot: shot, viewSize: size, covered: covered))
        let nook = try #require(DioramaProjection.placement(of: s.layout.rooms[.keyNook]!, shot: shot, viewSize: size, covered: covered))
        #expect(archive.midY < nook.midY)
        #expect(archive.midX < nook.midX)
    }

    @Test func outOfShotThingsArePinnedToTheEdge() throws {
        let s = try scene { $0.focus = .room(.archive) }
        let size = SIMD2<Float>(440, 956)
        let shot = DioramaProjection.shot(for: s.snapshot, layout: s.layout, aspect: size.x / size.y, covered: .init())
        let nook = try #require(DioramaProjection.placement(of: s.layout.rooms[.keyNook]!, shot: shot, viewSize: size, covered: .init()))
        #expect(!nook.onScreen)
        #expect(nook.minX >= -0.5 && nook.maxX <= size.x + 0.5)
        let archive = try #require(DioramaProjection.placement(of: s.layout.rooms[.archive]!, shot: shot, viewSize: size, covered: .init()))
        #expect(archive.onScreen)
    }

    // MARK: Narration

    @Test func factsFollowTheShot() throws {
        let overview = SceneNarrationFactsBuilder.facts(for: try scene())
        #expect(overview.roomOrder.count == 6)
        #expect(overview.figures.count == 3)
        let room = SceneNarrationFactsBuilder.facts(for: try scene { $0.focus = .room(.keyNook) })
        #expect(room.roomOrder == ["Key Nook"])
        #expect(room.figures.map(\.name) == ["Theo Park"])
        #expect(room.props.map(\.title) == ["Key cabinet log"])
        let title = SceneNarrationFactsBuilder.facts(for: try scene(.home))
        #expect(title.figures.isEmpty && title.props.isEmpty)
    }

    @Test func factsCarryNoCaseSecrets() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        let facts = SceneNarrationFactsBuilder.facts(for: try scene())
        let text = facts.factLines.joined(separator: "\n")
        for suspect in caseFile.suspects {
            for memory in suspect.memories {
                switch memory.policy {
                case .truthful(let t): #expect(!text.contains(t))
                case .lie(let cover, let admission, _), .withhold(let cover, let admission, _):
                    #expect(!text.contains(cover)); #expect(!text.contains(admission))
                }
            }
        }
        #expect(!text.contains(caseFile.solution.narrative))
        #expect(!text.contains(caseFile.solution.motive))
        for e in caseFile.evidence { #expect(!text.contains(e.detail)) }
    }

    @Test func scriptedNarrationIsDeterministicAndPassesItsOwnGuard() async throws {
        for edit: (inout SceneSnapshot) -> Void in [
            { _ in },
            { $0.focus = .room(.reception) },
            { $0.focus = .suspect(SuspectID(rawValue: "vance")); $0.lighting = .interrogation(SuspectID(rawValue: "vance")) },
            { $0.focus = .evidence(EvidenceID(rawValue: "key-log")); $0.evidence[EvidenceID(rawValue: "key-log")] = .examining },
        ] {
            let facts = SceneNarrationFactsBuilder.facts(for: try scene(.investigation, edit))
            let a = await ScriptedSceneNarrator().narrate(facts)
            let b = ScriptedSceneNarrator().narration(facts)
            #expect(a == b)
            #expect(a.origin == .scripted)
            #expect(a.text.hasPrefix("We see "))
            #expect(NarrationGuard.accepts(a.text, for: facts), "\(a.text)")
        }
    }

    @Test func closeUpsSkipTheRoomAndWideShotsSummariseTheGlints() throws {
        let vanceShot = SceneNarrationFactsBuilder.facts(for: try scene {
            $0.focus = .suspect(SuspectID(rawValue: "vance")); $0.lighting = .interrogation(SuspectID(rawValue: "vance"))
        })
        #expect(vanceShot.isCloseUp)
        let closeUp = ScriptedSceneNarrator().narration(vanceShot).text
        #expect(!closeUp.contains("telescope"))
        #expect(closeUp.contains("Dr. Imogen Vance, the curator of Pinecrest Observatory"))
        let room = ScriptedSceneNarrator().narration(SceneNarrationFactsBuilder.facts(for: try scene { $0.focus = .room(.domeRoom) })).text
        #expect(room.contains("telescope"))
        let wide = ScriptedSceneNarrator().narration(SceneNarrationFactsBuilder.facts(for: try scene())).text
        #expect(wide.contains("Something glints in the"))
        #expect(wide.contains("Evidence found: 0 of 5."))
    }

    @Test func guardRejectsJudgementsAbsentPeopleAndMarkup() throws {
        let facts = SceneNarrationFactsBuilder.facts(for: try scene { $0.focus = .room(.keyNook) })
        let ok = "In the Key Nook, Theo Park fidgets near the front while a log glints on the cabinet behind him."
        #expect(NarrationGuard.accepts(ok, for: facts))
        #expect(!NarrationGuard.accepts("Theo Park looks guilty as he fidgets by the cabinet in the nook.", for: facts))
        #expect(!NarrationGuard.accepts("Theo Park fidgets while Marcus Bell watches from the doorway nearby.", for: facts))
        #expect(!NarrationGuard.accepts("Dr. Vance is nowhere to be seen, and Theo Park waits by the stairs.", for: facts))
        #expect(!NarrationGuard.accepts("**Key Nook**: Theo Park fidgets by the cabinet near the stairs.", for: facts))
        #expect(!NarrationGuard.accepts("Short.", for: facts))
        #expect(!NarrationGuard.accepts(String(repeating: "Theo Park fidgets. ", count: 60), for: facts))
        // Word boundaries: "parking" is not "Park" and "belly" is not "Bell".
        #expect(NarrationGuard.containsWord("bell", in: "a bell rings") && !NarrationGuard.containsWord("bell", in: "a belly laugh"))
    }

    @Test func promptListsEveryFactAndNothingElse() throws {
        let facts = SceneNarrationFactsBuilder.facts(for: try scene { $0.focus = .room(.archive) })
        let prompt = SceneNarrationPrompt.prompt(for: facts)
        for line in facts.factLines { #expect(prompt.contains(line)) }
        #expect(prompt.hasPrefix("Facts:"))
        #expect(SceneNarrationPrompt.instructions.contains("Never judge anyone"))
    }

    @Test func cuesAnnounceShotMoodAndTags() throws {
        let before = SceneNarrationFactsBuilder.facts(for: try scene())
        let after = SceneNarrationFactsBuilder.facts(for: try scene {
            $0.suspects[SuspectID(rawValue: "bell")]?.mood = .evasive
            $0.evidence[EvidenceID(rawValue: "coat-ticket")] = .collected
        })
        let cues = SceneChangeCues.cues(from: before, to: after)
        #expect(cues.contains("Marcus Bell: looking away, arms folded."))
        #expect(cues.contains("Coat-check ticket tagged."))
        #expect(SceneChangeCues.cues(from: nil, to: after).isEmpty)
        #expect(SceneChangeCues.cues(from: after, to: after).isEmpty)
        let moved = SceneNarrationFactsBuilder.facts(for: try scene { $0.focus = .room(.giftShop) })
        #expect(SceneChangeCues.cues(from: before, to: moved).first?.hasPrefix("Now showing the Gift Shop") == true)
        // Talking and listening alone are not announced: only the mood.
        let talking = SceneNarrationFactsBuilder.facts(for: try scene { $0.suspects[SuspectID(rawValue: "vance")]?.activity = .talking })
        #expect(SceneChangeCues.cues(from: before, to: talking).isEmpty)
    }

    @Test func revealNarratesTheLensAndOnlyThenTheCulprit() throws {
        let accused = SceneNarrationFactsBuilder.facts(for: try scene(.verdict) {
            $0.focus = .reveal(.accused); $0.accused = SuspectID(rawValue: "bell"); $0.lighting = .reveal(.wrongCulprit)
        })
        #expect(accused.happening?.contains("Marcus Bell stands in the hard spotlight") == true)
        let found = SceneNarrationFactsBuilder.facts(for: try scene(.verdict) { $0.focus = .reveal(.lensFound) })
        #expect(found.happening?.contains("Halley Lens rises") == true)
        #expect(found.roomOrder == ["Archive"])
    }
}
