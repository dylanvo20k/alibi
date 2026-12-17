// Scene/Dioramas/WrenChart.swift
// The Wren Chart: Harrowgate Hall's auction rooms on the preview evening (PLAN-GAME 3, case 5), as a
// `DioramaSpec`. Two wings joined by a portico. The sale wing holds the Saleroom and the Entrance Hall below, the
// Library, the Gallery and the Auctioneer's Office above; the service wing holds the Porter's Lodge, the
// Strongroom Corridor and the Strongroom below, the Conservation Workshop and the Packing Room above.
// Owned by DIO-wren (docs/specs/DIO-wren.md). Props: `WrenChartProps`; envelope: `WrenChartEnvelope`.
import Foundation
import simd

extension DioramaCatalog {
    static func wrenChart() -> DioramaSpec? { WrenChartDiorama.spec() }
}

enum WrenChartDiorama {
    typealias Props = WrenChartProps

    static let caseID = "wren-chart"
    static let sale = WingID("sale")
    static let service = WingID("service")

    // Rooms, by the content's IDs (meta.audio.rooms).
    static let saleroom = RoomID("saleroom")
    static let entranceHall = RoomID("entranceHall")
    static let library = RoomID("library")
    static let gallery = RoomID("gallery")
    static let auctioneersOffice = RoomID("auctioneersOffice")
    static let strongroom = RoomID("strongroom")
    static let strongroomCorridor = RoomID("strongroomCorridor")
    static let conservationWorkshop = RoomID("conservationWorkshop")
    static let portersLodge = RoomID("portersLodge")
    static let packingRoom = RoomID("packingRoom")

    // Containers (ENG's IDs in the walkthrough's staging).
    static let catalogueDeskDrawer = "catalogueDeskDrawer"
    static let labelDrawer = "labelDrawer"
    static let workshopBenchDrawer = "workshopBenchDrawer"
    static let frameBacking = "frameBacking"
    static let mapTube = "mapTube"

    static let back = RoomBuilder.backFace
    static let lampIntensity: Float = 9_000

    static func ev(_ s: String) -> EvidenceID { EvidenceID(rawValue: s) }
    static func who(_ s: String) -> SuspectID { SuspectID(rawValue: s) }

    /// The wings' grids without rooms. The portico fills the gap between them (x -0.4 to 1.2).
    static let saleShape = WingSpec(id: sale, title: "Sale Wing", origin: [-12.8, 0, 0], columnWidths: [4.0, 4.6, 3.8],
                                    storeys: 2, rooms: [])
    static let serviceShape = WingSpec(id: service, title: "Service Wing", origin: [1.2, 0, 0],
                                       columnWidths: [3.8, 3.4, 4.4], storeys: 2, rooms: [])

    static func wings() -> [WingSpec] {
        var saleWing = saleShape
        saleWing.rooms = [saleroomRoom(), entranceHallRoom(), libraryRoom(), galleryRoom(), officeRoom()]
        var serviceWing = serviceShape
        serviceWing.rooms = [lodgeRoom(), corridorRoom(), strongroomRoom(), workshopRoom(), packingRoomRoom()]
        return [saleWing, serviceWing]
    }

    static func spec() -> DioramaSpec {
        let wings = wings()
        return DioramaSpec(
            caseID: caseID, plinthTitle: "Harrowgate Hall", theme: .auction,
            envelope: WrenChartEnvelope.envelope(wings: wings), wings: wings, figures: figures(),
            evidence: evidence(),
            prize: PrizeSpec(name: "The Wren Chart", parts: Props.wrenChart(), homeRoom: gallery, home: prizeHome,
                             hidingRoom: packingRoom, hiddenIn: mapTube, display: [0.95, 0.75, 0.2]),
            briefingRoom: gallery)
    }

    // MARK: Helpers

