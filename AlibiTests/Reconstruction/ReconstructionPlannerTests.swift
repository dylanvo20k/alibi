import Foundation
import Testing
import simd
@testable import Alibi

@Suite struct ReconstructionPlannerTests {
    static let vance = SuspectID(rawValue: "vance"), park = SuspectID(rawValue: "park"), bell = SuspectID(rawValue: "bell")

    static func fixtures() throws -> (CaseFile, SceneLayout, ReconstructionScript) {
        let caseFile = try EngineFixtures.shippedHalley()
        let layout = StageFixtures.shippedBlueprint().layout
        let script = try #require(ReconstructionPlanner.script(caseFile: caseFile, layout: layout))
        return (caseFile, layout, script)
    }

    // MARK: Reading the facts

    @Test func clockLabels() {
        #expect(ReconstructionScript.clockLabel(minute: nil) == "Earlier")
        #expect(ReconstructionScript.clockLabel(minute: 0) == "7:00 pm")
        #expect(ReconstructionScript.clockLabel(minute: 98) == "8:38 pm")
        #expect(ReconstructionScript.clockLabel(minute: 300) == "12:00 am")
    }

    @Test func placesMapToRooms() {
        #expect(ReconstructionPlanner.room(forPlace: "Reception hall") == .reception)
        #expect(ReconstructionPlanner.room(forPlace: "Gift shop") == .giftShop)
        #expect(ReconstructionPlanner.room(forPlace: "Dome Room") == .domeRoom)
        #expect(ReconstructionPlanner.room(forPlace: "Key cabinet") == .keyNook)
        #expect(ReconstructionPlanner.room(forPlace: "Archive") == .archive)
        #expect(ReconstructionPlanner.room(forPlace: "Coat check") == .reception)
        #expect(ReconstructionPlanner.room(forPlace: "East stairs") == .eastStairs)
        #expect(ReconstructionPlanner.room(forPlace: "Front doors") == .reception)
        #expect(ReconstructionPlanner.room(forPlace: "Board room") == .archive)
        #expect(ReconstructionPlanner.room(forPlace: "Garden") == nil)
    }

    @Test func actorsAreNamedInOrderOfMention() throws {
        let suspects = try EngineFixtures.shippedHalley().suspects
        let text = "Theo Park signs the master key out of the key cabinet and lends it to Dr. Vance, against the rules."
        #expect(ReconstructionPlanner.actors(in: text, suspects: suspects) == [Self.park, Self.vance])
        #expect(ReconstructionPlanner.actors(in: "A guest finds the case open.", suspects: suspects).isEmpty)
        // Whole words only: "Parker" is not Park.
        #expect(ReconstructionPlanner.actors(in: "Mrs Parker waves.", suspects: suspects).isEmpty)
    }

    @Test func lensFollowsTheVerbs() {
        typealias L = ReconstructionScript.LensState
        let taken = ReconstructionPlanner.lensState(after: "Dr. Vance takes the lens.", actors: [Self.vance], current: .onDisplay)
        #expect(taken == L.carried(by: Self.vance))
        let hidden = ReconstructionPlanner.lensState(after: "She puts the lens in a box.", actors: [Self.vance], current: taken)
        #expect(hidden == L.hidden)
        let unchanged = ReconstructionPlanner.lensState(after: "Bell takes a photo.", actors: [Self.bell], current: hidden)
        #expect(unchanged == L.hidden)
        #expect(ReconstructionPlanner.mentionsLoss("the lens gone."))
        #expect(!ReconstructionPlanner.mentionsLoss("the gong sounds."))
    }

    // MARK: The shipped case

