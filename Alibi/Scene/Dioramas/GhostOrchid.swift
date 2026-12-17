// Scene/Dioramas/GhostOrchid.swift
// The Ghost Orchid: Thornfield Botanic Garden on the eve of the Midsummer Show (PLAN-GAME 3, case 4), as a
// `DioramaSpec`. Two wings on one plinth (docs/specs/DIO-orchid.md):
// - the glasshouses: the Palm House, the Orchid Room and the Gallery under stepped glass arches; the Boiler Room
//   under the Palm House and the sunken Fernery under the other two;
// - the lodge: the Potting Shed and the Seed Office, with the Judges' Room above, joined to the Gallery by a
//   glazed link at the upper storey (the route of judges' pass key 2).
// Room IDs, suspects, item rooms, containers and the prize are the content's, verbatim. Owned by DIO-orchid.
import Foundation
import simd

extension DioramaCatalog {
    static func ghostOrchid() -> DioramaSpec? { GhostOrchidDiorama.spec() }
}

enum GhostOrchidDiorama {
    typealias Props = GhostOrchidProps
    typealias P = Palette

    static let caseID = "ghost-orchid"
    static let glasshouseID = WingID("glasshouse")
    static let lodgeID = WingID("lodge")

    /// The case's rooms (kept in this namespace: other dioramas have rooms with the same names).
    enum Room {
        static let palmHouse = RoomID("palmHouse")
        static let orchidRoom = RoomID("orchidRoom")
        static let fernery = RoomID("fernery")
        static let gallery = RoomID("gallery")
        static let boilerRoom = RoomID("boilerRoom")
        static let pottingShed = RoomID("pottingShed")
        static let seedOffice = RoomID("seedOffice")
        static let judgesRoom = RoomID("judgesRoom")

        static let glasshouse = [palmHouse, orchidRoom, fernery, gallery, boilerRoom]
        static let lodge = [pottingShed, seedOffice, judgesRoom]
    }

    /// Container IDs (`OpeningSpec.id`), as the content's staging names them.
    enum Container {
        static let judgesCoat = "judgesCoat"
        static let galleryPlanter = "galleryPlanter"
        static let pottingSack = "pottingSack"
        static let coldFrame = "coldFrame"
    }

    static func ev(_ s: String) -> EvidenceID { EvidenceID(rawValue: s) }
    static func who(_ s: String) -> SuspectID { SuspectID(rawValue: s) }

    static let lampIntensity: Float = 9_000

    static let glasshouseShape = WingSpec(id: glasshouseID, title: "The Glasshouses", origin: [-12.4, 0, 0],
                                          columnWidths: [4.3, 4.1, 3.6], storeys: 2, rooms: [])
    static let lodgeShape = WingSpec(id: lodgeID, title: "The Lodge", origin: [1.0, 0, 0], columnWidths: [4.0, 3.4],
                                     storeys: 2, rooms: [])

    /// The spec, made once: `DioramaCatalog.hasDiorama` asks for it whenever the case list is drawn.
    static func spec() -> DioramaSpec { cached }
    private static let cached = makeSpec()

    static func makeSpec() -> DioramaSpec {
        var glasshouse = glasshouseShape
        glasshouse.rooms = [palmHouse(), orchidRoom(), fernery(), gallery(), boilerRoom()]
        var lodge = lodgeShape
        lodge.rooms = [pottingShed(), seedOffice(), judgesRoom()]
        return DioramaSpec(
            caseID: caseID, plinthTitle: "Thornfield Garden", theme: .glasshouse,
            envelope: GhostOrchidEnvelope.envelope(), wings: [glasshouse, lodge], figures: figures(),
            evidence: evidence(),
            prize: PrizeSpec(name: "The Ghost Orchid", parts: Props.prize(), homeRoom: Room.orchidRoom,
                             home: prizeHome, hidingRoom: Room.pottingShed, hiddenIn: Container.coldFrame,
                             display: [0.46, Props.prizeHeight + 0.1, 0.46]),
            briefingRoom: Room.orchidRoom)
    }

    // MARK: Shared pieces

