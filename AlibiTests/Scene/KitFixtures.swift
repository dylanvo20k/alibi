import Foundation
import simd
@testable import Alibi

/// A test-only diorama that uses what no bundled case uses yet: two wings, a room spanning two columns, all
/// twelve evidence forms, concealed items, a prize in another wing from its home, every build and many looks.
enum KitFixtures {
    static let caseID = "kit-two-wing"
    static let front = WingID("front")
    static let back = WingID("back")

    static func room(_ s: String) -> RoomID { RoomID(s) }
    static func who(_ s: String) -> SuspectID { SuspectID(rawValue: s) }
    static func item(_ form: EvidenceForm) -> EvidenceID { EvidenceID(rawValue: "e-\(form.rawValue)") }

    static let looks: [FigurePlacement] = [
        FigurePlacement(look: FigureLook(suspect: who("ada"), build: .tall, heightScale: 1.04, coat: .coat4, skin: .skinDeep,
                                         hair: .bob, accessory: .scarf, handProp: .clipboard, habit: .wringHands),
                        room: room("hall"), feet: [-0.8, 0, 0.6], yawDegrees: 12),
        FigurePlacement(look: FigureLook(suspect: who("bram"), build: .stout, heightScale: 0.96, coat: .coat5, skin: .skinLight,
                                         hair: .curls, accessory: .apron, handProp: .wateringCan, habit: .checkWatch),
                        room: room("gallery"), feet: [0.9, 0, 0.7], yawDegrees: -10),
        FigurePlacement(look: FigureLook(suspect: who("cy"), build: .slight, coat: .coat6, skin: .skinMid,
                                         hair: .peakedCap, accessory: .uniformButtons, handProp: .lantern, habit: .smoothHair),
                        room: room("kitchen"), feet: [0.2, 0, 0.9]),
        FigurePlacement(look: FigureLook(suspect: who("dot"), build: .short, heightScale: 0.92, coat: .coat7, skin: .skinMid,
                                         hair: .headscarf, accessory: .shawl, handProp: .tray, habit: .glasses),
                        room: room("loft"), feet: [-1.6, 0, 0.8], yawDegrees: 8),
        FigurePlacement(look: FigureLook(suspect: who("eli"), build: .broad, coat: .coat8, skin: .skinLight,
                                         hair: .bald, accessory: .waistcoat, handProp: .gavel, habit: .keys),
                        room: room("study"), feet: [0.3, 0, 0.8], yawDegrees: -6),
    ]

    static func chest(_ id: String, at: SIMD3<Float>, yaw: Float = 0) -> PropPlacement {
        let s = PropBuilder.starChartBoxSize
        var lid = Parts()
        lid.append(PropBuilder.starChartLid(), at: [0, s.y, 0])
        return PropPlacement(parts: PropBuilder.starChartBox(), at: at, yawDegrees: yaw,
                             opening: OpeningSpec(id: id, title: "the \(id)", moving: lid, pivot: [0, s.y, 0],
                                                  openOffset: [0, 0.16, -0.05], openEulerDegrees: [-60, 0, 0]))
    }

