// Scene/Dioramas/PromptBook.swift
// The Prompt Book: the Orpheum Theatre on opening night, cut through the proscenium (docs/specs/DIO-prompt.md).
// One wing of three columns and two storeys: the fly gallery, the stage and the producer's office above; the
// prop store, the trap room and the dressing rooms below. Owned by DIO-prompt. Props are in
// `Scene/Kit/Props/PromptBookProps.swift`, the envelope in `Scene/Kit/Envelopes/PromptBookEnvelope.swift`, the
// theme in `Scene/Kit/Palette+PromptBook.swift`.
import Foundation
import simd

extension DioramaCatalog {
    static func promptBook() -> DioramaSpec? { PromptBookDiorama.spec() }
}

enum PromptBookDiorama {
    typealias Props = PromptBookProps

    static let caseID = "prompt-book"
    static let wingID = WingID("orpheum")

    // Rooms, verbatim from the case's content.
    static let stage = RoomID("stage")
    static let flyGallery = RoomID("flyGallery")
    static let producersOffice = RoomID("producersOffice")
    static let propStore = RoomID("propStore")
    static let trapRoom = RoomID("trapRoom")
    static let dressingRooms = RoomID("dressingRooms")

    // Containers (`OpeningSpec.id`).
    static let deskDrawer = "producersDesk"
    static let overcoat = "overcoat"
    static let harpCase = "harpCase"

    static let lampIntensity: Float = 9_000

    static func ev(_ s: String) -> EvidenceID { EvidenceID(rawValue: s) }
    static func who(_ s: String) -> SuspectID { SuspectID(rawValue: s) }

    /// Gallery and office, stage, office and dressing rooms: 3.4, 5.6 and 3.4 m, centred on x 0.
    static let wingShape = WingSpec(id: wingID, title: "The Orpheum Theatre", origin: [-6.2, 0, 0],
                                    columnWidths: [3.4, 5.6, 3.4], storeys: 2, rooms: [])

    static func spec() -> DioramaSpec {
        var wing = wingShape
        wing.rooms = [stageRoom(), flyGalleryRoom(), officeRoom(), propStoreRoom(), trapRoomRoom(), dressingRoomsRoom()]
        return DioramaSpec(
            caseID: caseID, plinthTitle: "The Orpheum Theatre", theme: .theatre,
            envelope: PromptBookEnvelope.envelope(), wings: [wing], figures: figures(), evidence: evidence(),
            prize: PrizeSpec(name: "The prompt book", parts: Props.promptBook(), homeRoom: stage, home: prizeHome,
                             hidingRoom: trapRoom, hiddenIn: harpCase, display: prizeDisplay),
            briefingRoom: stage)
    }

    static func halfWidth(column: Int) -> Float { wingShape.interior(column: column).width / 2 }

    // MARK: Stage

    static let promptDeskAt = SIMD3<Float>(-1.75, 0, -0.25)
    static let ticketStubAt = SIMD3<Float>(-1.0, 0, 0.8)
    static let larkAt = SIMD3<Float>(0.95, 0, 0.55)
    static let trapAt = SIMD3<Float>(0, 0, 0.2)
    static let trapSize: Float = 1.0
    /// The display volume over the prompt desk. The stage shows the prize at its centre plus a tenth of its
    /// height, so the centre is set for the book to lie on the desk's top.
    static let prizeDisplay = SIMD3<Float>(0.5, 0.3, 0.42)
    static let prizeHome = promptDeskAt
        + [0, Props.promptDeskTop + Props.promptBookSize.y / 2 - prizeDisplay.y * 0.1, 0]

