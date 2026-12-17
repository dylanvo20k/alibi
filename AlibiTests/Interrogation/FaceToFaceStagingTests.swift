// AlibiTests/Interrogation/FaceToFaceStagingTests.swift
// SF2 Face to Face on the diorama: the director's stage-by-stage visuals, and the geometry of a visit over
// every bundled diorama (guest spots clear and on the floor, routes that never pass through a wall, a slab
// or another figure). And the visitor's aside under the claim guard. Owned by INT.
import Foundation
import Testing
import simd
@testable import Alibi

private func input(_ caseFile: CaseFile, stage: FaceToFaceStage?, host: SuspectID = F2F.bell,
                   visitor: SuspectID = F2F.park, phase: SceneInput.Phase = .investigation,
                   accusationOpen: Bool = false, asideWords: Int = 0, state: GameState? = nil) -> SceneInput {
    var input = SceneInput(phase: phase, caseFile: caseFile, state: state ?? GameState(caseFile: caseFile),
                           selectedSuspect: host, answeringSuspect: nil, isStreaming: false, talkPulse: 0,
                           pendingMove: nil, isJudging: false, examining: nil, focusedRoom: nil,
                           accusationOpen: accusationOpen, accusationCulprit: nil, revealBeat: nil)
    input.features.faceToFace = FaceToFaceSceneInput(host: host, visitor: visitor, stage: stage, asideWords: asideWords)
    return input
}

/// Bell's transcript after Park's words broke his story.
private func brokenBell(_ caseFile: CaseFile) -> GameState {
    var state = GameState(caseFile: caseFile)
    _ = state.recordPlayerMove(.present(.claim(F2F.parkStairs), title: "Park", comment: nil), to: F2F.bell)
    state.recordReply(SuspectReply(text: "Yes, that was me.", claims: [], brokeMemories: [F2F.bellStairs],
                                   origin: .scripted, countsAgainstLimit: true, isPinnable: true), from: F2F.bell)
    return state
}

@Suite struct FaceToFaceDirectorTests {
    @Test func crossingFramesTheTripAndHoldsTheCaughtBeat() throws {
        let caseFile = try EngineFixtures.halley()
        let snapshot = SceneDirector.snapshot(from: input(caseFile, stage: .crossing, state: brokenBell(caseFile)))
        #expect(snapshot.focus == .faceToFace(host: F2F.bell, visitor: F2F.park))
        #expect(snapshot.suspects[F2F.park]?.visiting == F2F.bell)
        #expect(snapshot.suspects[F2F.park]?.isSelected == false)
        #expect(snapshot.suspects[F2F.bell]?.mood == .nervous)
    }

    @Test func facingKeepsTheHostCloseUpAndLetsTheCaughtBeatPlay() throws {
        let caseFile = try EngineFixtures.halley()
        let snapshot = SceneDirector.snapshot(from: input(caseFile, stage: .facing, state: brokenBell(caseFile)))
        #expect(snapshot.focus == .faceToFace(host: F2F.bell, visitor: F2F.park))
        #expect(snapshot.suspects[F2F.bell]?.mood == .caught)
        #expect(snapshot.suspects[F2F.park]?.activity == .listening)
        #expect(snapshot.suspects[F2F.park]?.visiting == F2F.bell)
    }

    @Test func asideTalksWithThePulse() throws {
        let caseFile = try EngineFixtures.halley()
        let thinking = SceneDirector.snapshot(from: input(caseFile, stage: .aside))
        #expect(thinking.suspects[F2F.park]?.activity == .thinking)
        let talking = SceneDirector.snapshot(from: input(caseFile, stage: .aside, asideWords: 7))
        #expect(talking.suspects[F2F.park]?.activity == .talking)
        #expect(talking.suspects[F2F.park]?.talkPulse == 7)
    }

