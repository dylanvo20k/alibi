// Scene/Dioramas/FairweatherCup.swift
// The Fairweather Cup: Gull Rock Light in a storm, cut through from the front (docs/specs/DIO-fairweather.md).
// The game's first tall wing (decision D25): three columns, the boathouse and the kitchen at the foot and the
// tower beside them, four storeys high: the lamp store, the quarters, the watch room and the lantern room.
// Room IDs, suspects, item rooms, containers and the prize are the content's, verbatim. Owned by DIO-fairweather.
// Props are in `Scene/Kit/Props/FairweatherCupProps.swift`, the envelope in
// `Scene/Kit/Envelopes/FairweatherCupEnvelope.swift`, the theme in `Scene/Kit/Palette+FairweatherCup.swift`.
import Foundation
import simd

extension DioramaCatalog {
    static func fairweatherCup() -> DioramaSpec? { FairweatherCupDiorama.spec() }
}

enum FairweatherCupDiorama {
    typealias Props = FairweatherCupProps

    static let caseID = "fairweather-cup"
    static let wingID = WingID("gullRock")

    // Rooms, verbatim from the case's content.
    static let lanternRoom = RoomID("lanternRoom")
    static let watchRoom = RoomID("watchRoom")
    static let quarters = RoomID("quarters")
    static let lampStore = RoomID("lampStore")
    static let kitchen = RoomID("kitchen")
    static let boathouse = RoomID("boathouse")

    /// The rooms that start unlit (decision D26; CASE-fairweather-cup section 8). Each has a hand lantern on a
    /// hook as its room lamp, which the player lights with a tap. The spec carries the list.
    static let darkRooms: [RoomID] = [lanternRoom, lampStore, boathouse]

    // Containers (`OpeningSpec.id`), as the content's staging names them.
    static let oilskinPocket = "oilskinPocket"
    static let surveySatchel = "surveySatchel"
    static let instrumentCase = "instrumentCase"
    static let buoyLocker = "buoyLocker"

    static let lampIntensity: Float = 9_000

    static func ev(_ s: String) -> EvidenceID { EvidenceID(rawValue: s) }
    static func who(_ s: String) -> SuspectID { SuspectID(rawValue: s) }

    /// Boathouse, kitchen and tower: 3.6, 3.2 and 3.4 m, centred on x 0; four storeys of 3 m.
    static let towerColumn = 2
    static let wingShape = WingSpec(id: wingID, title: "Gull Rock Light", origin: [-5.1, 0, 0],
                                    columnWidths: [3.6, 3.2, 3.4], storeys: 4, rooms: [])

    /// The spec, made once: `DioramaCatalog.hasDiorama` asks for it whenever the case list is drawn.
    static func spec() -> DioramaSpec { cached }
    private static let cached = makeSpec()

    static func makeSpec() -> DioramaSpec {
        var wing = wingShape
        wing.rooms = [lanternRoomRoom(), watchRoomRoom(), quartersRoom(), lampStoreRoom(), kitchenRoom(), boathouseRoom()]
        return DioramaSpec(
            caseID: caseID, plinthTitle: "Gull Rock Light", theme: .lighthouse,
            envelope: FairweatherCupEnvelope.envelope(), wings: [wing], figures: figures(), evidence: evidence(),
            prize: PrizeSpec(name: "The Fairweather Cup", parts: Props.cup(), homeRoom: watchRoom, home: prizeHome,
                             hidingRoom: boathouse, hiddenIn: buoyLocker, display: prizeDisplay),
            briefingRoom: watchRoom, darkRooms: darkRooms)
    }

    static func halfWidth(column: Int) -> Float { wingShape.interior(column: column).width / 2 }
    static let back = RoomBuilder.backFace

    /// The keeper's ladder in the back right corner of every tower room below the lantern.
    static func towerLadder() -> PropPlacement {
        PropPlacement(parts: Props.ladder(from: [1.3, 0, -0.95], to: [1.3, RoomBuilder.height, -2.15]), at: .zero)
    }