    @Test func everyFactBecomesOneBeatInTimeOrder() throws {
        let (caseFile, _, script) = try Self.fixtures()
        #expect(script.beats.count == caseFile.facts.count)
        // Captions are the facts' own text: nothing invented.
        let texts = Dictionary(uniqueKeysWithValues: caseFile.facts.map { ($0.id, $0.text) })
        for beat in script.beats { #expect(beat.caption == texts[beat.fact]) }
        // Background facts first, then minutes ascending.
        let minutes = script.beats.map(\.minute)
        let firstTimed = try #require(minutes.firstIndex { $0 != nil })
        #expect(minutes[..<firstTimed].allSatisfy { $0 == nil })
        let timed = minutes[firstTimed...].compactMap { $0 }
        #expect(timed == timed.sorted())
        // Beats tile the timeline.
        for (a, b) in zip(script.beats, script.beats.dropFirst()) {
            #expect(a.end == b.start)
            #expect(a.start < a.end)
            #expect(a.arrival >= a.start && a.arrival <= a.end)
        }
        let last = try #require(script.beats.last)
        #expect(script.duration > last.end)
    }

    @Test func theTheftIsStaged() throws {
        let (_, layout, script) = try Self.fixtures()
        let take = try #require(script.beats.first { $0.caption.contains("takes the lens") })
        // The thief stands at the case to take the lens and at the box to hide it.
        let atCase = try #require(script.pose(of: Self.vance, at: take.arrival))
        #expect(abs(atCase.feet.x - layout.prizeHome.center.x) < layout.prizeHome.size.x / 2 + 0.6)
        let hideBeat = try #require(script.beats.first { $0.caption.contains("puts the lens") })
        let atBox = try #require(script.pose(of: Self.vance, at: hideBeat.arrival))
        #expect(abs(atBox.feet.x - layout.hidingPlace.center.x) < layout.hidingPlace.size.x / 2 + 0.6)
        #expect(take.lensAfter == .carried(by: Self.vance))
        #expect(take.room == .domeRoom)
        let hide = try #require(script.beats.first { $0.caption.contains("puts the lens") })
        #expect(hide.lensAfter == .hidden)
        #expect(hide.room == .archive)
        #expect(script.lens(at: 0) == .onDisplay)
        #expect(script.lens(at: take.arrival - 0.01) == .onDisplay)
        #expect(script.lens(at: take.arrival + 0.01) == .carried(by: Self.vance))
        #expect(script.lens(at: script.duration) == .hidden)
        #expect(script.lidOpen(at: hide.arrival))
        #expect(!script.lidOpen(at: take.arrival))
        #expect(!script.lighting(at: take.arrival + 0.01).heroOn)
        #expect(script.lighting(at: take.start).spotlight == Self.vance)
        // The discovery turns the Dome Room red once it lands.
        let discovery = try #require(script.beats.first { $0.caption.contains("lens gone") })
        #expect(discovery.alarm)
        #expect(script.lighting(at: discovery.end - 0.01).alarm)
        #expect(script.beats.filter(\.alarm).count == 1)
    }

    @Test func figuresWalkToTheRoomsOfTheirFacts() throws {
        let (_, layout, script) = try Self.fixtures()
        let grounds = ReconstructionPlanner.Grounds(layout: layout)
        for beat in script.beats where beat.minute != nil {
            guard let room = beat.room else { continue }
            for actor in beat.actors {
                let pose = try #require(script.pose(of: actor, at: beat.arrival + 0.001))
                #expect(grounds.room(at: pose.feet) == room, "\(actor.rawValue) at \(beat.clock)")
                #expect(!pose.isWalking)
            }
        }
        // After the toast Vance comes down from the Dome Room to the key nook: by the stairs, not through floors.
        let key = try #require(script.beats.first { $0.caption.contains("signs the master key out") })
        let leg = try #require(script.legs[Self.vance]?.first { abs($0.start - key.start - ReconstructionPlanner.leadIn) < 1e-6 })
        let stairTop = try #require(grounds.stairTop)
        #expect(leg.path.contains { simd_distance($0, stairTop) < 0.01 })
    }

    @Test func posesStartAtRestAndWalkWithAHeading() throws {
        let (_, _, script) = try Self.fixtures()
        for (id, home) in script.rest {
            let pose = try #require(script.pose(of: id, at: 0))
            #expect(pose.atRest)
            #expect(simd_distance(pose.feet, home) < 0.001)
        }
        let leg = try #require(script.legs[Self.vance]?.first)
        let mid = try #require(script.pose(of: Self.vance, at: leg.start + leg.duration / 2))
        #expect(mid.isWalking)
        #expect(mid.stride > 0)
        let end = try #require(script.pose(of: Self.vance, at: leg.end))
        let legEnd = try #require(leg.path.last)
        #expect(simd_distance(end.feet, legEnd) < 0.001)
        #expect(script.pose(of: SuspectID(rawValue: "nobody"), at: 1) == nil)
    }

    @Test func pathSamplingIsContinuous() {
        let path: [SIMD3<Float>] = [[0, 0, 0], [1, 0, 0], [1, 0, 2]]
        #expect(ReconstructionScript.length(of: path) == 3)
        let (p, d) = ReconstructionScript.point(along: path, distance: 2)
        #expect(simd_distance(p, [1, 0, 1]) < 1e-5)
        #expect(simd_distance(d, [0, 0, 1]) < 1e-5)
        let (end, _) = ReconstructionScript.point(along: path, distance: 99)
        #expect(end == [1, 0, 2])
        #expect(ReconstructionScript.easeInOut(0) == 0 && ReconstructionScript.easeInOut(1) == 1)
    }

    @Test func noFactsNoScript() throws {
        var caseFile = try EngineFixtures.shippedHalley()
        caseFile.facts = []
        #expect(ReconstructionPlanner.script(caseFile: caseFile, layout: StageFixtures.shippedBlueprint().layout) == nil)
    }

    @Test func playbackClock() throws {
        let (_, _, script) = try Self.fixtures()
        let start = Date(timeIntervalSince1970: 1000)
        let live = ReconstructionPlayback(script: script, startedAt: start, fixedTime: nil, token: UUID())
        #expect(live.time(at: start.addingTimeInterval(3)) == 3)
        #expect(live.time(at: start.addingTimeInterval(-3)) == 0)
        let pinned = ReconstructionPlayback(script: script, startedAt: start, fixedTime: 7, token: UUID())
        #expect(pinned.time(at: start.addingTimeInterval(100)) == 7)
        #expect(script.beatIndex(at: -1) == nil)
        #expect(script.isFinished(at: script.duration))
    }
}

@MainActor @Suite struct ReconstructionDirectorTests {
    @Test func playsOncePerVerdictWhenSolved() throws {
        let (caseFile, layout, _) = try ReconstructionPlannerTests.fixtures()
        let director = ReconstructionDirector()
        director.playAutomaticallyIfDue(outcome: .wrongCulprit, caseFile: caseFile, layout: layout)
        #expect(!director.isPlaying)
        director.playAutomaticallyIfDue(outcome: .solved, caseFile: caseFile, layout: layout)
        #expect(director.isPlaying)
        director.stop()
        director.playAutomaticallyIfDue(outcome: .solved, caseFile: caseFile, layout: layout)
        #expect(!director.isPlaying)
        director.reset()
        director.playAutomaticallyIfDue(outcome: .solved, caseFile: caseFile, layout: layout)
        #expect(director.isPlaying)
        director.stop()
    }

