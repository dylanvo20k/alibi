// Scene/Dioramas/HalleyLens.swift
// The Halley Lens: Pinecrest Observatory as a cutaway dollhouse on a walnut plinth (PLAN-3D 1.1, 3.5), written
// as a `DioramaSpec` (PLAN-GAME 4.7). One wing of three columns and two storeys: the gift shop, reception and
// key nook below; the archive, the Dome Room and the east stairs above. Owned by KIT.
import Foundation
import simd

extension DioramaCatalog {
    static func halleyLens() -> DioramaSpec? { HalleyLensDiorama.spec() }
}

enum HalleyLensDiorama {
    typealias P = Palette

    static let caseID = "halley-lens"
    static let wingID = WingID("observatory")

    // Placements (room space), shared with the prize.
    static let displayCaseBase = SIMD3<Float>(0.15, PropBuilder.rugTop, -0.35)
    static let starChartBoxBase = SIMD3<Float>(-0.95, 0, 0.85)
    static let lampIntensity: Float = 9_000

    static func ev(_ s: String) -> EvidenceID { EvidenceID(rawValue: s) }
    static func who(_ s: String) -> SuspectID { SuspectID(rawValue: s) }

    static let wingShape = WingSpec(id: wingID, title: "Pinecrest Observatory", origin: [-6, 0, 0],
                                    columnWidths: [3.5, 5.5, 3.0], storeys: 2, rooms: [])

    static func spec() -> DioramaSpec {
        var wing = wingShape
        wing.rooms = [domeRoom(), archive(), reception(), giftShop(), keyNook(), eastStairs()]
        return DioramaSpec(
            caseID: caseID, plinthTitle: "Pinecrest Observatory", theme: .observatory,
            envelope: HalleyLensEnvelope.envelope(), wings: [wing], figures: figures(), evidence: evidence(),
            prize: PrizeSpec(name: "The Halley Lens", parts: PropBuilder.lens(), homeRoom: .domeRoom,
                             home: displayCaseBase + PropBuilder.displayCaseGlass.center, hidingRoom: .archive,
                             hiddenIn: "starChartBox", display: PropBuilder.displayCaseGlass.size),
            briefingRoom: .domeRoom)
    }

    // MARK: Rooms

    /// The empty case under the hero spot, the telescope, the lectern, Dr. Vance.
    static func domeRoom() -> RoomSpec {
        let windows: [RoomBuilder.Opening] = [.init(center: -0.75, bottom: 1.15, width: 0.62, height: 1.25),
                                              .init(center: 1.05, bottom: 1.15, width: 0.62, height: 1.25)]
        var props = windows.map { w in
            PropPlacement(parts: PropBuilder.window(width: w.width, height: w.height),
                          at: [w.center, w.bottom + w.height / 2, RoomBuilder.backFace - 0.075])
        }
        props += [
            PropPlacement(parts: PropBuilder.rug(radius: 1.05), at: [displayCaseBase.x, 0, displayCaseBase.z]),
            PropPlacement(parts: PropBuilder.velvetRope(radius: 0.86),
                          at: [displayCaseBase.x, PropBuilder.rugTop, displayCaseBase.z]),
            PropPlacement(parts: PropBuilder.telescope(), at: [1.75, 0, -1.3], yawDegrees: -14),
            PropPlacement(parts: PropBuilder.lectern(), at: [-1.65, 0, -1.2], yawDegrees: 24),
        ]
        return RoomSpec(id: .domeRoom, title: "Dome Room", column: 1, storey: 1,
                        shell: ShellSpec(backOpenings: windows), props: props,
                        lamp: LampPlacement(lamp: PropBuilder.floorLamp(), at: [-2.25, 0, -1.85], intensity: lampIntensity),
                        anchors: ["figure": [-1.05, 0, 0.45], "evidence0": displayCaseBase, "prize": displayCaseBase])
    }

    static let deskAt = SIMD3<Float>(0.42, 0, -0.5)