    /// A window frame in a back wall opening.
    static func backWindow(_ o: RoomBuilder.Opening) -> PropPlacement {
        PropPlacement(parts: PropBuilder.window(width: o.width, height: o.height),
                      at: [o.center, o.bottom + o.height / 2, back - 0.075])
    }

    /// A window frame in a side wall opening (`side` -1 for the left wall, 1 for the right).
    static func sideWindow(_ o: RoomBuilder.Opening, roomWidth: Float, side: Float) -> PropPlacement {
        PropPlacement(parts: PropBuilder.window(width: o.width, height: o.height),
                      at: [side * (roomWidth / 2 + 0.075), o.bottom + o.height / 2, o.center], yawDegrees: 90)
    }

    /// A placement for a container, with its opening.
    static func place(_ c: Props.Container, at: SIMD3<Float>, yaw: Float = 0, id: String, title: String) -> PropPlacement {
        PropPlacement(parts: c.body, at: at, yawDegrees: yaw, opening: c.opening(id: id, title: title))
    }

    /// Where a concealed item rests in its container once open, in room space.
    static func resting(in c: Props.Container, at: SIMD3<Float>, yaw: Float = 0) -> SIMD3<Float> {
        at + MeshMath.rotation(yaw: yaw).act(c.restsAt)
    }

    static func width(_ wing: WingSpec, column: Int, span: Int = 1) -> Float {
        wing.interior(column: column, span: span).width
    }

    // MARK: Sale wing, ground floor

    static let rostrumAt = SIMD3<Float>(2.6, 0, -1.55)