    /// The tower's windows: one in the outer (right) wall of each room below the lantern, and the watch room's
    /// second window on the sea, in its back wall. The envelope cuts the same openings in the tower's cladding.
    static let storeWindow = RoomBuilder.Opening(center: 0.6, bottom: 1.2, width: 0.8, height: 1.0)
    static let quartersWindow = RoomBuilder.Opening(center: 0.9, bottom: 1.15, width: 0.8, height: 1.0)
    static let watchWindow = RoomBuilder.Opening(center: 0.5, bottom: 1.1, width: 1.0, height: 1.1)
    static let seawardWindow = RoomBuilder.Opening(center: -0.55, bottom: 1.32, width: 0.9, height: 0.95)

    /// A sash window in the tower's outer (right) wall.
    static func towerWindow(_ o: RoomBuilder.Opening) -> PropPlacement {
        PropPlacement(parts: Props.sashWindow(width: o.width, height: o.height),
                      at: [halfWidth(column: towerColumn) + RoomBuilder.wallThickness / 2, o.bottom + o.height / 2, o.center],
                      yawDegrees: 90)
    }

    // MARK: Lantern room

    /// The lens stands in the middle of the lantern on the tower's axis; the envelope's optic turns on it.
    static let lensAt = SIMD3<Float>(0, 0, 0.075)
    static let burnerAt = SIMD3<Float>(0.62, 0, 0.8)
    static let heavingLineAt = SIMD3<Float>(0.95, 0, 1.6)
    /// The hatch over the watch room table. The hero spot hangs in it and lights the travelling case through it.
    static let hatchSize = SIMD2<Float>(0.72, 0.72)
    static let hatchAt = SIMD3<Float>(travellingCaseAt.x, 0, travellingCaseAt.z + 0.44)
    /// The lantern's glazing: one pane in the back wall and one in each side wall.
    static let lanternBackPane = RoomBuilder.Opening(center: 0, bottom: 0.95, width: 2.5, height: 1.65)
    static let lanternSidePane = RoomBuilder.Opening(center: 0.1, bottom: 0.95, width: 3.6, height: 1.65)

    /// The lens pedestal with the standby burner beside it, the hatch, the heaving line, glass all round.
    static func lanternRoomRoom() -> RoomSpec {
        let half = halfWidth(column: towerColumn)
        let b = lanternBackPane, s = lanternSidePane
        let partition = wingShape.interior(column: towerColumn).x0 - wingShape.boundaries[towerColumn]
        return RoomSpec(
            id: lanternRoom, title: "Lantern Room", column: towerColumn, storey: 3,
            shell: ShellSpec(backOpenings: [b], leftWindows: [s], rightWindows: [s],
                             floorHoles: [SceneLayout.Box(center: hatchAt, size: [hatchSize.x, 1, hatchSize.y])]),
            props: [
                PropPlacement(parts: Props.lanternGlazing(width: b.width, height: b.height, bays: 4),
                              at: [b.center, b.bottom + b.height / 2, back - RoomBuilder.wallThickness / 2]),
                PropPlacement(parts: Props.lanternGlazing(width: s.width, height: s.height, bays: 5),
                              at: [-half - partition / 2, s.bottom + s.height / 2, s.center], yawDegrees: 90),
                PropPlacement(parts: Props.lanternGlazing(width: s.width, height: s.height, bays: 5),
                              at: [half + RoomBuilder.wallThickness / 2, s.bottom + s.height / 2, s.center], yawDegrees: 90),
                PropPlacement(parts: Props.lensPedestal(), at: lensAt),
                PropPlacement(parts: Props.standbyBurner(reach: burnerAt - lensAt), at: burnerAt),
                PropPlacement(parts: Props.hatchKerb(size: hatchSize), at: hatchAt),
            ],
            lamp: LampPlacement(lamp: Props.handLantern(), at: [1.42, 1.9, back], intensity: lampIntensity),
            anchors: ["figure": [-0.15, 0, 1.7], "evidence0": heavingLineAt])
    }

    // MARK: Watch room

