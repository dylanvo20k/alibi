// AlibiTests/DarkRooms/DarkRoomsBuilderTests.swift
// Dark rooms as diorama data (D26): a spec names them, the builder checks them, and the blueprint says which.
import Foundation
import Testing
@testable import Alibi

@Suite struct DarkRoomsBuilderTests {
    @Test func aSpecWithDarkRoomsBuildsAndItsBlueprintSaysWhich() throws {
        let spec = try DarkFixture.spec()
        #expect(DioramaBuilder.problems(in: spec).isEmpty)
        let built = try #require(DioramaBuilder.blueprint(for: spec, caseFile: DarkFixture.caseFile()))
        #expect(built.darkRooms == DarkFixture.rooms, "in the layout's reading order")
        #expect(built.lampRooms == Set(RoomID.halleyLens))

        // The order they are named in does not matter, and darkness moves nothing.
        var reversed = spec
        reversed.darkRooms = DarkFixture.rooms.reversed()
        let again = try #require(DioramaBuilder.blueprint(for: reversed, caseFile: DarkFixture.caseFile()))
        #expect(again.darkRooms == DarkFixture.rooms)
        let lit = try #require(DioramaCatalog.blueprint(for: EngineFixtures.shippedHalley()))
        #expect(built.layout == lit.layout)
        #expect(built.stats.triangles == lit.stats.triangles && built.stats.lights == lit.stats.lights)
    }

    @Test func anUnknownOrLamplessDarkRoomIsAProblem() throws {
        let file = try DarkFixture.caseFile()
        var unknown = try DarkFixture.spec()
        unknown.darkRooms = [.archive, RoomID("cellar")]
        #expect(DioramaBuilder.problems(in: unknown).contains { $0.contains("cellar") && $0.contains("unknown") })
        #expect(DioramaBuilder.blueprint(for: unknown, caseFile: file) == nil)

        var lampless = try DarkFixture.spec()
        let index = try #require(lampless.wings[0].rooms.firstIndex { $0.id == .giftShop })
        lampless.wings[0].rooms[index].lamp = nil
        #expect(DioramaBuilder.problems(in: lampless).contains { $0.contains("giftShop") && $0.contains("no lamp") })
        #expect(DioramaBuilder.blueprint(for: lampless, caseFile: file) == nil)
        // Without a lamp the room is fine as long as it is not meant to start dark.
        lampless.darkRooms = [.archive]
        #expect(DioramaBuilder.problems(in: lampless).isEmpty)

        var twice = try DarkFixture.spec()
        twice.darkRooms = [.archive, .archive]
        #expect(DioramaBuilder.problems(in: twice).contains { $0.contains("twice") })
    }

    /// Acceptance 2: the five shipped cases name no dark room, so nothing about them changes.
    @Test(arguments: ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart"])
    func theFirstFiveCasesHaveNoDarkRoom(_ id: String) throws {
        let spec = try #require(DioramaCatalog.spec(for: id))
        #expect(spec.darkRooms.isEmpty)
        let blueprint = try #require(DioramaCatalog.blueprint(for: CaseRepository().loadCase(id: id)))
        #expect(blueprint.darkRooms.isEmpty)
        #expect(!blueprint.lampRooms.isEmpty)
    }
}