    /// Rows of sale chairs facing the rostrum, pictures on the walls, Lucien Vane in front of the rows.
    static func saleroomRoom() -> RoomSpec {
        let w = width(saleShape, column: 0, span: 2)
        let window = RoomBuilder.Opening(center: -0.5, bottom: 0.9, width: 1.0, height: 1.5)
        return RoomSpec(
            id: saleroom, title: "Saleroom", column: 0, storey: 0, columnSpan: 2,
            shell: ShellSpec(leftWindows: [window]),
            props: [
                sideWindow(window, roomWidth: w, side: -1),
                PropPlacement(parts: Props.rostrum(), at: rostrumAt, yawDegrees: -8),
                PropPlacement(parts: Props.lotEasel(), at: [3.55, 0, -1.0], yawDegrees: -24),
                PropPlacement(parts: Props.chairRow(count: 6, spacing: 0.62), at: [-0.6, 0, -0.75], yawDegrees: 180),
                PropPlacement(parts: Props.chairRow(count: 6, spacing: 0.62), at: [-0.35, 0, 0.15], yawDegrees: 180),
                PropPlacement(parts: Props.wallPicture(width: 1.0, height: 0.76, seed: 3), at: [-3.0, 1.75, back]),
                PropPlacement(parts: Props.wallPicture(width: 0.72, height: 0.92, seed: 17), at: [-1.55, 1.85, back]),
                PropPlacement(parts: Props.wallPicture(width: 1.1, height: 0.8, seed: 23), at: [0.3, 1.75, back]),
                PropPlacement(parts: PropBuilder.bench(width: 1.2), at: [-3.2, 0, 1.3], yawDegrees: 90),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.85, shadeRadius: 0.36),
                                at: [0.2, 0, -0.2], intensity: lampIntensity * 1.2),
            anchors: ["figure": vaneFeet, "evidence0": [-2.2, 0, 1.4]])
    }

    static let vaneFeet = SIMD3<Float>(1.55, 0, 1.0)
    static let cloakCounterAt = SIMD3<Float>(0.8, 0, -1.25)
    static let hallChairAt = SIMD3<Float>(-1.0, 0, 0.85)

    /// The front doors, the cloakroom counter and its register, the door to the portico, a paddle on a chair.
    static func entranceHallRoom() -> RoomSpec {
        let porticoDoor = RoomBuilder.Opening(center: 0.95, bottom: 0, width: 1.0, height: 2.2)
        return RoomSpec(
            id: entranceHall, title: "Entrance Hall", column: 2, storey: 0,
            shell: ShellSpec(rightWall: true, rightWindows: [porticoDoor]),
            props: [
                PropPlacement(parts: PropBuilder.doors(width: 1.4, height: 2.3), at: [-0.6, 0, back]),
                PropPlacement(parts: PropBuilder.coatRack(width: 1.3), at: [0.9, 0, back]),
                PropPlacement(parts: PropBuilder.counter(width: 1.2, depth: 0.56), at: cloakCounterAt),
                PropPlacement(parts: Props.saleChair(), at: hallChairAt, yawDegrees: 30),
                PropPlacement(parts: Props.umbrellaStand(), at: [-1.4, 0, -1.55]),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.75), at: [0.05, 0, -0.1],
                                intensity: lampIntensity),
            anchors: ["figure": [-0.1, 0, 0.7], "evidence0": cloakroomRegisterAt, "evidence1": secondPaddleAt])
    }

    static var cloakroomRegisterAt: SIMD3<Float> { cloakCounterAt + [0.2, PropBuilder.counterTop, 0.02] }
    static var secondPaddleAt: SIMD3<Float> { hallChairAt + [0, Props.saleChairSeat, 0] }

    // MARK: Sale wing, first floor

    static let catalogueDeskAt = SIMD3<Float>(0.35, 0, -0.55)

    /// Bookcases, the cataloguer's desk with her diary on it and the receipt in its drawer, Mina Sorel.
    static func libraryRoom() -> RoomSpec {
        let w = width(saleShape, column: 0)
        let window = RoomBuilder.Opening(center: 0.7, bottom: 1.0, width: 0.9, height: 1.2)
        let desk = Props.catalogueDesk()
        let top = PropBuilder.deskTop
        return RoomSpec(
            id: library, title: "Library", column: 0, storey: 1,
            shell: ShellSpec(leftWindows: [window]),
            props: [
                sideWindow(window, roomWidth: w, side: -1),
                PropPlacement(parts: PropBuilder.bookcase(width: 1.5, height: 2.45, seed: 41), at: [-0.95, 0, back]),
                PropPlacement(parts: PropBuilder.bookcase(width: 1.45, height: 2.45, seed: 57), at: [0.85, 0, back]),
                place(desk, at: catalogueDeskAt, id: catalogueDeskDrawer, title: "the drawer of the catalogue desk"),
                PropPlacement(parts: PropBuilder.chair(), at: catalogueDeskAt + [-0.1, 0, -0.78]),
            ],
            lamp: LampPlacement(lamp: Props.bankersLamp(), at: catalogueDeskAt + [0.02, top, -0.2], intensity: lampIntensity),
            anchors: ["figure": sorelFeet, "evidence0": deskDiaryAt, "evidence1": catalogueDeskAt + [0.45, top, 0.15]])
    }

    static let sorelFeet = SIMD3<Float>(-1.0, 0, 0.75)
    static var deskDiaryAt: SIMD3<Float> { catalogueDeskAt + [-0.3, PropBuilder.deskTop + 0.01, -0.07] }

    static let easelAt = SIMD3<Float>(-0.4, 0, -1.15)
    static let examTableAt = SIMD3<Float>(1.3, 0, -0.2)
    static let galleryWindow = RoomBuilder.Opening(center: 1.35, bottom: 1.0, width: 0.9, height: 1.25)

    /// Lot 12's frame on its easel under the laylight, the insurer's examination table with the backing board,
    /// the spare key on the windowsill.
    static func galleryRoom() -> RoomSpec {
        RoomSpec(
            id: gallery, title: "Gallery", column: 1, storey: 1,
            shell: ShellSpec(backOpenings: [galleryWindow]),
            props: [
                backWindow(galleryWindow),
                PropPlacement(parts: Props.displayEasel(), at: easelAt),
                PropPlacement(parts: Props.ropeLine(width: 1.3), at: easelAt + [0, 0, 0.85]),
                place(Props.examinationTable(), at: examTableAt, id: frameBacking, title: "the frame's backing board"),
                PropPlacement(parts: Props.wallPicture(width: 0.7, height: 0.9, seed: 61), at: [-1.75, 1.65, back]),
                PropPlacement(parts: PropBuilder.bench(width: 1.2), at: [-1.2, 0, 1.25]),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.7), at: [0.75, 0, 0.5],
                                intensity: lampIntensity),
            anchors: ["figure": [0.3, 0, 1.05], "evidence0": frameAt, "evidence1": [-1.2, 0.54, 1.25], "prize": prizeHome])
    }

    /// The frame stands on the easel's ledge; the chart's centre is where the original goes back.
    static var frameAt: SIMD3<Float> { easelAt + [0, Props.easelLedgeTop, 0.06] }
    static var prizeHome: SIMD3<Float> { easelAt + [0, Props.easelLedgeTop + Props.frameSize.y / 2, 0.14] }
    /// On the window's sill (`PropBuilder.window`: the sill's top is 6 cm under the opening).
    static var spareKeyAt: SIMD3<Float> { [galleryWindow.center - 0.1, galleryWindow.bottom - 0.06, back + 0.06] }

    static let officeDeskAt = SIMD3<Float>(0.25, 0, -0.85)

    /// Cecily Harrow's office: the partners' desk with the bank's letter, the safe, files and her portrait.
    static func officeRoom() -> RoomSpec {
        let w = width(saleShape, column: 2)
        let window = RoomBuilder.Opening(center: 0.5, bottom: 1.0, width: 0.9, height: 1.2)
        let top = PropBuilder.deskTop
        return RoomSpec(
            id: auctioneersOffice, title: "Auctioneer's Office", column: 2, storey: 1,
            shell: ShellSpec(rightWall: true, rightWindows: [window]),
            props: [
                sideWindow(window, roomWidth: w, side: 1),
                PropPlacement(parts: PropBuilder.desk(width: 1.5), at: officeDeskAt),
                PropPlacement(parts: PropBuilder.chair(), at: officeDeskAt + [0, 0, -0.78]),
                PropPlacement(parts: Props.safe(), at: [-1.3, 0, -1.85], yawDegrees: 12),
                PropPlacement(parts: Props.filingCabinet(), at: [1.4, 0, back]),
                PropPlacement(parts: Props.wallPicture(width: 0.62, height: 0.82, seed: 71), at: [-0.55, 1.75, back]),
            ],
            lamp: LampPlacement(lamp: Props.bankersLamp(), at: officeDeskAt + [0.55, top, -0.2], intensity: lampIntensity),
            anchors: ["figure": harrowFeet, "evidence0": bankLetterAt])
    }

    static let harrowFeet = SIMD3<Float>(-0.75, 0, 0.6)
    static var bankLetterAt: SIMD3<Float> { officeDeskAt + [0.45, PropBuilder.deskTop, 0.1] }

    // MARK: Service wing, ground floor

    /// The lodge counter at the hatch onto the corridor, pigeonholes and the key board, Ada Finch.
    static func lodgeRoom() -> RoomSpec {
        let w = width(serviceShape, column: 0)
        let porticoDoor = RoomBuilder.Opening(center: 0.9, bottom: 0, width: 1.0, height: 2.2)
        let counter = SIMD3<Float>(w / 2 - 0.3, 0, -0.6)
        return RoomSpec(
            id: portersLodge, title: "Porter's Lodge", column: 0, storey: 0,
            shell: ShellSpec(leftWindows: [porticoDoor]),
            props: [
                PropPlacement(parts: Props.lodgeCounter(width: 1.6), at: counter, yawDegrees: 90),
                PropPlacement(parts: Props.pigeonholes(width: 1.4, seed: 83), at: [-0.75, 1.15, back]),
                PropPlacement(parts: Props.keyBoard(), at: [0.55, 1.6, back]),
                PropPlacement(parts: Props.stool(), at: [0.6, 0, -0.55]),
            ],
            lamp: LampPlacement(lamp: Props.bankersLamp(), at: counter + [0, PropBuilder.counterTop, 0.1], yawDegrees: 90,
                                intensity: lampIntensity),
            anchors: ["figure": finchFeet, "evidence0": registerAt])
    }

    static let finchFeet = SIMD3<Float>(-0.65, 0, 0.55)
    static var registerAt: SIMD3<Float> {
        [width(serviceShape, column: 0) / 2 - 0.3, PropBuilder.counterTop, -0.75]
    }

    /// A runner from the lodge's hatch to the strongroom door, a sack truck, fire buckets, Vane's paddle.
    static func corridorRoom() -> RoomSpec {
        let hatch = RoomBuilder.Opening(center: -0.6, bottom: 0.95, width: 1.1, height: 0.8)
        let lodgeDoor = RoomBuilder.Opening(center: 1.3, bottom: 0, width: 0.9, height: 2.1)
        return RoomSpec(
            id: strongroomCorridor, title: "Strongroom Corridor", column: 1, storey: 0,
            shell: ShellSpec(leftWindows: [hatch, lodgeDoor]),
            props: [
                PropPlacement(parts: Props.runner(length: 3.0), at: [0, 0, -0.75], yawDegrees: 90),
                PropPlacement(parts: Props.sackTrolley(), at: [-1.05, 0, -1.85], yawDegrees: 15),
                PropPlacement(parts: Props.fireBuckets(), at: [0.55, 0, back]),
            ],
            lamp: LampPlacement(lamp: Props.bulkheadSconce(), at: [-0.45, 2.15, back], intensity: lampIntensity),
            anchors: ["figure": [-0.3, 0, 1.0], "evidence0": paddleAt])
    }

    static let paddleAt = SIMD3<Float>(0.75, 0, 0.55)

    static let strongroomDoor = RoomBuilder.Opening(center: -1.0, bottom: 0, width: 1.0, height: 2.1)

    /// The vault door standing open, steel racks of lots, the plan chest with Lot 12's empty frame on it.
    static func strongroomRoom() -> RoomSpec {
        let w = width(serviceShape, column: 2)
        let hinge = SIMD3<Float>(-w / 2 + 0.12, 0, strongroomDoor.center + strongroomDoor.width / 2)
        return RoomSpec(
            id: strongroom, title: "Strongroom", column: 2, storey: 0,
            shell: ShellSpec(rightWall: true, leftWindows: [strongroomDoor]),
            props: [
                PropPlacement(parts: Props.vaultDoor(width: strongroomDoor.width, height: strongroomDoor.height),
                              at: hinge, yawDegrees: 22),
                PropPlacement(parts: Props.steelRack(width: 2.4, seed: 97), at: [0.65, 0, back]),
                PropPlacement(parts: Props.planChest(), at: [0.55, 0, 0.35]),
            ],
            lamp: LampPlacement(lamp: Props.bulkheadSconce(), at: [-1.2, 2.15, back], intensity: lampIntensity),
            anchors: ["figure": [-1.1, 0, 1.3], "evidence0": [1.0, 0.9, 0.6]])
    }

    // MARK: Service wing, first floor

    static let benchAt = SIMD3<Float>(-1.6, 0, -1.25)

    /// The conservator's bench with the order book in its drawer, a drawing board with a half-traced chart, the
    /// drying line and the press, Jonas Pike.
    static func workshopRoom() -> RoomSpec {
        let windows = [RoomBuilder.Opening(center: -1.9, bottom: 1.0, width: 1.1, height: 1.3),
                       RoomBuilder.Opening(center: 1.7, bottom: 1.0, width: 1.1, height: 1.3)]
        return RoomSpec(
            id: conservationWorkshop, title: "Conservation Workshop", column: 0, storey: 1, columnSpan: 2,
            shell: ShellSpec(backOpenings: windows),
            props: windows.map(backWindow) + [
                place(Props.workbench(), at: benchAt, id: workshopBenchDrawer, title: "the drawer of the workshop bench"),
                PropPlacement(parts: PropBuilder.chair(), at: benchAt + [-0.45, 0, 0.8], yawDegrees: 160),
                PropPlacement(parts: Props.drawingBoard(), at: [0.35, 0, -1.0], yawDegrees: -8),
                PropPlacement(parts: Props.dryingLine(length: 2.2), at: [1.95, 0, -1.75]),
                PropPlacement(parts: Props.nippingPress(), at: [2.95, 0, -0.55], yawDegrees: -20),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.8), at: [-0.6, 0, -0.5],
                                intensity: lampIntensity * 1.1),
            anchors: ["figure": pikeFeet, "evidence0": benchAt + [-0.5, Props.benchTop + 0.02, 0.1]])
    }

    static let pikeFeet = SIMD3<Float>(1.55, 0, 0.75)

    static let labelCabinetAt = SIMD3<Float>(0.85, 0, -1.95)
    static let tubeAt = SIMD3<Float>(-0.1, 0, -0.8)
    static let loadingDoor = RoomBuilder.Opening(center: -0.6, bottom: 0, width: 1.4, height: 2.3)

    /// The packing bench and the label cabinet, the map tube booked for tomorrow's carrier, the loading door with
    /// its hoist on the gable.
    static func packingRoomRoom() -> RoomSpec {
        let w = width(serviceShape, column: 2)
        return RoomSpec(
            id: packingRoom, title: "Packing Room", column: 2, storey: 1,
            shell: ShellSpec(rightWall: true, rightWindows: [loadingDoor]),
            props: [
                PropPlacement(parts: Props.loadingDoorLeaves(width: loadingDoor.width, height: loadingDoor.height),
                              at: [w / 2, 0, loadingDoor.center]),
                PropPlacement(parts: Props.hoistBeam(reach: 0.85),
                              at: [w / 2 + RoomBuilder.wallThickness, loadingDoor.height + 0.25, loadingDoor.center]),
                PropPlacement(parts: Props.packingBench(width: 1.8), at: [-0.75, 0, -1.55]),
                place(Props.labelCabinet(), at: labelCabinetAt, id: labelDrawer, title: "the Packing Room label drawer"),
                PropPlacement(parts: Props.labelBoard(seed: 101), at: [-0.75, 1.65, back]),
                place(Props.mapTube(), at: tubeAt, id: mapTube, title: "a map tube labelled for tomorrow's carrier"),
                PropPlacement(parts: Props.tubeBin(seed: 113), at: [-1.55, 0, -0.45]),
                PropPlacement(parts: Props.parcelStack(seed: 127), at: [1.25, 0, 0.75], yawDegrees: -10),
            ],
            lamp: LampPlacement(lamp: Props.bulkheadSconce(), at: [0.25, 2.15, back], intensity: lampIntensity),
            anchors: ["figure": [-0.55, 0, 0.7], "evidence0": labelCabinetAt + [-0.15, Props.labelCabinetTop, 0.05], "hide": tubeAt])
    }

    // MARK: People

    static func figures() -> [FigurePlacement] {
        [
            FigurePlacement(look: FigureLook(suspect: who("sorel"), build: .slight, heightScale: 0.98, coat: .coat4,
                                             skin: .skinLight, hair: .bob, accessory: .collarAndGlasses,
                                             handProp: .clipboard, habit: .glasses),
                            room: library, feet: sorelFeet, yawDegrees: 18),
            FigurePlacement(look: FigureLook(suspect: who("finch"), build: .stout, heightScale: 1.02, coat: .coat8,
                                             skin: .skinMid, hair: .peakedCap, accessory: .beltAndKeys,
                                             handProp: .lantern, habit: .keys),
                            room: portersLodge, feet: finchFeet, yawDegrees: 12),
            FigurePlacement(look: FigureLook(suspect: who("vane"), build: .tall, heightScale: 1.04, coat: .coat2,
                                             skin: .skinLight, hair: .slick, accessory: .waistcoat,
                                             handProp: .rolledChart, habit: .smoothHair),
                            room: saleroom, feet: vaneFeet, yawDegrees: -22),
            FigurePlacement(look: FigureLook(suspect: who("pike"), build: .short, heightScale: 0.96, coat: .coat7,
                                             skin: .skinMid, hair: .curls, accessory: .apron, handProp: .brush,
                                             habit: .wringHands),
                            room: conservationWorkshop, feet: pikeFeet, yawDegrees: -16),
            FigurePlacement(look: FigureLook(suspect: who("harrow"), build: .broad, coat: .coat6, skin: .skinDeep,
                                             hair: .bun, accessory: .shawl, handProp: .gavel, habit: .checkWatch),
                            room: auctioneersOffice, feet: harrowFeet, yawDegrees: 14),
        ]
    }

    // MARK: Evidence

    static func evidence() -> [EvidencePlacement] {
        [
            // Gallery.
            EvidencePlacement(id: ev("frame"), form: .displayCase, room: gallery, at: frameAt,
                              parts: Props.framedChart()),
            EvidencePlacement(id: ev("watermark"), form: .memo, room: gallery,
                              at: resting(in: Props.examinationTable(), at: examTableAt), yawDegrees: 6,
                              concealedIn: frameBacking),
            EvidencePlacement(id: ev("spare-frame-key"), form: .keyTag, room: gallery, at: spareKeyAt, yawDegrees: -12),
            // Library.
            EvidencePlacement(id: ev("desk-diary"), form: .ledger, room: library, at: deskDiaryAt, yawDegrees: 3),
            EvidencePlacement(id: ev("deposit-receipt"), form: .envelope, room: library,
                              at: resting(in: Props.catalogueDesk(), at: catalogueDeskAt), yawDegrees: -6,
                              concealedIn: catalogueDeskDrawer),
            // Entrance Hall.
            EvidencePlacement(id: ev("cloakroom-register"), form: .clipboard, room: entranceHall, at: cloakroomRegisterAt,
                              yawDegrees: -10),
            EvidencePlacement(id: ev("second-paddle"), form: .tool, room: entranceHall, at: secondPaddleAt,
                              yawDegrees: 40, parts: Props.paddle(number: "31"), scale: 1.15),
            // Auctioneer's Office.
            EvidencePlacement(id: ev("bank-letter"), form: .memo, room: auctioneersOffice, at: bankLetterAt,
                              yawDegrees: -8),
            // Porter's Lodge.
            EvidencePlacement(id: ev("strongroom-register"), form: .register, room: portersLodge, at: registerAt,
                              yawDegrees: 90),
            // Strongroom Corridor.
            EvidencePlacement(id: ev("paddle"), form: .tool, room: strongroomCorridor, at: paddleAt, yawDegrees: 35,
                              parts: Props.paddle(number: "27"), scale: 1.15),
            // Conservation Workshop.
            EvidencePlacement(id: ev("order-book"), form: .ledger, room: conservationWorkshop,
                              at: resting(in: Props.workbench(), at: benchAt), yawDegrees: 4,
                              concealedIn: workshopBenchDrawer),
            // Packing Room.
            EvidencePlacement(id: ev("dispatch-label"), form: .label, room: packingRoom,
                              at: resting(in: Props.labelCabinet(), at: labelCabinetAt), yawDegrees: 10,
                              concealedIn: labelDrawer),
        ]
    }
}