    /// Interior half-width of a room on a wing's grid.
    static func halfWidth(_ wing: WingSpec, column: Int, span: Int = 1) -> Float {
        wing.interior(column: column, span: span).width / 2
    }

    /// Glazing for each back opening, set into the wall's thickness.
    static func glazed(_ openings: [RoomBuilder.Opening], bays: Int) -> [PropPlacement] {
        openings.map { o in
            PropPlacement(parts: Props.glazing(width: o.width, height: o.height, bays: bays),
                          at: [o.center, o.bottom + o.height / 2, RoomBuilder.backFace - 0.075])
        }
    }

    /// Glazing for a side-wall opening (`opening.center` runs along z), on the left or right wall.
    static func glazedSide(_ o: RoomBuilder.Opening, halfWidth: Float, right: Bool, bays: Int) -> PropPlacement {
        PropPlacement(parts: Props.glazing(width: o.width, height: o.height, bays: bays),
                      at: [(right ? 1 : -1) * (halfWidth + 0.075), o.bottom + o.height / 2, o.center], yawDegrees: 90)
    }

    /// A timber frame for a doorway in a side wall.
    static func doorway(_ o: RoomBuilder.Opening, halfWidth: Float, right: Bool) -> PropPlacement {
        PropPlacement(parts: Props.doorFrame(width: o.width, height: o.height),
                      at: [(right ? 1 : -1) * (halfWidth + 0.075), o.bottom, o.center], yawDegrees: 90)
    }

    static func pipes(halfWidth: Float) -> PropPlacement {
        PropPlacement(parts: Props.heatingPipes(length: 2 * halfWidth - 0.3), at: [0, 0, RoomBuilder.backFace])
    }

    /// A doorway in a partition, wide enough to see through to the next room.
    static let partitionDoor = RoomBuilder.Opening(center: 0.75, bottom: 0, width: 1.0, height: 2.3)
    /// The doors either end of the link (Reyes's route from the judges' room to the gallery).
    static let linkDoor = RoomBuilder.Opening(center: -1.2, bottom: 0, width: 1.0, height: 2.2)

    // MARK: The glasshouses

    static let palmBench = SIMD3<Float>(0.2, 0, -1.85)

    /// Two palms reaching into the tallest arch, a slatted bench with Mrs Quill's pass stub, ferns in pots.
    static func palmHouse() -> RoomSpec {
        let h = halfWidth(glasshouseShape, column: 0)
        let back: [RoomBuilder.Opening] = [.init(center: -0.95, bottom: 0.55, width: 1.45, height: 2.0),
                                           .init(center: 1.0, bottom: 0.55, width: 1.45, height: 2.0)]
        let side = RoomBuilder.Opening(center: -0.4, bottom: 0.55, width: 1.8, height: 2.0)
        var props = glazed(back, bays: 4)
        props += [
            glazedSide(side, halfWidth: h, right: false, bays: 4),
            pipes(halfWidth: h),
            PropPlacement(parts: Props.palm(height: 3.75, spread: 1.25, fronds: 11, seed: 3), at: [-1.05, 0, -1.45]),
            PropPlacement(parts: Props.palm(height: 2.5, spread: 0.95, fronds: 8, lean: -0.1, seed: 5),
                          at: [1.35, 0, -1.55], yawDegrees: 40),
            PropPlacement(parts: Props.gardenBench(width: 1.15), at: palmBench),
            PropPlacement(parts: Props.fernClump(radius: 0.3, seed: 7, inPot: true), at: [1.55, 0, 0.95]),
            PropPlacement(parts: Props.fernClump(radius: 0.26, seed: 8, inPot: true), at: [-1.6, 0, 1.15]),
        ]
        return RoomSpec(
            id: Room.palmHouse, title: "Palm House", column: 0, storey: 1,
            shell: ShellSpec(backOpenings: back, leftWindows: [side]), props: props,
            lamp: LampPlacement(lamp: PropBuilder.floorLamp(), at: [1.0, 0, -0.7], intensity: lampIntensity),
            anchors: ["figure": [-0.35, 0, 0.55], "evidence0": palmBench + [0.25, Props.benchSeat, 0.05],
                      "evidence1": [0.5, 0, 1.15]])
    }