    static func lamp(_ at: SIMD3<Float> = [0, 0, -0.2]) -> LampPlacement {
        LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.7), at: at)
    }

    static func spec() -> DioramaSpec {
        let frontWing = WingSpec(id: front, title: "Front House", origin: [-12.6, 0, 0], columnWidths: [4.5, 4, 3.5],
                                 storeys: 2, rooms: [
            RoomSpec(id: room("hall"), title: "Hall", column: 0, storey: 0,
                     props: [PropPlacement(parts: PropBuilder.bench(width: 1.2), at: [0.6, 0, -1.9])], lamp: lamp()),
            RoomSpec(id: room("parlour"), title: "Parlour", column: 1, storey: 0,
                     props: [PropPlacement(parts: PropBuilder.galaTable(), at: [0.9, 0, -1.0])], lamp: lamp()),
            RoomSpec(id: room("study"), title: "Study", column: 2, storey: 0,
                     props: [PropPlacement(parts: PropBuilder.desk(), at: [0.2, 0, -1.2])], lamp: lamp()),
            RoomSpec(id: room("library"), title: "Library", column: 0, storey: 1,
                     props: [PropPlacement(parts: PropBuilder.bookcase(width: 1.4, height: 2.3, seed: 5),
                                           at: [0.5, 0, RoomBuilder.backFace]),
                             chest("chest", at: [-1.1, 0, -0.9])],
                     lamp: lamp([0.6, 0, 0.2])),
            RoomSpec(id: room("gallery"), title: "Gallery", column: 1, storey: 1, lamp: lamp()),
            RoomSpec(id: room("attic"), title: "Attic", column: 2, storey: 1,
                     props: [PropPlacement(parts: PropBuilder.chair(), at: [-0.6, 0, -1.4], yawDegrees: 20)], lamp: lamp()),
        ])
        let backWing = WingSpec(id: back, title: "Service Wing", origin: [0.6, 0, 0], columnWidths: [4, 4],
                                storeys: 2, rooms: [
            RoomSpec(id: room("kitchen"), title: "Kitchen", column: 0, storey: 0,
                     props: [chest("crate", at: [-1.1, 0, -1.2], yaw: 10)], lamp: lamp([0.6, 0, -0.2])),
            RoomSpec(id: room("pantry"), title: "Pantry", column: 1, storey: 0,
                     props: [PropPlacement(parts: PropBuilder.keyCabinet(), at: [0.4, 0, -1.6])], lamp: lamp()),
            RoomSpec(id: room("loft"), title: "Loft", column: 0, storey: 1, columnSpan: 2, lamp: lamp([1.2, 0, -0.2])),
        ])
        // Evidence: one of each form, spread on the floors; two hidden in the chests.
        let spots: [(EvidenceForm, String, SIMD3<Float>, String?)] = [
            (.ledger, "hall", [0.9, 0, 0.9], nil), (.ticket, "parlour", [-0.9, 0, 0.6], nil),
            (.memo, "study", [-0.9, 0, 0.2], nil), (.clipboard, "library", [0.6, 0, 0.8], nil),
            (.keyTag, "kitchen", [-1.1, 0.05, -1.2], "crate"), (.photo, "library", [-1.1, 0.05, -0.9], "chest"),
            (.envelope, "gallery", [-0.9, 0, -0.6], nil), (.tool, "attic", [0.5, 0, 0.6], nil),
            (.label, "pantry", [-0.8, 0, 0.6], nil), (.register, "pantry", [0.9, 0, 0.7], nil),
            (.tube, "loft", [1.6, 0, -0.6], nil), (.displayCase, "parlour", [0.9, 0, 1.1], nil),
        ]
        let evidence = spots.map { form, r, at, hidden in
            EvidencePlacement(id: item(form), form: form, room: room(r), at: at, concealedIn: hidden)
        }
        return DioramaSpec(caseID: caseID, plinthTitle: "Kit House & Yard", theme: .auction,
                           envelope: DioramaEnvelope(), wings: [frontWing, backWing], figures: looks,
                           evidence: evidence,
                           prize: PrizeSpec(name: "The Test Prize", parts: PropBuilder.lens(), homeRoom: room("parlour"),
                                            home: [-0.4, 1.0, -1.4], hidingRoom: room("kitchen"), hiddenIn: "crate"),
                           briefingRoom: room("hall"))
    }

    /// A case with the fixture's suspects and evidence, cloned from The Halley Lens.
    static func caseFile(filePath: String = #filePath) throws -> CaseFile {
        var c = try EngineFixtures.shippedHalley(filePath: filePath)
        let base = c.suspects
        c.id = caseID
        c.suspects = looks.enumerated().map { i, f in
            var s = base[i % base.count]
            s.id = f.look.suspect
            return s
        }
        let template = c.evidence[0]
        c.evidence = EvidenceForm.allCases.map { form in
            var e = template
            e.id = item(form)
            e.title = form.rawValue
            return e
        }
        return c
    }

    struct BuildFailed: Error {}

    static func blueprint() throws -> SceneBlueprint {
        guard let built = DioramaBuilder.blueprint(for: spec(), caseFile: try caseFile()) else { throw BuildFailed() }
        return built
    }
}