    /// The backcloth, the lamppost and bench of the set, the prompt desk in the prompt corner, the trap, the
    /// footlights. An opening in the left partition lets the fly gallery look down on the stage.
    static func stageRoom() -> RoomSpec {
        RoomSpec(
            id: stage, title: "Stage", column: 1, storey: 1,
            shell: ShellSpec(leftWindows: [.init(center: -0.6, bottom: 1.3, width: 2.4, height: 1.2)]),
            props: [
                PropPlacement(parts: Props.backcloth(width: 4.9, height: 2.45), at: [0, 0, RoomBuilder.backFace]),
                PropPlacement(parts: PromptBookProps.setBench(width: 1.2), at: [0.45, 0, -1.45]),
                PropPlacement(parts: Props.trapDoor(size: trapSize), at: trapAt),
                PropPlacement(parts: Props.footlights(width: 4.7, count: 9), at: [0, 0, 2.27]),
            ],
            lamp: LampPlacement(lamp: Props.lamppost(), at: [2.0, 0, -1.3], intensity: lampIntensity),
            anchors: ["figure": larkAt, "evidence0": promptDeskAt, "evidence1": ticketStubAt, "prize": prizeHome])
    }

    // MARK: Fly gallery

    static let deckTop: Float = 1.1
    static let callSheetAt = SIMD3<Float>(0.75, deckTop, 0.55)

