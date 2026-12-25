// AlibiTests/DarkRooms/DarkRoomsFixtures.swift
// A case with dark rooms for the tests of decision D26: The Halley Lens under another name, with three of
// its rooms unlit. The archive holds the sale memo and the prize's hiding place, the gift shop the till log,
// and the key nook the key log and a suspect (Park).
import Foundation
import Testing
@testable import Alibi

enum DarkFixture {
    static let caseID = "dark-rooms-fixture"
    static let rooms: [RoomID] = [.archive, .giftShop, .keyNook]

    static let memo = EvidenceID(rawValue: "sale-memo")
    static let till = EvidenceID(rawValue: "till-log")
    static let keyLog = EvidenceID(rawValue: "key-log")
    static let ticket = EvidenceID(rawValue: "coat-ticket")
    static let displayCase = EvidenceID(rawValue: "display-case")
    static let park = SuspectID(rawValue: "park")
    static let vance = SuspectID(rawValue: "vance")
    /// The prize's hiding place, in the archive.
    static let box = "starChartBox"

    static func caseFile() throws -> CaseFile {
        var file = try EngineFixtures.shippedHalley()
        file.id = caseID
        file.meta.isTutorial = false
        return file
    }

    static func spec() throws -> DioramaSpec {
        var spec = try #require(DioramaCatalog.halleyLens())
        spec.caseID = caseID
        spec.darkRooms = rooms
        return spec
    }

    /// The fixture's diorama, built from its spec and put where the catalog looks, so a store stages it the
    /// way it stages a bundled case.
    @discardableResult
    static func stage() throws -> SceneBlueprint {
        let file = try caseFile()
        let key = BlueprintCache.Key(file)
        if let cached = BlueprintCache.shared[key] { return cached }
        let built = try #require(DioramaBuilder.blueprint(for: spec(), caseFile: file))
        BlueprintCache.shared[key] = built
        return built
    }

    /// A store in the investigation of the fixture, with its layout staged.
    @MainActor
    static func investigation(saves: any SaveStoring = MemorySaveStore(),
                              settings: SettingsStore? = nil) throws -> GameStore {
        let blueprint = try stage()
        let store = CoreFixtures.store(saves: saves, settings: settings)
        store.start(try caseFile())
        store.sceneLayout = blueprint.layout
        store.beginInvestigation()
        return store
    }
}