    static let watchTableAt = SIMD3<Float>(-0.8, 0, 0.35)
    static let travellingCaseAt = watchTableAt + [0, Props.watchTableTop, 0.02]
    static let keepersDeskAt = SIMD3<Float>(-0.55, 0, back)
    static let watchLogAt = keepersDeskAt + [-0.18, Props.keepersDeskTop, 0.4]
    static let marrowAt = SIMD3<Float>(0.25, 0, 0.45)
    /// Where the cup stands when it is home: on the baize in the travelling case.
    static let cupStandsAt = travellingCaseAt + [0, Props.caseFloor, 0]
    /// The display volume in the travelling case. The stage shows the prize at its centre plus a tenth of its
    /// height, so the centre is set for the cup's foot to stand on the baize.
    static let prizeDisplay = SIMD3<Float>(0.5, 0.44, 0.36)
    static let prizeHome = cupStandsAt + [0, Props.cupSize.y / 2 - prizeDisplay.y * 0.1, 0]

    /// The table with the empty travelling case, the keeper's desk with the watch log under the seaward window,
    /// the barometer, the long glass, the ladder up to the lantern.
    static func watchRoomRoom() -> RoomSpec {
        let seaward = seawardWindow, side = watchWindow
        return RoomSpec(
            id: watchRoom, title: "Watch Room", column: towerColumn, storey: 2,
            shell: ShellSpec(backOpenings: [seaward], rightWindows: [side]),
            props: [
                PropPlacement(parts: Props.watchTable(), at: watchTableAt),
                PropPlacement(parts: Props.keepersDesk(), at: keepersDeskAt),
                PropPlacement(parts: Props.stool(), at: [-0.45, 0, -1.4]),
                PropPlacement(parts: Props.sashWindow(width: seaward.width, height: seaward.height),
                              at: [seaward.center, seaward.bottom + seaward.height / 2, back - RoomBuilder.wallThickness / 2]),
                towerWindow(side),
                PropPlacement(parts: Props.barometer(), at: [0.55, 1.62, back]),
                PropPlacement(parts: Props.telescope(), at: [1.0, 0, 1.4]),
                towerLadder(),
            ],
            lamp: LampPlacement(lamp: PropBuilder.deskLamp(), at: keepersDeskAt + [0.46, Props.keepersDeskTop, 0.4],
                                yawDegrees: -30, intensity: lampIntensity),
            anchors: ["figure": marrowAt, "evidence0": travellingCaseAt, "evidence1": watchLogAt, "prize": cupStandsAt])
    }

    // MARK: Quarters

    static let cotAt = SIMD3<Float>(0.1, 0, back)
    static let riderAt = cotAt + [-0.2, Props.cotTop, 0.36]
    static let trunkAt = SIMD3<Float>(-0.7, 0, 1.3)
    static let trunkYaw: Float = 8
    static let instrumentCaseAt = trunkAt + [0, Props.trunkTop, 0]
    static let fuseLinkAt = instrumentCaseAt + MeshMath.rotation(yaw: trunkYaw).act([0.09, Props.instrumentCaseFloor, 0.02])
    /// Right of the line to the rider, and no nearer the outer wall: his close-up is taken from the right, and
    /// from further right it looks through the end of that wall.
    static let faneAt = SIMD3<Float>(0.7, 0, -0.45)