    static let standAt = SIMD3<Float>(0.05, 0, -0.35)
    /// Where the true orchid stands on display: centred over the stand's pedestal.
    static let prizeHome = standAt + Props.standPrizeSpot + [0, Props.prizeHeight / 2 - 0.04, 0]
    static let lookalikeAt = standAt + [-0.45, Props.standStepTop, -0.05]

    /// Tiered staging of show orchids along the glazed back, the Best in Show stand under the hero light with its
    /// rope, and the common lookalike set aside on the stand's step beside its green-ink label.
    static func orchidRoom() -> RoomSpec {
        let h = halfWidth(glasshouseShape, column: 1)
        let back: [RoomBuilder.Opening] = [.init(center: 0, bottom: 0.9, width: 3.0, height: 1.75)]
        var props = glazed(back, bays: 6)
        props += [
            pipes(halfWidth: h),
            doorway(partitionDoor, halfWidth: h, right: false),
            PropPlacement(parts: Props.staging(width: 3.3, depth: 0.95, tiers: 3, firstTop: 0.62, step: 0.22,
                                               orchids: true, seed: 21), at: [0, 0, -1.82]),
            PropPlacement(parts: Props.showStand(), at: standAt),
            PropPlacement(parts: PropBuilder.velvetRope(radius: 0.95), at: standAt),
            PropPlacement(parts: Props.orchid(potMaterial: Props.terracotta, flowers: 2, scale: 0.9, seed: 13),
                          at: lookalikeAt, yawDegrees: 25),
        ]
        return RoomSpec(
            id: Room.orchidRoom, title: "Orchid Room", column: 1, storey: 1,
            shell: ShellSpec(backOpenings: back, leftWindows: [partitionDoor]), props: props,
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: 3.4, drop: 1.0), at: [0.05, 0, 0.55],
                                intensity: lampIntensity),
            anchors: ["figure": [1.35, 0, 1.0], "evidence0": lookalikeAt + [0.07, 0, 0.27],
                      "evidence1": [-1.2, 0, 1.15], "prize": standAt + Props.standPrizeSpot])
    }

    static let ferneryBench = SIMD3<Float>(1.35, 0, -0.95)
    static let ferneryBenchTop: Float = 0.75

    /// The sunken fernery under the orchid room and the gallery: two tree ferns, rockwork planted with ferns,
    /// a fern bench with the decoy seed packet, Tansy Webb with her watering can.
    static func fernery() -> RoomSpec {
        let h = halfWidth(glasshouseShape, column: 1, span: 2)
        let back: [RoomBuilder.Opening] = [.init(center: -1.6, bottom: 0.8, width: 1.8, height: 1.65),
                                           .init(center: 2.3, bottom: 0.8, width: 1.6, height: 1.65)]
        let side = RoomBuilder.Opening(center: -0.4, bottom: 0.8, width: 1.4, height: 1.65)
        var props = glazed(back, bays: 4)
        props += [
            glazedSide(side, halfWidth: h, right: true, bays: 3),
            pipes(halfWidth: h),
            PropPlacement(parts: Props.treeFern(height: 2.15, seed: 31), at: [-2.65, 0, -1.45]),
            PropPlacement(parts: Props.treeFern(height: 1.75, seed: 33), at: [-0.2, 0, -1.75], yawDegrees: 30),
            PropPlacement(parts: Props.rockwork(seed: 35), at: [0.95, 0, -1.9]),
            PropPlacement(parts: Props.staging(width: 1.5, depth: 0.55, tiers: 1, firstTop: ferneryBenchTop, step: 0,
                                               orchids: false, seed: 37, clearCentre: 0.4), at: ferneryBench),
            PropPlacement(parts: Props.pool(width: 1.2, depth: 0.8), at: [2.2, 0, 0.75]),
            PropPlacement(parts: Props.fernClump(radius: 0.34, seed: 39), at: [3.1, 0, -0.35]),
            PropPlacement(parts: Props.fernClump(radius: 0.3, seed: 38), at: [0.35, 0, 1.75]),
            PropPlacement(parts: Props.fernClump(radius: 0.28, seed: 36), at: [-3.0, 0, -0.3]),
            PropPlacement(parts: Props.fernClump(radius: 0.3, seed: 40, inPot: true), at: [-3.1, 0, 1.0]),
        ]
        return RoomSpec(
            id: Room.fernery, title: "Fernery", column: 1, storey: 0, columnSpan: 2,
            shell: ShellSpec(backOpenings: back, rightWindows: [side]), props: props,
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.6), at: [-0.9, 0, 0.1],
                                intensity: lampIntensity),
            anchors: ["figure": [-1.25, 0, 0.7], "evidence0": ferneryBench + [-0.05, ferneryBenchTop, 0.05],
                      "evidence1": [1.0, 0, 1.0]])
    }

    static let planterAt = SIMD3<Float>(-0.4, 0, -1.85)
    static let trowelAt = SIMD3<Float>(0.55, 0, 0.75)

    /// The walkway the judge crossed: an iron railing along the open front, the moss planter where the pen was
    /// pushed, a hanging basket, the pane Tansy cracked, the doors to the orchid room and to the lodge.
    static func gallery() -> RoomSpec {
        let h = halfWidth(glasshouseShape, column: 2)
        let back: [RoomBuilder.Opening] = [.init(center: 0.1, bottom: 0.55, width: 2.3, height: 2.0)]
        let moss = Props.mossMat()
        let planter = PropPlacement(
            parts: Props.planterTrough(), at: planterAt,
            opening: OpeningSpec(id: Container.galleryPlanter, title: "the gallery planter", moving: moss,
                                 pivot: [0, Props.planterSoil + 0.05, -0.16], openOffset: [0, 0.05, -0.02],
                                 openEulerDegrees: [-62, 0, 0]))
        var props = glazed(back, bays: 5)
        props += [
            doorway(partitionDoor, halfWidth: h, right: false),
            doorway(linkDoor, halfWidth: h, right: true),
            PropPlacement(parts: Props.ironRailing(from: -h + 0.04, to: h - 0.04), at: [0, 0, 2.3]),
            planter,
            PropPlacement(parts: Props.brokenPane(), at: [0.95, 0, -1.55]),
            PropPlacement(parts: Props.hangingBasket(ceiling: 3.3, drop: 0.95, seed: 45), at: [1.0, 0, 0.0]),
            PropPlacement(parts: Props.fernClump(radius: 0.26, seed: 47, inPot: true), at: [1.25, 0, -1.85]),
        ]
        return RoomSpec(
            id: Room.gallery, title: "Gallery", column: 2, storey: 1,
            shell: ShellSpec(backOpenings: back, leftWindows: [partitionDoor], rightWindows: [linkDoor]), props: props,
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: 3.3, drop: 0.95), at: [-0.45, 0, 0.35],
                                intensity: lampIntensity),
            anchors: ["figure": [-0.75, 0, 0.95], "evidence0": trowelAt, "evidence1": planterAt + [0, Props.planterSoil, 0]])
    }

    static let boilerAt = SIMD3<Float>(-0.45, 0, -1.4)
    static let logDeskAt = SIMD3<Float>(1.35, 0, -1.35)

    /// Under the palm house: the boiler with its glowing fire door, the flue to the chimney, coal, the speaking
    /// tube Mr Osei called up, the log desk; Bram Osei with his lantern and keys.
    static func boilerRoom() -> RoomSpec {
        RoomSpec(
            id: Room.boilerRoom, title: "Boiler Room", column: 0, storey: 0,
            props: [
                PropPlacement(parts: Props.boiler(), at: boilerAt),
                PropPlacement(parts: Props.coalHeap(seed: 51), at: [-1.5, 0, 0.1]),
                PropPlacement(parts: Props.speakingTube(height: RoomBuilder.height), at: [0.6, 0, RoomBuilder.backFace]),
                PropPlacement(parts: Props.logDesk(), at: logDeskAt, yawDegrees: -8),
                PropPlacement(parts: Props.heatingPipes(length: 1.4), at: [1.25, 0, RoomBuilder.backFace]),
            ],
            lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [1.45, 2.05, RoomBuilder.backFace], intensity: lampIntensity),
            anchors: ["figure": [0.45, 0, 0.6], "evidence0": logDeskAt + [0, Props.logDeskTop, 0.04],
                      "evidence1": [1.3, 0, 0.9]])
    }

    // MARK: The lodge

    static let pottingBenchAt = SIMD3<Float>(0.45, 0, -1.95)
    static let sackAt = SIMD3<Float>(0.85, Props.pottingBenchTop, -1.9)
    static let coldFrameAt = SIMD3<Float>(-0.85, 0, -0.45)

    /// The potting bench with the sack over the pot ring, the cold frame where the orchid is hidden, tools on
    /// the wall, stacked pots.
    static func pottingShed() -> RoomSpec {
        let h = halfWidth(lodgeShape, column: 0)
        let back = RoomBuilder.Opening(center: 0.55, bottom: 1.25, width: 1.1, height: 0.9)
        let side = RoomBuilder.Opening(center: -0.5, bottom: 1.0, width: 0.9, height: 1.1)
        let f = Props.coldFrameSize
        var lid = Parts()
        lid.append(Props.coldFrameLid(), at: [0, f.y, -f.z / 2])
        let frame = PropPlacement(
            parts: Props.coldFrame(), at: coldFrameAt,
            opening: OpeningSpec(id: Container.coldFrame, title: "the cold frame", moving: lid, pivot: [0, f.y, -f.z / 2],
                                 openOffset: [0, 0.02, 0], openEulerDegrees: [-62, 0, 0]))
        let sack = PropPlacement(
            parts: Props.compostPatch(), at: sackAt,
            opening: OpeningSpec(id: Container.pottingSack, title: "the sack on the potting bench", moving: Props.sack(),
                                 pivot: [0.25, 0, 0], openOffset: [0.1, 0.18, 0.06], openEulerDegrees: [0, 0, -35]))
        return RoomSpec(
            id: Room.pottingShed, title: "Potting Shed", column: 0, storey: 0,
            shell: ShellSpec(backOpenings: [back], leftWindows: [side]),
            props: [
                PropPlacement(parts: PropBuilder.window(width: back.width, height: back.height),
                              at: [back.center, back.bottom + back.height / 2, RoomBuilder.backFace - 0.075]),
                PropPlacement(parts: PropBuilder.window(width: side.width, height: side.height),
                              at: [-h - 0.075, side.bottom + side.height / 2, side.center], yawDegrees: 90),
                PropPlacement(parts: Props.pottingBench(width: 2.0, depth: 0.65), at: pottingBenchAt),
                sack,
                frame,
                PropPlacement(parts: Props.toolRack(width: 0.9), at: [-1.25, 0, RoomBuilder.backFace]),
                PropPlacement(parts: Props.potStack(count: 5), at: [1.45, 0, 0.75]),
                PropPlacement(parts: Props.potStack(count: 3), at: [1.2, 0, 1.15], yawDegrees: 30),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.6), at: [0.15, 0, -0.45],
                                intensity: lampIntensity),
            anchors: ["figure": [0.45, 0, 0.7], "evidence0": [0.1, 0, 1.3],
                      "evidence1": sackAt + [0, Props.compostTop, 0], "hide": coldFrameAt])
    }

    static let seedDeskAt = SIMD3<Float>(-0.6, 0, -1.45)

    /// The seed cabinet of labelled drawers, the clerk's desk under the window, seed heads drying on a rail.
    static func seedOffice() -> RoomSpec {
        let h = halfWidth(lodgeShape, column: 1)
        let back = RoomBuilder.Opening(center: -0.6, bottom: 1.1, width: 0.9, height: 1.1)
        let side = RoomBuilder.Opening(center: -0.4, bottom: 1.1, width: 0.9, height: 1.1)
        return RoomSpec(
            id: Room.seedOffice, title: "Seed Office", column: 1, storey: 0,
            shell: ShellSpec(backOpenings: [back], rightWindows: [side]),
            props: [
                PropPlacement(parts: PropBuilder.window(width: back.width, height: back.height),
                              at: [back.center, back.bottom + back.height / 2, RoomBuilder.backFace - 0.075]),
                PropPlacement(parts: PropBuilder.window(width: side.width, height: side.height),
                              at: [h + 0.075, side.bottom + side.height / 2, side.center], yawDegrees: 90),
                PropPlacement(parts: Props.seedCabinet(width: 1.1, height: 1.7), at: [0.85, 0, -2.12]),
                PropPlacement(parts: PropBuilder.desk(width: 1.2), at: seedDeskAt),
                PropPlacement(parts: PropBuilder.chair(), at: seedDeskAt + [0.05, 0, 0.62], yawDegrees: 172),
                PropPlacement(parts: Props.dryingBunches(width: 1.1, height: 2.5, seed: 61),
                              at: [0.85, 0, RoomBuilder.backFace]),
                PropPlacement(parts: Props.seedSacks(), at: [1.0, 0, 1.15], yawDegrees: -20),
            ],
            lamp: LampPlacement(lamp: PropBuilder.deskLamp(), at: seedDeskAt + [0.42, PropBuilder.deskTop, -0.12],
                                yawDegrees: -30, intensity: lampIntensity),
            anchors: ["figure": [0.45, 0, 0.6], "evidence0": seedDeskAt + [-0.05, PropBuilder.deskTop + 0.01, 0.05],
                      "evidence1": [-0.6, 0, 1.2]])
    }

    static let tableAt = SIMD3<Float>(-0.7, 0, -0.55)
    static let sideTableAt = SIMD3<Float>(-2.85, 0, -1.75)
    static let coatStandAt = SIMD3<Float>(2.85, 0, -1.6)

    /// The judges' long table with Dr. Reyes's scoring sheets, the fireplace and its rosette board, the key board
    /// with pass key 2's hook empty and the register beneath it, his coat on the stand; Dr. Reyes.
    static func judgesRoom() -> RoomSpec {
        let h = halfWidth(lodgeShape, column: 0, span: 2)
        let back: [RoomBuilder.Opening] = [.init(center: -2.0, bottom: 1.0, width: 1.0, height: 1.3),
                                           .init(center: 2.1, bottom: 1.0, width: 1.0, height: 1.3)]
        let side = RoomBuilder.Opening(center: -0.3, bottom: 1.0, width: 0.9, height: 1.2)
        var props = back.map { o in
            PropPlacement(parts: PropBuilder.window(width: o.width, height: o.height),
                          at: [o.center, o.bottom + o.height / 2, RoomBuilder.backFace - 0.075])
        }
        var stand = Props.coatStand()
        stand.append(Props.coatBody())
        let coat = PropPlacement(
            parts: stand, at: coatStandAt,
            opening: OpeningSpec(id: Container.judgesCoat, title: "Dr. Reyes's coat", moving: Props.coatFront(),
                                 pivot: [-Props.coatWidth / 2, Props.coatHookY - 0.55, Props.coatFrontZ],
                                 openEulerDegrees: [0, -105, 0]))
        props += [
            PropPlacement(parts: PropBuilder.window(width: side.width, height: side.height),
                          at: [h + 0.075, side.bottom + side.height / 2, side.center], yawDegrees: 90),
            doorway(linkDoor, halfWidth: h, right: false),
            PropPlacement(parts: Props.fireplace(width: 1.3), at: [0.05, 0, RoomBuilder.backFace]),
            PropPlacement(parts: Props.judgesTable(width: 2.5, depth: 0.9), at: tableAt),
            PropPlacement(parts: PropBuilder.chair(), at: tableAt + [-0.8, 0, -0.72]),
            PropPlacement(parts: PropBuilder.chair(), at: tableAt + [0.0, 0, -0.72]),
            PropPlacement(parts: PropBuilder.chair(), at: tableAt + [0.8, 0, -0.72], yawDegrees: -10),
            PropPlacement(parts: Props.sideTable(width: 0.7, depth: 0.5), at: sideTableAt),
            PropPlacement(parts: Props.keyBoard(), at: [sideTableAt.x, 1.55, RoomBuilder.backFace]),
            coat,
        ]
        return RoomSpec(
            id: Room.judgesRoom, title: "Judges' Room", column: 0, storey: 1, columnSpan: 2,
            shell: ShellSpec(backOpenings: back, leftWindows: [linkDoor], rightWindows: [side]), props: props,
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: 3.2, drop: 0.95), at: tableAt + [0, 0, 0.05],
                                intensity: lampIntensity),
            anchors: ["figure": [1.35, 0, 0.6], "evidence0": tableAt + [0.45, Props.tableTop, 0.1],
                      "evidence1": sideTableAt + [0, Props.sideTableTop, 0.03], "evidence2": [-1.9, 0, 1.2]])
    }

    // MARK: People and things

    static func figures() -> [FigurePlacement] {
        [
            FigurePlacement(look: FigureLook(suspect: who("reyes"), build: .tall, heightScale: 1.04, coat: .coat6,
                                             skin: .skinLight, hair: .slick, accessory: .waistcoat,
                                             handProp: .clipboard, habit: .checkWatch),
                            room: Room.judgesRoom, feet: [1.35, 0, 0.6], yawDegrees: -15),
            FigurePlacement(look: FigureLook(suspect: who("webb"), build: .slight, heightScale: 0.96, coat: .coat2,
                                             skin: .skinMid, hair: .headscarf, accessory: .apron,
                                             handProp: .wateringCan, habit: .wringHands),
                            room: Room.fernery, feet: [-1.25, 0, 0.7], yawDegrees: 12),
            FigurePlacement(look: FigureLook(suspect: who("osei"), build: .broad, coat: .coat1, skin: .skinDeep,
                                             hair: .flatCap, accessory: .beltAndKeys, handProp: .lantern, habit: .keys),
                            room: Room.boilerRoom, feet: [0.45, 0, 0.6], yawDegrees: -20),
            FigurePlacement(look: FigureLook(suspect: who("quill"), build: .stout, coat: .coat3, skin: .skinLight,
                                             hair: .bun, accessory: .shawl, handProp: .none, habit: .smoothHair),
                            room: Room.palmHouse, feet: [-0.35, 0, 0.55], yawDegrees: 15),
        ]
    }

    static func evidence() -> [EvidencePlacement] {
        [
            EvidencePlacement(id: ev("bench-label"), form: .label, room: Room.orchidRoom,
                              at: lookalikeAt + [0.07, 0, 0.27], yawDegrees: -12),
            EvidencePlacement(id: ev("boiler-log"), form: .ledger, room: Room.boilerRoom,
                              at: logDeskAt + [0, Props.logDeskTop, 0.04], yawDegrees: -14),
            EvidencePlacement(id: ev("share-cert"), form: .envelope, room: Room.judgesRoom,
                              at: coatStandAt + [0, Props.coatPocketY, Props.coatPocketZ],
                              concealedIn: Container.judgesCoat),
            EvidencePlacement(id: ev("key-register"), form: .register, room: Room.judgesRoom,
                              at: sideTableAt + [0, Props.sideTableTop, 0.03], yawDegrees: 6),
            EvidencePlacement(id: ev("scoring-sheets"), form: .clipboard, room: Room.judgesRoom,
                              at: tableAt + [0.45, Props.tableTop + 0.012, 0.1], yawDegrees: 10),
            EvidencePlacement(id: ev("pass-stub"), form: .ticket, room: Room.palmHouse,
                              at: palmBench + [0.25, Props.benchSeat, 0.05]),
            EvidencePlacement(id: ev("pot-ring"), form: .tool, room: Room.pottingShed,
                              at: sackAt + [0, Props.compostTop, 0], concealedIn: Container.pottingSack,
                              parts: Props.potRing(), scale: 1.25),
            EvidencePlacement(id: ev("pen"), form: .tool, room: Room.gallery,
                              at: planterAt + [0, Props.planterSoil, 0.02], yawDegrees: 20,
                              concealedIn: Container.galleryPlanter),
            EvidencePlacement(id: ev("seed-packet"), form: .envelope, room: Room.fernery,
                              at: ferneryBench + [-0.05, ferneryBenchTop, 0.05], yawDegrees: -18),
            EvidencePlacement(id: ev("trowel"), form: .tool, room: Room.gallery, at: trowelAt, yawDegrees: 35),
        ]
    }
}