    /// Shelves, the curator's desk with the memo, the star-chart box where the lens is hidden.
    static func archive() -> RoomSpec {
        let s = PropBuilder.starChartBoxSize
        var lid = Parts()
        lid.append(PropBuilder.starChartLid(), at: [0, s.y, 0])
        let box = PropPlacement(parts: PropBuilder.starChartBox(), at: starChartBoxBase,
                                opening: OpeningSpec(id: "starChartBox", title: "the star-chart box", moving: lid,
                                                     pivot: [0, s.y, 0], openOffset: [0, 0.18, 0],
                                                     openEulerDegrees: [-0.9 * 180 / .pi, 0, 0]))
        return RoomSpec(
            id: .archive, title: "Archive", column: 0, storey: 1,
            shell: ShellSpec(leftWindows: [.init(center: 0.9, bottom: 1.0, width: 0.9, height: 1.2)]),
            props: [
                PropPlacement(parts: PropBuilder.bookcase(width: 1.45, height: 2.45, seed: 11),
                              at: [-0.78, 0, RoomBuilder.backFace]),
                PropPlacement(parts: PropBuilder.bookcase(width: 1.45, height: 2.45, seed: 29),
                              at: [0.78, 0, RoomBuilder.backFace]),
                PropPlacement(parts: PropBuilder.desk(), at: deskAt),
                PropPlacement(parts: PropBuilder.chair(), at: deskAt + [0.05, 0, -0.75], yawDegrees: 8),
                box,
                PropPlacement(parts: PropBuilder.chartBin(), at: [-1.3, 0, -0.75]),
            ],
            lamp: LampPlacement(lamp: PropBuilder.deskLamp(), at: deskAt + [-0.45, PropBuilder.deskTop, 0.05],
                                yawDegrees: 30, intensity: lampIntensity),
            anchors: ["evidence0": deskAt + [0.22, PropBuilder.deskTop + 0.01, 0.06], "hide": starChartBoxBase])
    }

    /// The east stairwell's x position (world), shared by the key nook's stairs and the landing above.
    static let stairWorldX: Float = 4.9
    static let stairWidth: Float = 0.9