    /// The keepers' bunks end-on at the left (the top one unslept in, its blanket folded square), the Commodore's
    /// cot under the dry oilskins, and the baggage by the front with the Commission's instrument case on the trunk.
    /// Nobody stands between the front and the rider on the cot, or its close-up would look through them.
    static func quartersRoom() -> RoomSpec {
        let half = halfWidth(column: towerColumn)
        let side = quartersWindow
        let instruments = PropPlacement(
            parts: Props.instrumentCase(), at: instrumentCaseAt, yawDegrees: trunkYaw,
            opening: OpeningSpec(id: instrumentCase, title: "the Commission instrument case",
                                 moving: Props.instrumentCaseLid(), pivot: Props.instrumentCasePivot,
                                 openOffset: [0, 0.01, -0.01], openEulerDegrees: [-108, 0, 0]))
        return RoomSpec(
            id: quarters, title: "Quarters", column: towerColumn, storey: 1,
            shell: ShellSpec(rightWindows: [side]),
            props: [
                PropPlacement(parts: Props.bunks(), at: [-half + Props.bunkSize.x / 2 + 0.02, 0, back + Props.bunkSize.z / 2 + 0.03]),
                PropPlacement(parts: Props.cot(), at: cotAt),
                PropPlacement(parts: Props.dryOilskins(), at: [0.15, 0, back]),
                towerWindow(side),
                PropPlacement(parts: Props.cabinTrunk(), at: trunkAt, yawDegrees: trunkYaw),
                instruments,
                PropPlacement(parts: Props.valise(), at: [0.5, 0, 1.7], yawDegrees: -12),
                PropPlacement(parts: Props.hatBox(), at: [0.02, 0, 1.25]),
                towerLadder(),
            ],
            // A sconce on the wall, not a pendant: a lamp hanging in the room stood in the corner of the close-ups
            // of the rider and the instrument case when the camera pulled back under the ceiling.
            lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [0.84, 2.05, back], intensity: lampIntensity),
            anchors: ["figure": faneAt, "evidence0": fuseLinkAt, "evidence1": riderAt])
    }

    // MARK: Lamp store

    static let switchboardAt = SIMD3<Float>(-0.15, 1.0, back)
    static let cutOutAt = switchboardAt + [0.02, Props.switchboardLedge, 0.105]
    static let storeCounterAt = SIMD3<Float>(-1.2, 0, 0.35)
    static let storeLedgerAt = storeCounterAt + [0, Props.storeCounterTop, 0]

    /// The switchboard on the back wall with its door open, the hand lantern beside it, the store's shelves and
    /// counter with the ledger, the generating set, an oil drum, the ladder up; a doorway through to the kitchen.
    static func lampStoreRoom() -> RoomSpec {
        let side = storeWindow
        let doorway = RoomBuilder.Opening(center: 1.55, bottom: 0, width: 0.9, height: 2.1)
        return RoomSpec(
            id: lampStore, title: "Lamp Store", column: towerColumn, storey: 0,
            shell: ShellSpec(leftWindows: [doorway], rightWindows: [side]),
            props: [
                PropPlacement(parts: Props.switchboard(), at: switchboardAt),
                PropPlacement(parts: Props.storeShelves(width: 0.62, height: 1.9), at: [-1.26, 0, back]),
                PropPlacement(parts: Props.storeCounter(), at: storeCounterAt, yawDegrees: 90),
                PropPlacement(parts: Props.generator(exhaust: halfWidth(column: towerColumn) - 0.6), at: [0.6, 0, 0.8]),
                PropPlacement(parts: Props.oilDrum(), at: [0.62, 0, -1.98]),
                towerWindow(side),
                towerLadder(),
            ],
            lamp: LampPlacement(lamp: Props.handLantern(), at: [0.62, 1.85, back], intensity: lampIntensity),
            anchors: ["figure": [0, 0, -0.45], "evidence0": storeLedgerAt, "evidence1": cutOutAt])
    }

    // MARK: Kitchen

    static let oilskinAt = SIMD3<Float>(-0.12, 0, back)
    static let keyTagAt = oilskinAt + [0.145, Props.oilskinPocketFloor, 0.18]
    static let rangeAt = SIMD3<Float>(0.86, 0, back)
    static let kitchenTableAt = SIMD3<Float>(-0.8, 0, 0.5)
    static let satchelAt = kitchenTableAt + [-0.22, 0, 0.14]
    static let reportAt = satchelAt + [0, Props.satchelFloor, 0.012]
    static let calderAt = SIMD3<Float>(0.8, 0, 1.0)
    /// The doorway from the kitchen to the boathouse, in the partition between them.
    static let yardDoor = RoomBuilder.Opening(center: 1.5, bottom: 0, width: 0.9, height: 2.1)

    /// The range with its fire in, the wet Commission oilskin on its peg beside it, the table with the
    /// engineer's readings and her satchel under it, a window on the sea and the door to the boathouse.
    static func kitchenRoom() -> RoomSpec {
        let half = halfWidth(column: 1)
        let partition = wingShape.interior(column: 1).x0 - wingShape.boundaries[1]
        let window = RoomBuilder.Opening(center: -1.06, bottom: 1.15, width: 0.66, height: 0.95)
        let coat = PropPlacement(
            parts: Props.wetOilskin(), at: oilskinAt,
            opening: OpeningSpec(id: oilskinPocket, title: "the pocket of the wet oilskin",
                                 moving: Props.oilskinPocketFlap(), pivot: Props.oilskinPivot,
                                 openOffset: [0, 0, 0.012], openEulerDegrees: [96, 0, 0]))
        let satchel = PropPlacement(
            parts: Props.surveySatchel(), at: satchelAt, yawDegrees: 6,
            opening: OpeningSpec(id: surveySatchel, title: "the survey satchel", moving: Props.satchelFlap(),
                                 pivot: Props.satchelPivot, openOffset: [0, 0.01, -0.01], openEulerDegrees: [-150, 0, 0]))
        return RoomSpec(
            id: kitchen, title: "Kitchen", column: 1, storey: 0,
            shell: ShellSpec(backOpenings: [window], leftWindows: [yardDoor]),
            props: [
                PropPlacement(parts: Props.range(ceiling: RoomBuilder.height), at: rangeAt),
                coat,
                PropPlacement(parts: Props.puddle(), at: oilskinAt + [0.02, 0, 0.26]),
                PropPlacement(parts: Props.sashWindow(width: window.width, height: window.height),
                              at: [window.center, window.bottom + window.height / 2, back - RoomBuilder.wallThickness / 2]),
                PropPlacement(parts: Props.plateShelf(width: 0.7), at: [1.14, 1.78, back]),
                PropPlacement(parts: Props.coalScuttle(), at: [0.1, 0, -1.55]),
                PropPlacement(parts: Props.kitchenTable(), at: kitchenTableAt),
                satchel,
                PropPlacement(parts: Props.stool(), at: kitchenTableAt + [0.1, 0, -0.62]),
                // The yard door, open flat against the partition behind its doorway, out of every close-up.
                PropPlacement(parts: Props.plankDoor(width: yardDoor.width, height: yardDoor.height, ajar: -176),
                              at: [-half + 0.03, 0, yardDoor.center - yardDoor.width / 2], yawDegrees: -90),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.6), at: kitchenTableAt,
                                intensity: lampIntensity),
            anchors: ["figure": calderAt, "evidence0": keyTagAt, "evidence1": reportAt, "hide": satchelAt])
    }

    // MARK: Boathouse

    /// The slip runs along x through the boathouse and out of its open seaward end into the sea.
    static let slipZ: Float = 0.1
    static let slipTop: Float = 0.07
    static let tenderAt = SIMD3<Float>(-0.45, slipTop, slipZ)
    static let winchAt = SIMD3<Float>(1.18, 0, slipZ)
    static let winchTallyAt = winchAt + [0, Props.winchTop, 0]
    static let buoyLockerAt = SIMD3<Float>(-0.8, 0, back)
    static let tolleyAt = SIMD3<Float>(0.32, 0, 1.5)

    /// Open to the storm at its seaward end: the slip with the tender hauled out and chocked, the winch at its
    /// head with the tally slate, the lifebuoy locker by the slip door, oars on the wall, a keeper's lantern on
    /// the boards.
    static func boathouseRoom() -> RoomSpec {
        let half = halfWidth(column: 0)
        let edge = -half - RoomBuilder.wallThickness
        let locker = PropPlacement(
            parts: Props.buoyLocker(), at: buoyLockerAt,
            opening: OpeningSpec(id: buoyLocker, title: "the lifebuoy locker, under the buoys", moving: Props.buoyLockerLid(),
                                 pivot: Props.buoyLockerPivot, openOffset: [0, 0.01, 0], openEulerDegrees: [-100, 0, 0]))
        return RoomSpec(
            id: boathouse, title: "Boathouse", column: 0, storey: 0,
            shell: ShellSpec(leftWall: false),
            props: [
                PropPlacement(parts: Props.slip(x0: edge, x1: 0.95), at: [0, 0, slipZ]),
                PropPlacement(parts: Props.tender(), at: tenderAt),
                PropPlacement(parts: Props.winch(wire: winchAt.x - tenderAt.x - 1.05), at: winchAt),
                locker,
                PropPlacement(parts: Props.lifebuoy(), at: buoyLockerAt + [0, 1.42, 0]),
                PropPlacement(parts: Props.oarsOnBrackets(length: 1.9), at: [0.62, 2.3, back]),
                PropPlacement(parts: Props.ropeCoil(), at: [1.3, 0, -1.75]),
                PropPlacement(parts: Props.shutteredLantern(), at: [-0.3, 0, 1.85], yawDegrees: 20),
            ],
            lamp: LampPlacement(lamp: Props.handLantern(), at: [0.12, 1.85, back], intensity: lampIntensity),
            anchors: ["figure": tolleyAt, "evidence0": winchTallyAt, "hide": buoyLockerAt + [0, 0, 0.32]])
    }

    // MARK: People and things

    /// Builds, coats and hair differ across the four (CASE-fairweather-cup section 6). Tolley's hand is empty.
    static func figures() -> [FigurePlacement] {
        [
            FigurePlacement(look: FigureLook(suspect: who("calder"), build: .tall, heightScale: 1.02, coat: .coat8,
                                             skin: .skinMid, hair: .bun, accessory: .collarAndGlasses,
                                             handProp: .clipboard, habit: .glasses),
                            room: kitchen, feet: calderAt, yawDegrees: -16),
            FigurePlacement(look: FigureLook(suspect: who("marrow"), build: .broad, coat: .coat1, skin: .skinLight,
                                             hair: .peakedCap, accessory: .beltAndKeys, handProp: .lantern, habit: .keys),
                            room: watchRoom, feet: marrowAt, yawDegrees: -12),
            FigurePlacement(look: FigureLook(suspect: who("tolley"), build: .slight, heightScale: 0.95, coat: .coat2,
                                             skin: .skinDeep, hair: .curls, accessory: .scarf, handProp: .none,
                                             habit: .wringHands),
                            room: boathouse, feet: tolleyAt, yawDegrees: 8),
            FigurePlacement(look: FigureLook(suspect: who("fane"), build: .stout, heightScale: 1.04, coat: .coat6,
                                             skin: .skinLight, hair: .slick, accessory: .shirtAndBowTie,
                                             handProp: .rolledChart, habit: .bowTie),
                            room: quarters, feet: faneAt, yawDegrees: 10),
        ]
    }

    /// Ten items. Six are bespoke (the travelling case, the cut-out, the slate, the report, the fuse link and
    /// the heaving line); the rest use the kit's forms. The key, the report and the fuse link are concealed.
    static func evidence() -> [EvidencePlacement] {
        [
            EvidencePlacement(id: ev("travelling-case"), form: .displayCase, room: watchRoom, at: travellingCaseAt,
                              parts: Props.travellingCase()),
            EvidencePlacement(id: ev("watch-log"), form: .register, room: watchRoom, at: watchLogAt, yawDegrees: 4),
            EvidencePlacement(id: ev("store-ledger"), form: .ledger, room: lampStore, at: storeLedgerAt, yawDegrees: 84),
            EvidencePlacement(id: ev("switchboard"), form: .label, room: lampStore, at: cutOutAt, parts: Props.cutOut(),
                              scale: 1.15),
            EvidencePlacement(id: ev("key-tag"), form: .keyTag, room: kitchen, at: keyTagAt, concealedIn: oilskinPocket,
                              scale: 1.0),
            EvidencePlacement(id: ev("winch-tally"), form: .clipboard, room: boathouse, at: winchTallyAt, yawDegrees: 82,
                              parts: Props.tallySlate(), scale: 1.2),
            EvidencePlacement(id: ev("report"), form: .memo, room: kitchen, at: reportAt, yawDegrees: 6,
                              concealedIn: surveySatchel, parts: Props.surveyReport()),
            EvidencePlacement(id: ev("fuse-link"), form: .tool, room: quarters, at: fuseLinkAt, yawDegrees: 12,
                              concealedIn: instrumentCase, parts: Props.fuseLink(), scale: 1.35),
            EvidencePlacement(id: ev("rider"), form: .envelope, room: quarters, at: riderAt, yawDegrees: -14),
            EvidencePlacement(id: ev("heaving-line"), form: .tube, room: lanternRoom, at: heavingLineAt, yawDegrees: 20,
                              parts: Props.heavingLine(), scale: 1.2),
        ]
    }
}
