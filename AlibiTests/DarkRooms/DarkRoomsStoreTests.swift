// AlibiTests/DarkRooms/DarkRoomsStoreTests.swift
// Dark rooms in play (D26): a new game starts with them dark, a tap lights a lamp for good, and until then
// nothing in the room can be examined, taken or opened, while a suspect there can still be questioned.
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite struct DarkRoomsStoreTests {
    typealias F = DarkFixture

    // MARK: Starting dark

    @Test func aNewGameStartsWithThoseRoomsDark() throws {
        let blueprint = try F.stage()
        let store = CoreFixtures.store()
        store.start(try F.caseFile())
        store.sceneLayout = blueprint.layout
        let model = store.features.darkRooms
        #expect(model.startDark(in: store) == F.rooms)
        #expect(model.dark(in: store) == Set(F.rooms), "dark from the briefing on")
        #expect(store.sceneSnapshot.dark == Set(F.rooms))
        #expect(model.lit.isEmpty)

        store.beginInvestigation()
        #expect(model.dark(in: store) == Set(F.rooms))
        #expect(store.sceneSnapshot.dark == Set(F.rooms))
        for room in F.rooms { #expect(model.isDark(room, in: store)) }
        #expect(!model.isDark(.domeRoom, in: store))
        // The evidence count on the scene does not change: everything still counts.
        #expect(store.evidenceProgress == (0, 5))
        // A fresh game with nothing lit saves no blob at all.
        #expect(store.makeSavedGame()?.featureData[DarkRoomsModel.saveKey] == nil)
    }

    @Test func lightingIsFreeAndCannotBeUndoneOrRepeated() throws {
        let store = try F.investigation()
        let model = store.features.darkRooms
        let questions = store.state?.questionsLeft
        let notebook = store.notebook.count

        store.lightLamp(in: .archive)
        #expect(model.lit == [.archive])
        #expect(model.dark(in: store) == [.giftShop, .keyNook])
        #expect(store.sceneSnapshot.dark == [.giftShop, .keyNook])
        #expect(store.focusedRoom == .archive, "lighting a room frames it")
        #expect(store.state?.questionsLeft == questions && store.notebook.count == notebook, "it costs nothing")
        #expect(store.state?.hints.used == 0)

        // Again, by any route: nothing changes.
        store.stepBack()
        store.lightLamp(in: .archive)
        #expect(model.light(.archive, in: store) == false)
        #expect(model.lit == [.archive] && store.focusedRoom == nil)
        // A room that was never dark, and one the diorama does not have.
        store.lightLamp(in: .domeRoom)
        store.lightLamp(in: RoomID("cellar"))
        #expect(model.lit == [.archive])
    }

    @Test func aTapOnADarkRoomLightsIt() throws {
        let store = try F.investigation()
        store.handleSceneTap(.room(.giftShop))
        #expect(!store.features.darkRooms.isDark(.giftShop, in: store))
        #expect(store.focusedRoom == .giftShop && store.examining == nil)
        // The second tap is the ordinary one.
        store.handleSceneTap(.evidence(F.till))
        #expect(store.examining == F.till)

        // A dark room already in view (stepping back from Park leaves the key nook framed) is lit by its tap too.
        store.handleSceneTap(.suspect(F.park))
        store.stepBack()
        #expect(store.focusedRoom == .keyNook && store.features.darkRooms.isDark(.keyNook, in: store))
        store.handleSceneTap(.room(.keyNook))
        #expect(!store.features.darkRooms.isDark(.keyNook, in: store))
    }

    // MARK: Out of reach

    @Test func itemsInADarkRoomCannotBeExaminedOrTakenUntilItIsLit() throws {
        let store = try F.investigation()
        #expect(store.isInTheDark(.evidence(F.memo)) && !store.isInTheDark(.evidence(F.displayCase)))
        store.examine(F.memo)
        #expect(store.examining == nil)
        store.take(F.memo)
        #expect(!store.hasTaken(F.memo) && store.notebook.isEmpty)

        // A tap that lands on the item is a tap on its dark room: the lamp comes up and nothing is examined.
        store.handleSceneTap(.evidence(F.memo))
        #expect(store.examining == nil && store.focusedRoom == .archive)
        #expect(!store.features.darkRooms.isDark(.archive, in: store))

        store.handleSceneTap(.evidence(F.memo))
        #expect(store.examining == F.memo)
        store.take(F.memo)
        #expect(store.hasTaken(F.memo))
        // The other dark rooms are still shut.
        store.take(F.till)
        #expect(!store.hasTaken(F.till))
        // A lit room is never in the way.
        store.take(F.displayCase)
        #expect(store.hasTaken(F.displayCase))
    }

    @Test func containersInADarkRoomDoNotOpenUntilItIsLit() throws {
        let store = try F.investigation()
        #expect(store.isInTheDark(.container(F.box)))
        store.open(container: F.box)
        #expect(store.opened.isEmpty)
        store.handleSceneTap(.container(F.box))
        #expect(store.opened.isEmpty && !store.features.darkRooms.isDark(.archive, in: store))
        store.open(container: F.box)
        #expect(store.opened == [F.box])
    }

    @Test func aSuspectInADarkRoomCanBeSelectedAndQuestioned() async throws {
        let store = try F.investigation()
        #expect(store.sceneLayout?.suspectRoom[F.park] == .keyNook)
        store.handleSceneTap(.suspect(F.park))
        #expect(store.selectedSuspect == F.park && store.focusedRoom == .keyNook)
        #expect(store.features.darkRooms.isDark(.keyNook, in: store), "talking to someone does not light their room")
        #expect(store.sceneSnapshot.suspects[F.park]?.isSelected == true)
        #expect(store.sceneSnapshot.lighting == .interrogation(F.park))

        store.draft = "Where were you after the toast?"
        store.send()
        await store.activeTurn?.value
        #expect(store.transcript(for: F.park).contains { $0.reply != nil })
        #expect(store.questionsLeft(for: F.park) == store.questionsPerSuspect - 1)
    }

    // MARK: Saving

    @Test func lampsSurviveSaveAndResumeAtAnyPoint() async throws {
        let saves = MemorySaveStore()
        let file = try F.caseFile()
        var store = try F.investigation(saves: saves)
        var lit: Set<RoomID> = []
        // Resume before anything is lit, then after each lamp.
        for room in [nil] + F.rooms.map(Optional.some) {
            if let room {
                store.handleSceneTap(.room(room))
                lit.insert(room)
            }
            await store.flushSaves()
            store = CoreFixtures.store(saves: saves)
            #expect(store.resumeSave(of: file), "resumes with \(lit.count) lit")
            await store.mindsReady?.value
            #expect(store.features.darkRooms.lit == lit)
            #expect(store.features.darkRooms.dark(in: store) == Set(F.rooms).subtracting(lit))
            #expect(store.sceneSnapshot.dark == Set(F.rooms).subtracting(lit))
        }
        #expect(store.features.darkRooms.dark(in: store).isEmpty)
        // Lit for good: a lamp lit before the save still lets its item be taken after it.
        store.take(F.memo)
        #expect(store.hasTaken(F.memo))
    }

    @Test func aSaveWithoutTheBlobMeansNothingIsLit() async throws {
        let saves = MemorySaveStore()
        let file = try F.caseFile()
        let store = try F.investigation(saves: saves)
        store.handleSceneTap(.room(.archive))
        var saved = try #require(store.makeSavedGame())
        #expect(saved.featureData[DarkRoomsModel.saveKey] != nil)
        saved.featureData[DarkRoomsModel.saveKey] = nil
        await store.flushSaves()
        try saves.saveGame(saved)

        let again = CoreFixtures.store(saves: saves)
        #expect(again.resumeSave(of: file))
        #expect(again.features.darkRooms.lit.isEmpty)
        #expect(again.features.darkRooms.dark(in: again) == Set(F.rooms))

        // A new game after a played one starts dark again.
        store.handleSceneTap(.room(.giftShop))
        store.start(file)
        #expect(store.features.darkRooms.lit.isEmpty)
        #expect(store.features.darkRooms.dark(in: store) == Set(F.rooms))
    }

    // MARK: The reveal

    @Test func theRevealShowsEveryRoomLit() async throws {
        let store = try F.investigation()
        // Accuse with no lamp lit, citing the one thing a lit room offers.
        store.take(F.displayCase)
        let entry = try #require(store.notebook.first)
        store.accusationOpen = true
        #expect(store.sceneSnapshot.dark == Set(F.rooms), "the lineup changes nothing about the lamps")
        store.accusationOpen = false
        await store.accuse(Accusation(culprit: F.vance, cited: [entry], theory: ""))
        #expect(store.phase == .verdict)
        #expect(store.features.darkRooms.dark(in: store).isEmpty)
        for beat in RevealBeat.allCases {
            store.revealBeat = beat
            #expect(store.sceneSnapshot.dark.isEmpty, "\(beat)")
        }
        #expect(store.features.darkRooms.lit.isEmpty, "the reveal lights the stage, not the player's lamps")
    }

    // MARK: Guidance and accessibility

    @Test func theLineAboutDarkRoomsGoesForGoodWithTheFirstLamp() throws {
        let settings = SettingsStore(defaults: nil)
        let store = try F.investigation(settings: settings)
        #expect(store.showsDarkRoomsTip)
        store.accusationOpen = true
        #expect(!store.showsDarkRoomsTip)
        store.accusationOpen = false
        store.handleSceneTap(.room(.archive))
        #expect(!store.showsDarkRoomsTip && settings.value.lampLit)
        // Rooms are still dark, and so are they in the next game, but the line does not come back.
        store.start(try F.caseFile())
        store.beginInvestigation()
        #expect(!store.features.darkRooms.dark(in: store).isEmpty && !store.showsDarkRoomsTip)

        // Hints off: no unasked line.
        let quiet = SettingsStore(defaults: nil)
        quiet.value.hints = false
        #expect(try !F.investigation(settings: quiet).showsDarkRoomsTip)
        #expect(DarkRoomsTip.line == "Some rooms are dark. Tap one to light its lamp.")
    }

    @Test func aDarkRoomSaysSoToVoiceOver() throws {
        let store = try F.investigation()
        let dark = try #require(store.sceneAccessibility[.room(.archive)])
        #expect(dark.label == "Archive, dark")
        #expect(dark.value == "Double tap to light the lamp.")
        #expect(store.sceneAccessibility[.room(.domeRoom)] == StageAccessibility(label: "Dome Room", value: ""))
        store.handleSceneTap(.room(.archive))
        #expect(store.sceneAccessibility[.room(.archive)] == StageAccessibility(label: "Archive", value: ""))
    }

    // MARK: The Sergeant

    @Test func theSergeantNamesTheDarkRoomNotTheItem() throws {
        let store = try F.investigation()
        let titles = store.features.darkRooms.darkRoomTitles(in: store)
        #expect(titles == [F.memo: "archive", F.till: "gift shop", F.keyLog: "key nook"])
        store.handleSceneTap(.room(.giftShop))
        #expect(store.features.darkRooms.darkRoomTitles(in: store) == [F.memo: "archive", F.keyLog: "key nook"])
    }

    // MARK: Cases without dark rooms

    /// Acceptance 2: a shipped case has no dark room, no blob and no line, and the scene input is untouched.
    @Test func aCaseWithoutDarkRoomsIsUntouched() throws {
        let store = CoreFixtures.store()
        try store.startCase(id: CoreFixtures.halley)
        let file = try #require(store.caseFile)
        store.sceneLayout = try #require(DioramaCatalog.blueprint(for: file)).layout
        store.beginInvestigation()
        let model = store.features.darkRooms
        #expect(model.startDark(in: store).isEmpty && model.dark(in: store).isEmpty)
        #expect(store.sceneInput.features.darkRooms == DarkRoomsSceneInput())
        #expect(store.sceneSnapshot.dark.isEmpty && !store.showsDarkRoomsTip)
        store.handleSceneTap(.room(.archive))
        #expect(model.lit.isEmpty && store.focusedRoom == .archive)
        store.handleSceneTap(.evidence(F.memo))
        store.take(F.memo)
        #expect(store.hasTaken(F.memo))
        #expect(store.makeSavedGame()?.featureData[DarkRoomsModel.saveKey] == nil)
        #expect(store.sceneAccessibility[.room(.archive)] == StageAccessibility(label: "Archive", value: ""))
    }
}

#if DEBUG
/// The debug switch and the two debug players (D26: the walkthrough treats lighting a lamp as a free step).
@MainActor
@Suite struct DarkRoomsDebugTests {
    @Test func theSwitchNamesRoomsOfTheOpenedCase() throws {
        #expect(DarkRoomsSwitch.rooms("archive,giftShop") == [.archive, .giftShop])
        #expect(DarkRoomsSwitch.rooms(" archive , giftShop,") == [.archive, .giftShop])
        #expect(DarkRoomsSwitch.rooms(nil).isEmpty && DarkRoomsSwitch.rooms("").isEmpty)

        let store = CoreFixtures.store()
        // A room the case does not have is ignored; so is the switch in a case staged without a diorama.
        store.features.darkRooms.forced = [.giftShop, .archive, RoomID("cellar")]
        try store.startCase(id: CoreFixtures.halley)
        #expect(store.features.darkRooms.startDark(in: store) == [.archive, .giftShop])
        store.beginInvestigation()
        #expect(store.sceneSnapshot.dark == [.archive, .giftShop])
        store.features.darkRooms.forced = []
        #expect(store.features.darkRooms.dark(in: store).isEmpty)
    }

    @Test func theScreenshotSwitchesLightAndFrameRooms() throws {
        let defaults = UIFixtures.defaults()
        defaults.set("archive", forKey: DarkRoomsSwitch.litKey)
        defaults.set("giftShop", forKey: DarkRoomsSwitch.focusKey)
        let store = CoreFixtures.store()
        store.features.darkRooms.forced = [.archive, .giftShop]
        try store.startCase(id: CoreFixtures.halley)
        DarkRoomsSwitch.stage(store, defaults: UIFixtures.defaults("no-switch"))
        #expect(store.phase == .briefing, "without a switch nothing happens")
        DarkRoomsSwitch.stage(store, defaults: defaults)
        #expect(store.phase == .investigation, "a switch begins the investigation of a case at its briefing")
        #expect(store.features.darkRooms.dark(in: store) == [.giftShop])
        #expect(store.focusedRoom == .giftShop, "framed, and still dark")
        // A suspect, and the whole house.
        defaults.removeObject(forKey: DarkRoomsSwitch.litKey)
        defaults.set("suspect:park", forKey: DarkRoomsSwitch.focusKey)
        DarkRoomsSwitch.stage(store, defaults: defaults)
        #expect(store.selectedSuspect == SuspectID(rawValue: "park"))
        defaults.set("overview", forKey: DarkRoomsSwitch.focusKey)
        DarkRoomsSwitch.stage(store, defaults: defaults)
        #expect(store.selectedSuspect == nil && store.focusedRoom == nil)
        #expect(store.features.darkRooms.dark(in: store) == [.giftShop])
    }

    @Test func autoplayLightsARoomBeforeItTakesFromIt() async throws {
        let store = CoreFixtures.store()
        store.features.darkRooms.forced = [.archive, .giftShop, .domeRoom]
        try await ShellAutoplay.run(store, through: .searchAll)
        #expect(store.evidenceProgress == (5, 5))
        #expect(store.features.darkRooms.lit == [.archive, .giftShop, .domeRoom])
        try await ShellAutoplay.run(store, through: .verdict)
        #expect(store.state?.verdict?.rules.outcome == .solved)
        #expect(store.sceneSnapshot.dark.isEmpty)
    }

    /// Acceptance 4, without a simulator: the bundled walkthrough still ends solved with three stars when two
    /// rooms that hold evidence start dark.
    @Test func theWalkthroughStillSolvesTheCaseWithRoomsForcedDark() async throws {
        let store = CoreFixtures.store()
        store.features.darkRooms.forced = [.archive, .giftShop]
        await ShellWalkthrough.run(store, caseID: CoreFixtures.halley, pause: .zero, arguments: ["Alibi"])
        #expect(store.phase == .verdict)
        #expect(store.state?.verdict?.rules.outcome == .solved)
        #expect(store.lastResult?.stars == 3)
        #expect(store.features.darkRooms.lit == [.archive, .giftShop])
    }
}
#endif