    @Test func returningSendsTheVisitorHome() throws {
        let caseFile = try EngineFixtures.halley()
        let snapshot = SceneDirector.snapshot(from: input(caseFile, stage: .returning))
        #expect(snapshot.focus == .suspect(F2F.bell))
        #expect(snapshot.suspects[F2F.park]?.visiting == nil)
        #expect(snapshot.suspects[F2F.park]?.activity == .idle)
    }

    @Test func nothingOutsideTheInvestigationOrWithTheLineupOpen() throws {
        let caseFile = try EngineFixtures.halley()
        for snapshot in [
            SceneDirector.snapshot(from: input(caseFile, stage: .facing, phase: .verdict)),
            SceneDirector.snapshot(from: input(caseFile, stage: .facing, accusationOpen: true)),
            SceneDirector.snapshot(from: input(caseFile, stage: nil)),
            SceneDirector.snapshot(from: input(caseFile, stage: .facing, host: F2F.park, visitor: F2F.park)),
        ] {
            let nobodyVisits = snapshot.suspects.values.allSatisfy { $0.visiting == nil }
            #expect(nobodyVisits)
        }
    }

    @Test func aVisitorFromAnotherWingMakesTheHostsWingActive() throws {
        let caseFile = try EngineFixtures.halley()
        let box = SceneLayout.Box(center: .zero, size: .one)
        let layout = SceneLayout(bounds: box, rooms: [RoomID("a"): box, RoomID("b"): box], suspects: [:],
                                 suspectRoom: [F2F.bell: RoomID("a"), F2F.park: RoomID("b")], evidence: [:],
                                 evidenceRoom: [:], hidingPlace: box, prizeHome: box,
                                 roomWing: [RoomID("a"): WingID("east"), RoomID("b"): WingID("west")])
        let snapshot = SceneDirector.snapshot(from: input(caseFile, stage: .crossing), layout: layout)
        #expect(snapshot.wing == WingID("east"))
    }
}

// MARK: - Geometry over every bundled diorama

@MainActor @Suite struct FaceToFaceGeometryTests {
    /// Every playable case with its built layout.
    static func dioramas() throws -> [(CaseFile, SceneLayout)] {
        let repository = CaseRepository()
        return try repository.availableCaseIDs().filter(DioramaCatalog.hasDiorama).compactMap { id in
            let caseFile = try repository.loadCase(id: id)
            return DioramaCatalog.blueprint(for: caseFile).map { (caseFile, $0.layout) }
        }
    }

    @Test func thereIsAtLeastOneDiorama() throws {
        let dioramas = try Self.dioramas()
        #expect(!dioramas.isEmpty)
    }