    /// The raised deck along the stage wall with its railing and ladder, the pin rail and its lines, sandbags,
    /// a rope coil and a window.
    static func flyGalleryRoom() -> RoomSpec {
        let half = halfWidth(column: 0)
        let back = RoomBuilder.backFace
        let deckX0: Float = 0.2, deckZ1: Float = 1.35
        return RoomSpec(
            id: flyGallery, title: "Fly Gallery", column: 0, storey: 1,
            shell: ShellSpec(leftWindows: [.init(center: -0.4, bottom: 1.2, width: 0.8, height: 1.1)]),
            props: [
                PropPlacement(parts: Props.flyDeck(x0: deckX0, x1: half, z0: back, z1: deckZ1, top: deckTop), at: .zero),
                PropPlacement(parts: PropBuilder.railing([[deckX0 + 0.05, deckTop, back + 0.1],
                                                          [deckX0 + 0.05, deckTop, 0.35]], height: 0.9), at: .zero),
                PropPlacement(parts: PropBuilder.railing([[0.72, deckTop, deckZ1 - 0.06],
                                                          [half - 0.08, deckTop, deckZ1 - 0.06]], height: 0.9), at: .zero),
                PropPlacement(parts: Props.ladder(from: [-0.12, 0, 0.86], to: [deckX0 + 0.04, deckTop + 0.95, 0.86]),
                              at: .zero),
                PropPlacement(parts: Props.pinRail(x: half - 0.16, z0: back + 0.2, z1: 1.1, deck: deckTop,
                                                   railY: deckTop + 0.82, ropeTop: RoomBuilder.height - 0.02, lines: 7),
                              at: .zero),
                PropPlacement(parts: Props.sandbag(ropeTop: RoomBuilder.height - 0.02, bagBottom: 0.55),
                              at: [-1.05, 0, -1.6]),
                PropPlacement(parts: Props.sandbag(ropeTop: RoomBuilder.height - 0.02, bagBottom: 0.85),
                              at: [-0.62, 0, -1.95]),
                PropPlacement(parts: Props.ropeCoil(), at: [-1.0, 0, -0.45]),
                PropPlacement(parts: PropBuilder.window(width: 0.8, height: 1.1), at: [-half - 0.075, 1.75, -0.4],
                              yawDegrees: 90),
            ],
            lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [-0.75, 2.1, back], intensity: lampIntensity),
            anchors: ["figure": [-0.75, 0, 0.75], "evidence0": callSheetAt])
    }

    // MARK: Producer's office

    static let officeDeskAt = SIMD3<Float>(0.3, 0, -1.25)
    static let cashSheetAt = officeDeskAt + [-0.3, Props.producerDeskTop, 0.08]
    static let coverLetterAt = officeDeskAt + [Props.producerDeskPedestalX, Props.producerDrawerFloor, 0.0]
    static let marchettiAt = SIMD3<Float>(-0.45, 0, 0.7)

    /// The desk with its fall-front drawer, the chair, a desk lamp, playbills, a safe, the glazed door to the
    /// stage and a window.
    static func officeRoom() -> RoomSpec {
        let half = halfWidth(column: 2)
        let back = RoomBuilder.backFace
        let partition = wingShape.interior(column: 2).x0 - wingShape.boundaries[2]
        let door = RoomBuilder.Opening(center: -1.35, bottom: 0, width: 0.95, height: 2.15)
        let window = RoomBuilder.Opening(center: 0.55, bottom: 1.0, width: 0.9, height: 1.2)
        let desk = PropPlacement(
            parts: Props.producerDesk(), at: officeDeskAt,
            opening: OpeningSpec(id: deskDrawer, title: "the producer's desk drawer", moving: Props.producerDeskFront(),
                                 pivot: Props.producerDeskPivot, openOffset: [0, 0, 0.01],
                                 openEulerDegrees: [95, 0, 0]))
        return RoomSpec(
            id: producersOffice, title: "Producer's Office", column: 2, storey: 1,
            shell: ShellSpec(leftWindows: [door], rightWindows: [window]),
            props: [
                desk,
                PropPlacement(parts: PropBuilder.chair(), at: officeDeskAt + [0.05, 0, -0.72], yawDegrees: -6),
                PropPlacement(parts: Props.glassDoor(width: door.width, height: door.height),
                              at: [-half - partition / 2, 0, door.center], yawDegrees: 90),
                PropPlacement(parts: Props.playbill(), at: [-0.95, 1.6, back]),
                PropPlacement(parts: Props.playbill(width: 0.44, height: 0.62), at: [0.35, 1.72, back]),
                PropPlacement(parts: Props.safe(), at: [1.2, 0, -1.95], yawDegrees: -10),
                PropPlacement(parts: PropBuilder.window(width: window.width, height: window.height),
                              at: [half + 0.075, window.bottom + window.height / 2, window.center], yawDegrees: 90),
            ],
            lamp: LampPlacement(lamp: PropBuilder.deskLamp(), at: officeDeskAt + [0.5, Props.producerDeskTop, -0.16],
                                yawDegrees: -30, intensity: lampIntensity),
            anchors: ["figure": marchettiAt, "evidence0": cashSheetAt, "evidence1": coverLetterAt,
                      "hide": officeDeskAt])
    }

    // MARK: Prop store

    static let coatAt = SIMD3<Float>(-0.14, 0, RoomBuilder.backFace)
    static let keyTagAt = coatAt + [Props.coatPocket.x - 0.04, Props.coatPocketTop, Props.coatPocket.y]
    static let propTableAt = SIMD3<Float>(1.1, 0, 1.15)
    static let signOutSheetAt = propTableAt + [0, Props.propTableTop, 0]
    static let okaforAt = SIMD3<Float>(0.1, 0, 0.9)
    static let throneAt = SIMD3<Float>(-0.6, 0, 0.3)

    /// Prop shelves, the black overcoat on its hook, the key board with its empty hook, the back door wedged open,
    /// the half-painted throne on a dust sheet, paint pots, and the prop table by the front.
    static func propStoreRoom() -> RoomSpec {
        let back = RoomBuilder.backFace
        let coat = PropPlacement(
            parts: Props.overcoat(), at: coatAt,
            opening: OpeningSpec(id: overcoat, title: "the black overcoat on the hook", moving: Props.overcoatFront(),
                                 pivot: Props.overcoatPivot, openEulerDegrees: [0, 110, 0]))
        return RoomSpec(
            id: propStore, title: "Prop Store", column: 0, storey: 0,
            props: [
                PropPlacement(parts: Props.propShelves(width: 1.1, height: 2.3, seed: 17), at: [-1.0, 0, back]),
                coat,
                PropPlacement(parts: Props.keyBoard(), at: [0.38, 1.5, back]),
                PropPlacement(parts: Props.storeDoor(), at: [1.05, 0, back]),
                PropPlacement(parts: Props.dustSheet(width: 1.5, depth: 1.25), at: throneAt + [0.1, 0, 0.1], yawDegrees: 8),
                PropPlacement(parts: Props.throne(), at: throneAt, yawDegrees: 24),
                PropPlacement(parts: Props.paintPots(), at: [-0.88, 0.006, 0.98], yawDegrees: 20),
                PropPlacement(parts: Props.propTable(), at: propTableAt, yawDegrees: 90),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.62), at: [-0.7, 0, 0.75],
                                intensity: lampIntensity),
            anchors: ["figure": okaforAt, "evidence0": signOutSheetAt, "evidence1": keyTagAt, "hide": coatAt])
    }

    // MARK: Trap room

    static let harpCaseAt = SIMD3<Float>(1.55, 0, -0.85)

    /// The trap lift under the stage's trap, the harp case, scenery flats, crates, a rope coil and the joists;
    /// a doorway in the left partition to the prop store.
    static func trapRoomRoom() -> RoomSpec {
        let back = RoomBuilder.backFace
        let harp = PropPlacement(
            parts: Props.harpCase(), at: harpCaseAt, yawDegrees: -8,
            opening: OpeningSpec(id: harpCase, title: "the harp case", moving: Props.harpCaseLid(), pivot: Props.harpCasePivot,
                                 openOffset: [0, 0.02, -0.03], openEulerDegrees: [-100, 0, 0]))
        return RoomSpec(
            id: trapRoom, title: "Trap Room", column: 1, storey: 0,
            shell: ShellSpec(leftWindows: [.init(center: -0.75, bottom: 0, width: 0.9, height: 2.1)]),
            props: [
                PropPlacement(parts: Props.trapLift(size: trapSize, platform: 1.45, ceiling: RoomBuilder.height),
                              at: trapAt),
                harp,
                PropPlacement(parts: Props.sceneryFlats(), at: [-1.55, 0, back]),
                PropPlacement(parts: Props.crate([0.7, 0.55, 0.6]), at: [-2.0, 0, 1.0], yawDegrees: 6),
                PropPlacement(parts: Props.crate([0.5, 0.4, 0.45]), at: [-1.95, 0.55, 0.98], yawDegrees: -10),
                PropPlacement(parts: Props.ropeCoil(), at: [2.15, 0, 1.15]),
                PropPlacement(parts: Props.joists(at: [-2.1, -1.2, 1.2, 2.1], ceiling: RoomBuilder.height,
                                                  z0: back, z1: RoomBuilder.front - 0.05), at: .zero),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.55, shadeRadius: 0.2),
                                at: [1.65, 0, -0.2], intensity: lampIntensity),
            anchors: ["figure": [-0.95, 0, 1.35], "hide": harpCaseAt])
    }

    // MARK: Dressing rooms

    static let doorkeeperDeskAt = SIMD3<Float>(1.05, 0, -0.85)
    static let visitorBookAt = doorkeeperDeskAt + [0, Props.doorkeeperDeskTop, 0.02]
    static let valeAt = SIMD3<Float>(-0.35, 0, 0.75)

    /// The dressing table with its bulb-ringed mirrors and stools, the costume rail, the stage door ajar under its
    /// board, the doorkeeper's desk with the visitor book.
    static func dressingRoomsRoom() -> RoomSpec {
        let half = halfWidth(column: 2)
        let back = RoomBuilder.backFace
        let stageDoor = RoomBuilder.Opening(center: 1.0, bottom: 0, width: 1.0, height: 2.2)
        return RoomSpec(
            id: dressingRooms, title: "Dressing Rooms", column: 2, storey: 0,
            shell: ShellSpec(rightWindows: [stageDoor]),
            props: [
                PropPlacement(parts: Props.dressingTable(width: 2.2, mirrors: 2), at: [-0.38, 0, back]),
                PropPlacement(parts: Props.stool(), at: [-0.93, 0, -1.4]),
                PropPlacement(parts: Props.stool(), at: [0.17, 0, -1.35]),
                PropPlacement(parts: PropBuilder.coatRack(width: 1.1), at: [-half, 0, 0.6], yawDegrees: 90),
                PropPlacement(parts: Props.stageDoor(width: stageDoor.width, height: stageDoor.height),
                              at: [half + RoomBuilder.wallThickness / 2, 0, stageDoor.center], yawDegrees: -90),
                PropPlacement(parts: Props.doorkeeperDesk(), at: doorkeeperDeskAt),
            ],
            lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [1.2, 2.1, back], intensity: lampIntensity),
            anchors: ["figure": valeAt, "evidence0": visitorBookAt])
    }

    // MARK: People and things

    static func figures() -> [FigurePlacement] {
        [
            FigurePlacement(look: FigureLook(suspect: who("marchetti"), build: .stout, coat: .coat4, skin: .skinLight,
                                             hair: .bald, accessory: .waistcoat, handProp: .none, habit: .checkWatch),
                            room: producersOffice, feet: marchettiAt, yawDegrees: 14),
            FigurePlacement(look: FigureLook(suspect: who("okafor"), build: .short, heightScale: 0.97, coat: .coat5,
                                             skin: .skinDeep, hair: .headscarf, accessory: .apron, handProp: .brush,
                                             habit: .wringHands),
                            room: propStore, feet: okaforAt, yawDegrees: -18),
            FigurePlacement(look: FigureLook(suspect: who("vale"), build: .tall, heightScale: 1.04, coat: .coat3,
                                             skin: .skinMid, hair: .slick, accessory: .shirtAndBowTie,
                                             handProp: .lantern, habit: .bowTie),
                            room: dressingRooms, feet: valeAt, yawDegrees: 10),
            FigurePlacement(look: FigureLook(suspect: who("lark"), build: .slight, heightScale: 0.98, coat: .coat7,
                                             skin: .skinLight, hair: .bob, accessory: .shawl, handProp: .rolledChart,
                                             habit: .smoothHair),
                            room: stage, feet: larkAt, yawDegrees: -10),
        ]
    }

    /// Eight items: the prompt desk is bespoke (the prize's home); the rest use the kit's forms, the decoy
    /// included. The cover letter and the key tag are concealed.
    static func evidence() -> [EvidencePlacement] {
        [
            EvidencePlacement(id: ev("prompt-desk"), form: .displayCase, room: stage, at: promptDeskAt,
                              parts: Props.promptDesk()),
            EvidencePlacement(id: ev("ticket-stub"), form: .ticket, room: stage, at: ticketStubAt, yawDegrees: 20),
            EvidencePlacement(id: ev("call-sheet"), form: .memo, room: flyGallery, at: callSheetAt, yawDegrees: -12),
            EvidencePlacement(id: ev("cash-sheet"), form: .ledger, room: producersOffice, at: cashSheetAt, yawDegrees: -8),
            EvidencePlacement(id: ev("cover-letter"), form: .envelope, room: producersOffice, at: coverLetterAt,
                              yawDegrees: 6, concealedIn: deskDrawer),
            EvidencePlacement(id: ev("sign-out-sheet"), form: .clipboard, room: propStore, at: signOutSheetAt,
                              yawDegrees: 80),
            EvidencePlacement(id: ev("key-tag"), form: .keyTag, room: propStore, at: keyTagAt, yawDegrees: 0,
                              concealedIn: overcoat, scale: 1.1),
            EvidencePlacement(id: ev("visitor-book"), form: .register, room: dressingRooms, at: visitorBookAt),
        ]
    }
}