    /// Landing around the stairwell, a window over the stairs, the clock and a bench.
    static func eastStairs() -> RoomSpec {
        let interior = wingShape.interior(column: 2)
        let eastX = interior.width / 2
        let stairX0 = stairWorldX - (interior.x0 + interior.x1) / 2
        // Stairwell: from just left of the stairs to the right wall's inner face, from the back wall to z 0.45.
        let holeX0 = stairX0 - 0.05, holeZ1: Float = 0.45
        let hole = SceneLayout.Box(center: [(holeX0 + eastX) / 2, 0, (RoomBuilder.backFace + holeZ1) / 2],
                                   size: [eastX - holeX0, 0, holeZ1 - RoomBuilder.backFace])
        return RoomSpec(
            id: .eastStairs, title: "East Stairs", column: 2, storey: 1,
            shell: ShellSpec(rightWall: true,
                             backOpenings: [.init(center: stairX0 + stairWidth / 2, bottom: 0.7, width: 0.7, height: 1.5)],
                             rightWindows: [.init(center: 1.2, bottom: 1.0, width: 0.9, height: 1.2)],
                             floorHoles: [hole]),
            props: [
                PropPlacement(parts: PropBuilder.window(width: 0.7, height: 1.5),
                              at: [stairX0 + stairWidth / 2, 1.45, RoomBuilder.backFace - 0.075]),
                PropPlacement(parts: PropBuilder.railing([[stairX0 - 0.1, 0, RoomBuilder.backFace + 0.08],
                                                          [stairX0 - 0.1, 0, holeZ1 + 0.05],
                                                          [eastX - 0.06, 0, holeZ1 + 0.05]]), at: .zero),
                PropPlacement(parts: PropBuilder.clock(), at: [-0.45, 1.95, RoomBuilder.backFace]),
                PropPlacement(parts: PropBuilder.bench(width: 1.0), at: [-0.5, 0, -1.92]),
                PropPlacement(parts: PropBuilder.window(width: 0.9, height: 1.2), at: [eastX + 0.075, 1.6, 1.2],
                              yawDegrees: 90),
            ],
            lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [-1.15, 2.05, RoomBuilder.backFace],
                                intensity: lampIntensity),
            anchors: ["figure": [-0.5, 0, 0.9]])
    }

    static let coatCounter = SIMD3<Float>(-1.8, 0, -1.3)

    /// The coat check with Marcus Bell, gala tables, the front doors, a chandelier.
    static func reception() -> RoomSpec {
        RoomSpec(
            id: .reception, title: "Reception", column: 1, storey: 0,
            props: [
                PropPlacement(parts: PropBuilder.doors(), at: [0.25, 0, RoomBuilder.backFace]),
                PropPlacement(parts: PropBuilder.counter(), at: coatCounter),
                PropPlacement(parts: PropBuilder.coatRack(width: 1.5), at: [-1.8, 0, RoomBuilder.backFace]),
                PropPlacement(parts: PropBuilder.galaTable(), at: [1.45, 0, -1.05]),
                PropPlacement(parts: PropBuilder.galaTable(), at: [1.95, 0, 0.95]),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.7, shadeRadius: 0.32),
                                at: [0.45, 0, -0.1], intensity: lampIntensity),
            anchors: ["figure": [-0.55, 0, -0.1], "evidence0": coatCounter + [0.38, PropBuilder.counterTop, 0.04]])
    }

    static let till = SIMD3<Float>(0.35, 0, -0.3)

    /// Shutter down, the till with its log, a postcard rack.
    static func giftShop() -> RoomSpec {
        let width = wingShape.interior(column: 0).width
        return RoomSpec(
            id: .giftShop, title: "Gift Shop", column: 0, storey: 0,
            shell: ShellSpec(leftWindows: [.init(center: 0.9, bottom: 1.0, width: 0.9, height: 1.2)]),
            props: [
                PropPlacement(parts: PropBuilder.shutter(width: 1.9), at: [-0.3, 0, RoomBuilder.backFace]),
                PropPlacement(parts: PropBuilder.tillCounter(), at: till),
                PropPlacement(parts: PropBuilder.postcardRack(), at: [-1.0, 0, 0.8]),
                PropPlacement(parts: PropBuilder.window(width: 0.9, height: 1.2), at: [-width / 2 - 0.075, 1.6, 0.9],
                              yawDegrees: 90),
            ],
            lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.75), at: [0.15, 0, -0.2],
                                intensity: lampIntensity),
            anchors: ["figure": [-0.6, 0, 0.2], "evidence0": till + [0.3, PropBuilder.counterTop, 0.04]])
    }

    static let keyCabinet = SIMD3<Float>(-0.82, 0, -1.45)

    /// The stairs up to the east landing, the key cabinet with its log, Theo Park.
    static func keyNook() -> RoomSpec {
        let interior = wingShape.interior(column: 2)
        let stairX0 = stairWorldX - (interior.x0 + interior.x1) / 2
        let rise = wingShape.storeyHeight / 11, run: Float = 0.32, stairFront: Float = 1.4
        var landing = Parts()
        landing.block(from: [stairX0, 0, RoomBuilder.backFace],
                      to: [stairX0 + stairWidth, wingShape.storeyHeight - 0.035, stairFront - run * 11 + 0.001],
                      P.trim, bevel: 0.015)
        return RoomSpec(
            id: .keyNook, title: "Key Nook", column: 2, storey: 0,
            shell: ShellSpec(rightWall: true, rightWindows: [.init(center: 0.2, bottom: 1.0, width: 0.9, height: 1.2)]),
            props: [
                PropPlacement(parts: PropBuilder.stairs(steps: 11, rise: rise, run: run, width: stairWidth,
                                                        frontZ: stairFront), at: [stairX0, 0, 0]),
                PropPlacement(parts: landing, at: .zero),
                PropPlacement(parts: PropBuilder.keyCabinet(), at: keyCabinet),
                PropPlacement(parts: PropBuilder.window(width: 0.9, height: 1.2), at: [interior.width / 2 + 0.075, 1.6, 0.2],
                              yawDegrees: 90),
            ],
            lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [-0.15, 2.05, RoomBuilder.backFace],
                                intensity: lampIntensity),
            anchors: ["figure": [-0.02, 0, 0.85], "evidence0": keyCabinet + [0, PropBuilder.cabinetTop, 0]])
    }

    // MARK: People and things

    static func figures() -> [FigurePlacement] {
        [
            FigurePlacement(look: FigureLook(suspect: who("vance"), build: .tall, coat: .coat1, skin: .skinLight,
                                             hair: .bun, accessory: .collarAndGlasses, handProp: .rolledChart,
                                             habit: .glasses),
                            room: .domeRoom, feet: [-1.05, 0, 0.45], yawDegrees: 20),
            FigurePlacement(look: FigureLook(suspect: who("park"), build: .short, coat: .coat2, skin: .skinMid,
                                             hair: .flatCap, accessory: .beltAndKeys, handProp: .torch, habit: .keys),
                            room: .keyNook, feet: [-0.02, 0, 0.85], yawDegrees: -12),
            FigurePlacement(look: FigureLook(suspect: who("bell"), build: .broad, coat: .coat3, skin: .skinDeep,
                                             hair: .slick, accessory: .shirtAndBowTie, handProp: .flute, habit: .bowTie),
                            room: .reception, feet: [-0.55, 0, -0.1], yawDegrees: 14),
        ]
    }

    /// The five bespoke Halley props, each with the generic form it stands for.
    static func evidence() -> [EvidencePlacement] {
        let scale = PropBuilder.evidenceScale
        return [
            EvidencePlacement(id: ev("display-case"), form: .displayCase, room: .domeRoom, at: displayCaseBase,
                              parts: PropBuilder.displayCase()),
            EvidencePlacement(id: ev("sale-memo"), form: .memo, room: .archive,
                              at: deskAt + [0.22, PropBuilder.deskTop + 0.01, 0.06], yawDegrees: 12,
                              parts: PropBuilder.saleMemo(), scale: scale),
            EvidencePlacement(id: ev("coat-ticket"), form: .ticket, room: .reception,
                              at: coatCounter + [0.38, PropBuilder.counterTop, 0.04],
                              parts: PropBuilder.coatTicket(), scale: scale),
            EvidencePlacement(id: ev("till-log"), form: .ledger, room: .giftShop,
                              at: till + [0.3, PropBuilder.counterTop, 0.04], yawDegrees: -14,
                              parts: PropBuilder.tillLog(), scale: scale),
            EvidencePlacement(id: ev("key-log"), form: .clipboard, room: .keyNook,
                              at: keyCabinet + [0, PropBuilder.cabinetTop, 0.0], yawDegrees: 8,
                              parts: PropBuilder.keyLog(), scale: scale),
        ]
    }
}

/// The observatory's rooms. Transitional: code outside this case's diorama should read rooms from
/// `SceneLayout` (`orderedRooms`, `roomTitles`) instead of naming them (docs/specs/KIT.md, request 2).
extension RoomID {
    static let domeRoom = RoomID("domeRoom")
    static let archive = RoomID("archive")
    static let reception = RoomID("reception")
    static let giftShop = RoomID("giftShop")
    static let keyNook = RoomID("keyNook")
    static let eastStairs = RoomID("eastStairs")

    /// The observatory's rooms in the order the diorama lists them.
    static let halleyLens: [RoomID] = [.domeRoom, .archive, .reception, .giftShop, .keyNook, .eastStairs]
}