    @Test func everyHostHasAClearGuestSpotOnItsFloor() throws {
        for (caseFile, layout) in try Self.dioramas() {
            for suspect in caseFile.suspects {
                let spot = try #require(FaceToFaceStaging.guestSpot(for: suspect.id, in: layout),
                                        "\(caseFile.id): no guest spot beside \(suspect.id.rawValue)")
                let room = try #require(layout.suspectRoom[suspect.id].flatMap { layout.rooms[$0] })
                let floor = room.center.y - room.size.y / 2
                #expect(abs(spot.y - floor) < 0.05, "\(suspect.id.rawValue): guest spot off the floor")
                #expect(FaceToFaceStaging.contains(room, spot + [0, 0.05, 0], margin: 0))
                let visitor = FaceToFaceStaging.visitorBox(at: spot)
                for (other, box) in layout.suspects {
                    #expect(!FaceToFaceStaging.overlapsFootprint(visitor, box),
                            "\(caseFile.id): guest spot of \(suspect.id.rawValue) inside \(other.rawValue)")
                }
                // Close enough to stay in the host's close-up.
                let feet = try #require(FaceToFaceStaging.feet(of: suspect.id, in: layout))
                #expect(simd_distance(spot, feet) < 1.2)
                #expect(spot.z < feet.z + 0.5, "\(suspect.id.rawValue): guest spot in front of the host")
            }
        }
    }

    @Test func everyTripThereAndBackIsClearAndLandsOnTheFloor() throws {
        for (caseFile, layout) in try Self.dioramas() {
            for visitor in caseFile.suspects {
                for host in caseFile.suspects where host.id != visitor.id {
                    let home = try #require(FaceToFaceStaging.feet(of: visitor.id, in: layout))
                    let spot = try #require(FaceToFaceStaging.guestSpot(for: host.id, in: layout))
                    let there = FaceToFaceStaging.route(from: home, in: layout.suspectRoom[visitor.id], to: spot,
                                                        in: layout.suspectRoom[host.id], layout: layout,
                                                        ignoring: [visitor.id])
                    let back = FaceToFaceStaging.route(from: spot, in: layout.suspectRoom[host.id], to: home,
                                                       in: layout.suspectRoom[visitor.id], layout: layout,
                                                       ignoring: [visitor.id])
                    let pair = "\(caseFile.id): \(visitor.id.rawValue) to \(host.id.rawValue)"
                    let route = try #require(there, "\(pair): no clear route")
                    #expect(back != nil, "\(pair): no clear way home")
                    #expect(simd_distance(route.end, spot) < 0.001)
                    #expect(simd_distance(route.sample(at: 0).feet, home) < 0.001)
                    #expect(simd_distance(route.sample(at: route.duration).feet, spot) < 0.001)
                    #expect(route.duration <= FaceToFaceStaging.hopDuration * 2 + FaceToFaceStaging.maxLeapDuration,
                            "\(pair): trip longer than the longest leap")
                    // Continuous: no sample jumps more than 25 cm at 60 frames a second.
                    var previous = route.sample(at: 0).feet
                    for frame in 1...Int(route.duration * 60) {
                        let next = route.sample(at: Float(frame) / 60).feet
                        #expect(simd_distance(previous, next) < 0.25, "\(pair): jump at frame \(frame)")
                        previous = next
                    }
                }
            }
        }
    }

    @Test func aRouteThroughAWallIsRejected() throws {
        let (_, layout) = try #require(try Self.dioramas().first { $0.0.id == "halley-lens" })
        let park = try #require(FaceToFaceStaging.feet(of: F2F.park, in: layout))
        let bell = try #require(FaceToFaceStaging.feet(of: F2F.bell, in: layout))
        let straight = FaceToFaceStaging.Route(legs: [.hop(park, bell, lift: 0.1)])
        let rooms = [layout.suspectRoom[F2F.park], layout.suspectRoom[F2F.bell]].compactMap { $0 }
        #expect(!FaceToFaceStaging.isClear(straight, rooms: rooms, layout: layout, ignoring: [F2F.park]))
    }

    @Test func theTwoShotFramesTheHostAndTheGuestSpot() throws {
        let (_, layout) = try #require(try Self.dioramas().first { $0.0.id == "halley-lens" })
        let spot = try #require(FaceToFaceStaging.guestSpot(for: F2F.bell, in: layout))
        let (boxes, _, _, _) = ShotPlanner.composition(for: .faceToFace(host: F2F.bell, visitor: F2F.park), layout: layout)
        #expect(boxes.count == 2)
        #expect(boxes.contains { FaceToFaceStaging.contains($0, spot + [0, 0.1, 0], margin: 0) })
        // Both stand inside the shot on a narrow portrait view.
        let shot = ShotPlanner.shot(for: .faceToFace(host: F2F.bell, visitor: F2F.park), layout: layout,
                                    aspect: 0.46, covered: .init(bottom: 0.1))
        for point in [spot + [0, 0.9, 0], try #require(FaceToFaceStaging.feet(of: F2F.bell, in: layout)) + [0, 0.9, 0]] {
            let ndc = try #require(ShotPlanner.project(point, shot: shot, aspect: 0.46))
            #expect(abs(ndc.x) < 0.95 && abs(ndc.y) < 0.95)
        }
    }

    @Test func providedGuestSpotsWin() throws {
        let (_, layout) = try #require(try Self.dioramas().first)
        var given = layout
        let host = try #require(layout.suspects.keys.first)
        let feet = try #require(FaceToFaceStaging.feet(of: host, in: layout))
        let beside = feet + [0.9, 0, 0]
        given.guestSpot[host] = beside
        #expect(FaceToFaceStaging.guestSpot(for: host, in: given) == beside)
    }

    @Test func aProvidedGuestSpotInFrontOfTheHostIsPassedOver() throws {
        let (_, layout) = try #require(try Self.dioramas().first)
        var given = layout
        let host = try #require(layout.suspects.keys.first)
        let feet = try #require(FaceToFaceStaging.feet(of: host, in: layout))
        given.guestSpot[host] = feet + [0, 0, 0.85]
        let spot = try #require(FaceToFaceStaging.guestSpot(for: host, in: given))
        #expect(spot.z < feet.z + FaceToFaceStaging.frontLimit)
    }

    @Test func yawLooksAlongPlusZ() {
        #expect(abs(FaceToFaceStaging.yaw(from: .zero, to: [0, 0, 1])) < 1e-5)
        #expect(abs(FaceToFaceStaging.yaw(from: .zero, to: [1, 0, 0]) - .pi / 2) < 1e-5)
    }
}

