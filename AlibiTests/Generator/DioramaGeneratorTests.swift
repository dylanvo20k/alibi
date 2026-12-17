// AlibiTests/Generator/DioramaGeneratorTests.swift
// Layer 2 of SF5: a diorama assembled from room modules for every generated case, and staging today.
import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct DioramaGeneratorTests {
    static let modules = RoomModuleLibrary.modules()

    @Test func fiveHundredSeedsAssembleSoundDioramas() {
        for (seed, index) in CaseSkeletonTests.sweep {
            let template = GeneratorFixtures.templates[index]
            let generated = GeneratorFixtures.generate(seed, template, difficulty: Int(seed % 3) + 1)
            Self.check(DioramaGenerator.spec(for: generated, seed: seed, modules: Self.modules), generated,
                       label: "\(template.id) seed \(seed)")
        }
    }

    static func check(_ spec: DioramaSpec, _ generated: GeneratedCase, label: String) {
        let file = generated.caseFile
        #expect(spec.caseID == file.id)
        #expect(spec.plinthTitle.count <= 24 && !spec.plinthTitle.isEmpty)
        #expect(spec.wings.count == 1, "\(label): one wing")
        guard let wing = spec.wings.first else { return }
        #expect(wing.rooms.count <= 6 && wing.rooms.count == generated.rooms.count, "\(label): rooms")
        #expect(wing.columnWidths.reduce(0, +) <= 13 && wing.storeys * Int(wing.storeyHeight) <= 7, "\(label): wing size")
        #expect(wing.columnWidths.allSatisfy { $0 >= 3 - 0.001 || wing.columnWidths.reduce(0, +) > DioramaGenerator.maxWingWidth - 0.01 })
        let cells = wing.rooms.map { "\($0.column),\($0.storey)" }
        #expect(Set(cells).count == cells.count, "\(label): two rooms in one cell")
        let rooms = Dictionary(uniqueKeysWithValues: wing.rooms.map { ($0.id.rawValue, $0) })

        // Every item placed once, in its staging room, inside the room, apart from the others.
        #expect(spec.evidence.map(\.id) == file.evidence.map(\.id), "\(label): every item exactly once")
        for item in spec.evidence {
            #expect(item.room.rawValue == generated.staging.evidenceRooms[item.id.rawValue], "\(label): \(item.id.rawValue) room")
            #expect(inside(item.at), "\(label): \(item.id.rawValue) outside its room")
        }
        for room in wing.rooms {
            let points = spec.evidence.filter { $0.room == room.id }.map(\.at) + spec.figures.filter { $0.room == room.id }.map(\.feet)
            for (i, a) in points.enumerated() {
                for b in points[(i + 1)...] {
                    #expect(simd_distance(SIMD2(a.x, a.z), SIMD2(b.x, b.z)) > 0.3, "\(label): crowded in \(room.id.rawValue)")
                }
            }
        }
        // Every suspect one figure in its room, looks distinct.
        #expect(Set(spec.figures.map(\.look.suspect)) == Set(file.suspects.map(\.id)) && spec.figures.count == file.suspects.count)
        for figure in spec.figures {
            #expect(figure.room.rawValue == generated.staging.figureRooms[figure.look.suspect.rawValue])
            #expect(inside(figure.feet) && (0.92...1.08).contains(figure.look.heightScale))
        }
        let looks = spec.figures.map(\.look)
        for (i, a) in looks.enumerated() {
            for b in looks[(i + 1)...] {
                #expect(a.build != b.build && a.coat != b.coat && a.hair != b.hair, "\(label): two figures look alike")
            }
        }
        // The prize: home in the prize room, hidden in an opening that exists in the hiding room.
        #expect(spec.prize.homeRoom.rawValue == generated.staging.prizeRoom && spec.briefingRoom == spec.prize.homeRoom)
        let openings = rooms[generated.staging.hidingRoom]?.props.compactMap(\.opening).map(\.id) ?? []
        #expect(openings.contains(spec.prize.hiddenIn), "\(label): no container \(spec.prize.hiddenIn)")
        #expect(spec.prize.hiddenIn == generated.staging.hidingContainer)
        // Every room comes with the anchors a case needs.
        for room in wing.rooms { #expect(room.anchors["figure"] != nil && room.anchors["evidence0"] != nil) }
    }

    static func inside(_ p: SIMD3<Float>) -> Bool {
        abs(p.x) <= RoomModuleLibrary.halfWidth && p.z > RoomBuilder.backFace && p.z < RoomBuilder.front
            && p.y >= 0 && p.y < RoomBuilder.height
    }

    @Test func sameSeedSameDiorama() {
        let generated = GeneratorFixtures.generate(12, GeneratorFixtures.templates[4], difficulty: 3)
        let a = DioramaGenerator.spec(for: generated, seed: 12, modules: Self.modules)
        let b = DioramaGenerator.spec(for: generated, seed: 12, modules: Self.modules)
        #expect(a.wings[0].columnWidths == b.wings[0].columnWidths)
        #expect(a.figures.map(\.look) == b.figures.map(\.look))
        #expect(a.wings[0].rooms.map(\.id) == b.wings[0].rooms.map(\.id))
        #expect(a.evidence.map(\.at) == b.evidence.map(\.at))
    }

    @Test func everyArchetypeModuleIsUsableAndInside() {
        for name in RoomModuleLibrary.archetypes {
            let module = RoomModuleLibrary.archetype(name)
            #expect(module != nil, "\(name) has no module")
            guard let module else { continue }
            #expect(module.evidenceAnchors.count >= 3, "\(name): needs three item anchors")
            for key in ["figure", "figure2", "hide"] { #expect(module.anchors[key] != nil, "\(name): no \(key)") }
            #expect(module.anchors.values.allSatisfy(Self.inside), "\(name): an anchor is outside the room")
            #expect(module.props.allSatisfy { abs($0.at.x) <= RoomModuleLibrary.halfWidth + 0.2 })
        }
        #expect(RoomModuleLibrary.module(for: "anything", archetype: "nope", in: RoomModuleLibrary.modules()) == nil)
    }

    @Test func harvestedModulesWinByRoomID() {
        var spec = DioramaGenerator.spec(for: GeneratorFixtures.generate(1, GeneratorFixtures.templates[1], difficulty: 1),
                                         seed: 1, modules: Self.modules)
        spec.wings[0].rooms[0].anchors = ["figure": [0, 0, 0.5], "evidence0": [0.5, 0, 0.5], "evidence1": [-0.5, 0, 0.5]]
        let harvested = RoomModuleLibrary.harvest([spec])
        let id = spec.wings[0].rooms[0].id.rawValue
        #expect(harvested.contains { $0.roomID == id })
        let picked = RoomModuleLibrary.module(for: id, archetype: "hall", in: Self.modules + harvested)
        #expect(picked?.roomID == id)
    }

    @Test func plinthTitlesFit() {
        #expect(DioramaGenerator.plinthTitle("Pinecrest Observatory") == "PINECREST OBSERVATORY")
        #expect(DioramaGenerator.plinthTitle("Thornfield Botanic Garden") == "THORNFIELD BOTANIC")
        #expect(DioramaGenerator.plinthTitle("Supercalifragilisticexpialidocious") == "SUPERCALIFRAGILISTICEXPI")
    }

    /// Until KIT's builder lands, only the observatory can be staged, on the hand-built Halley scene.
    @Test func stagingToday() throws {
        let factory = GeneratorFixtures.allLocations
        for template in factory.templates {
            let generated = try #require(factory.generate(day: ColdCaseDay(year: 2026, month: 12, day: 16), template: template))
            let blueprint = ColdCaseStaging.blueprint(for: generated)
            if DioramaBuilder.isAvailable || template.stagedOn != nil {
                let built = try #require(blueprint, "\(template.id): no blueprint")
                for item in generated.caseFile.evidence where !item.isDecoy || DioramaBuilder.isAvailable {
                    #expect(built.layout.evidence[item.id] != nil, "\(template.id): \(item.id.rawValue) is not in the scene")
                }
            } else {
                #expect(blueprint == nil && !ColdCaseStaging.isStageable(template))
            }
        }
    }

    /// The shell asks the catalog for the open case's scene: an opened cold case gets its own diorama, and a
    /// cold case never opened gets none (so it never plays in another case's scene).
    @Test func catalogStagesAnOpenedColdCase() throws {
        guard DioramaBuilder.isAvailable else { return }
        let factory = GeneratorFixtures.allLocations
        let template = try #require(factory.templates.first { $0.id == "theatre" })
        var generated = try #require(factory.generate(day: ColdCaseDay(year: 2026, month: 12, day: 17), template: template))
        generated.caseFile.id = "cold-catalog-test"
        #expect(DioramaCatalog.blueprint(for: generated.caseFile) == nil)
        ColdCaseStaging.register(generated)
        var written = generated.caseFile
        written.briefing = "Reworded."
        let built = try #require(DioramaCatalog.blueprint(for: written))
        #expect(built.caseID == written.id)
        for item in written.evidence { #expect(built.layout.evidence[item.id] != nil) }
    }
}