    @Test func captionsFollowTheClock() throws {
        let (caseFile, layout, script) = try ReconstructionPlannerTests.fixtures()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let director = ReconstructionDirector(now: { start })
        #expect(director.play(caseFile: caseFile, layout: layout, pinnedTime: nil))
        let first = try #require(director.caption(at: start.addingTimeInterval(script.beats[0].start + 0.01)))
        #expect(first.index == 0 && first.count == script.beats.count)
        let third = try #require(director.caption(at: start.addingTimeInterval(script.beats[2].start + 0.01)))
        #expect(third.beat.id == script.beats[2].id)
        #expect(third.progress > 0 && third.progress < 1)
        let replayToken = director.playback?.token
        director.play(caseFile: caseFile, layout: layout, pinnedTime: nil)
        #expect(director.playback?.token != replayToken)
        director.stop()
        #expect(director.caption(at: start) == nil)
    }

    @Test func featureFlagDefaultsOn() throws {
        let defaults = try #require(UserDefaults(suiteName: "reconstruction-flag-test"))
        defaults.removePersistentDomain(forName: "reconstruction-flag-test")
        #expect(ReconstructionFeature.isEnabled(defaults))
        defaults.set(false, forKey: ReconstructionFeature.launchKey)
        #expect(!ReconstructionFeature.isEnabled(defaults))
        defaults.removePersistentDomain(forName: "reconstruction-flag-test")
    }

    @Test func replayIsOfferedOnlyWhenItSpoilsNothing() {
        #expect(ReconstructionFeature.offersReplay(after: .solved, solutionRequested: false))
        #expect(ReconstructionFeature.offersReplay(after: .rightCulpritWeakCase, solutionRequested: false))
        #expect(!ReconstructionFeature.offersReplay(after: .wrongCulprit, solutionRequested: false))
        #expect(ReconstructionFeature.offersReplay(after: .wrongCulprit, solutionRequested: true))
        #expect(!ReconstructionFeature.playsAutomatically(after: .wrongCulprit))
        #expect(!ReconstructionFeature.playsAutomatically(after: .rightCulpritWeakCase))
    }

    @Test func resetForgetsTheSolutionRequest() {
        let director = ReconstructionDirector()
        director.requestSolution()
        #expect(director.solutionRequested)
        director.reset()
        #expect(!director.solutionRequested)
    }
}