// MARK: - The aside

@Suite struct VisitorAsideTests {
    static func request(stance: PressureStance = .steady) throws -> AsideRequest {
        let caseFile = try EngineFixtures.halley()
        let park = try #require(caseFile.suspects.first { $0.id == F2F.park })
        let bell = try #require(caseFile.suspects.first { $0.id == F2F.bell })
        let claim = try #require(caseFile.claim(withID: F2F.parkStairs))
        return AsideRequest(visitor: park, host: bell, claim: claim, stance: stance)
    }

    @Test func theAuthoredLineRestatesTheClaimAndPassesTheGuard() throws {
        let caseFile = try EngineFixtures.halley()
        let entities = SuspectPromptBuilder.caseEntities(in: caseFile)
        for stance in PressureStance.allCases {
            let request = try Self.request(stance: stance)
            let line = AsideComposer.fallback(for: request)
            #expect(line.contains("Around 8:55 I saw Mr. Bell coming down the east stairs"))
            #expect(AsideComposer.accepts(line, for: request, caseEntities: entities), "\(stance): \(line)")
        }
    }

    @Test func sentencesKeepAbbreviationsWhole() {
        let text = "Around 8:55 I saw Mr. Bell on the east stairs in a hurry. Guests aren't meant to go up there after the toast."
        #expect(AsideComposer.sentences(in: text) == ["Around 8:55 I saw Mr. Bell on the east stairs in a hurry.",
                                                      "Guests aren't meant to go up there after the toast."])
        #expect(AsideComposer.restatement(of: text) == "Around 8:55 I saw Mr. Bell on the east stairs in a hurry.")
        #expect(AsideComposer.restatement(of: "I was there.") == "I was there.")
    }

    @Test func anotherSuspectOrALongSpeechIsRejected() throws {
        let caseFile = try EngineFixtures.halley()
        let entities = SuspectPromptBuilder.caseEntities(in: caseFile)
        let request = try Self.request()
        #expect(!AsideComposer.accepts("Dr. Vance was there too, Marcus.", for: request, caseEntities: entities))
        #expect(!AsideComposer.accepts("I saw you at 9:40, Marcus.", for: request, caseEntities: entities))
        #expect(AsideComposer.accepts("I saw you on the east stairs at 8:55, Marcus.", for: request, caseEntities: entities))
        let speech = Array(repeating: "word", count: 40).joined(separator: " ")
        #expect(!AsideComposer.accepts(speech, for: request, caseEntities: entities))
        #expect(!AsideComposer.accepts("   ", for: request, caseEntities: entities))
    }

    @Test func scriptedAsideStreamsAndCostsNothing() async throws {
        let request = try Self.request()
        var partials = 0
        var final: SuspectReply?
        for try await event in ScriptedAside(wordDelay: .zero).aside(request) {
            switch event {
            case .partial: partials += 1
            case .final(let reply): final = reply
            }
        }
        let reply = try #require(final)
        #expect(partials > 3)
        #expect(!reply.isPinnable && !reply.countsAgainstLimit && reply.claims.isEmpty && reply.brokeMemories.isEmpty)
        #expect(reply.text == AsideComposer.fallback(for: request))
    }

    static func run(_ steps: [FakeSessionScript.Step], deadline: Duration = .seconds(5)) async throws
        -> (SuspectReply, FakeSessionScript) {
        let script = FakeSessionScript(steps)
        let dialogue = AsideDialogue(caseFile: try EngineFixtures.halley(),
                                     makeSession: { instructions in
                                         script.built(instructions)
                                         return FakeSessionDriver(script: script)
                                     },
                                     classify: { _ in .guardrail }, deadline: deadline)
        var final: SuspectReply?
        for try await event in dialogue.aside(try request()) {
            if case .final(let reply) = event { final = reply }
        }
        return (try #require(final), script)
    }

    @Test func aGoodLiveLineIsKept() async throws {
        let (reply, script) = try await Self.run([.reply("Bell: \u{201C}I saw you on the east stairs, Marcus.\u{201D}")])
        #expect(reply.origin == .model)
        #expect(reply.text == "I saw you on the east stairs, Marcus.")
        #expect(script.prompts.count == 1)
    }

    @Test func aLineNamingSomeoneElseIsRetriedStrictlyThenFallsBack() async throws {
        let (reply, script) = try await Self.run([.reply("Dr. Vance saw it too."), .reply("Ask Dr. Vance.")])
        #expect(reply.origin == .fallback(.guardFailed))
        let fallback = AsideComposer.fallback(for: try Self.request())
        #expect(reply.text == fallback)
        #expect(script.prompts.count == 2)
        #expect(script.prompts[1].contains("Use only the words above"))
        #expect(script.discards == 2)
    }

    @Test func aModelErrorFallsBack() async throws {
        struct Boom: Error {}
        let (reply, _) = try await Self.run([.fail(Boom())])
        #expect(reply.origin == .fallback(.guardrail))
    }

    @Test func aSlowModelFallsBackAtTheDeadline() async throws {
        let (reply, _) = try await Self.run([.hang], deadline: .milliseconds(100))
        #expect(reply.origin == .fallback(.busy))
    }

    @Test func promptsCarryOnlyTheClaim() throws {
        let caseFile = try EngineFixtures.halley()
        let request = try Self.request(stance: .cornered)
        let instructions = AsidePrompt.instructions(for: request)
        let prompt = AsidePrompt.prompt(for: request, strict: false)
        #expect(prompt.contains(request.claim.text))
        #expect(instructions.contains(PressureVoice.directive(for: .cornered)!))
        // No memory text of anyone, other than the one claim in the prompt.
        for suspect in caseFile.suspects {
            for memory in suspect.memories {
                for claim in memory.allClaims(of: suspect.id) where claim.id != request.claim.id {
                    #expect(!instructions.contains(claim.text))
                    #expect(!prompt.contains(claim.text))
                }
            }
        }
    }

    @Test func cleaningDropsLabelsAndQuotesButNotTimes() {
        #expect(AsidePrompt.clean("Theo Park: \"I saw you.\"") == "I saw you.")
        #expect(AsidePrompt.clean("At 8:55 I saw you.\nMore.") == "At 8:55 I saw you.")
    }
}
