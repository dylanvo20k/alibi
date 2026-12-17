// Scene/Dioramas/KestrelViolin.swift
// The Kestrel Violin: the Aurora Limited sleeping car, snowed in at Halvard Pass, as a `DioramaSpec` (PLAN-GAME
// 3 "Case 2", 4.2). One car sliced lengthwise on its bogies, its roof lifted off above it: Luggage Van, Galley,
// Dining Saloon, Compartments and Conductor's Cabin in a row. Owned by DIO-kestrel (docs/specs/DIO-kestrel.md).
// Props are in `Scene/Kit/Props/KestrelViolinProps.swift`, the envelope in
// `Scene/Kit/Envelopes/KestrelViolinEnvelope.swift`, the theme in `Scene/Kit/Palette+KestrelViolin.swift`.
import Foundation
import simd

extension DioramaCatalog {
    static func kestrelViolin() -> DioramaSpec? { KestrelViolinDiorama.spec() }
}

enum KestrelViolinDiorama {
    typealias K = KestrelViolinProps

    static let caseID = "kestrel-violin"
    static let wingID = WingID("aurora")

    // Room IDs, verbatim from the case's content (`meta.audio.rooms`, `Whereabouts.room`, walkthrough staging).
    static let luggageVan = RoomID("luggageVan")
    static let galley = RoomID("galley")
    static let diningSaloon = RoomID("diningSaloon")
    static let compartments = RoomID("compartments")
    static let conductorCabin = RoomID("conductorCabin")
    /// Left to right along the car, as the plan describes it.
    static let rooms: [RoomID] = [luggageVan, galley, diningSaloon, compartments, conductorCabin]

    // Containers (`OpeningSpec.id`).
    static let stewardsLocker = "stewardsLocker"
    static let breadBin = "breadBin"

    static func ev(_ s: String) -> EvidenceID { EvidenceID(rawValue: s) }
    static func who(_ s: String) -> SuspectID { SuspectID(rawValue: s) }

    /// One car on a single storey. Storey 0 is left empty: it is the metre of air under the car where the
    /// bogies stand (the builder puts the plinth under the lowest floor). Columns 0 and 6 are left empty too,
    /// so the plinth runs on past the car's ends for the points lamp and the drift.
    static let wingShape = WingSpec(id: wingID, title: "The Aurora Limited", origin: [-6.5, 0, 0],
                                    columnWidths: [0.6, 2.3, 2.45, 2.6, 2.5, 2.0, 0.54], storeys: 2, storeyHeight: 1.0,
                                    rooms: [])
    static let carStorey = 1
    static let lampIntensity: Float = 9_000

    static func spec() -> DioramaSpec {
        var wing = wingShape
        wing.rooms = [luggageVanRoom(), galleyRoom(), saloonRoom(), compartmentsRoom(), cabinRoom()]
        return DioramaSpec(
            caseID: caseID, plinthTitle: "The Aurora Limited", theme: .sleeper,
            envelope: KestrelViolinEnvelope.envelope(car: car, wing: wingID), wings: [wing], figures: figures(),
            evidence: evidence(),
            prize: PrizeSpec(name: "The Kestrel Violin", parts: violin(), homeRoom: compartments, home: violinRestsAt,
                             hidingRoom: galley, hiddenIn: breadBin, display: [0.72, 0.1, 0.28]),
            briefingRoom: compartments)
    }

    /// The car in world space, for the envelope.
    static var car: KestrelViolinEnvelope.Car {
        let b = wingShape.boundaries
        let a = DioramaBuilder.plinthInset
        return KestrelViolinEnvelope.Car(
            x0: b[1], x1: b[b.count - 2], floor: wingShape.floor(storey: carStorey),
            ground: wingShape.origin.y - RoomBuilder.slabThickness,
            plinth: (lo: [b[0] - a, RoomBuilder.backFace - RoomBuilder.wallThickness - a],
                     hi: [b[b.count - 1] + a, RoomBuilder.front + a]))
    }

    static func width(_ column: Int) -> Float { wingShape.interior(column: column).width }

    /// A carriage window in a back wall, with its frame.
    static func window(_ o: RoomBuilder.Opening) -> PropPlacement {
        PropPlacement(parts: PropBuilder.window(width: o.width, height: o.height),
                      at: [o.center, o.bottom + o.height / 2, RoomBuilder.backFace - 0.075])
    }

    static func curtains(_ o: RoomBuilder.Opening) -> PropPlacement {
        PropPlacement(parts: K.curtains(width: o.width, height: o.height),
                      at: [o.center, o.bottom + o.height / 2, RoomBuilder.backFace])
    }

    static func sconce(_ at: SIMD3<Float>, yaw: Float = 0) -> LampPlacement {
        LampPlacement(lamp: K.carriageSconce(), at: at, yawDegrees: yaw, intensity: lampIntensity)
    }

    /// The violin as the prize: rolled 20 degrees so its top turns toward the camera as it rises from the bin and
    /// as it lies back in its case.
    static func violin() -> Parts {
        var p = Parts()
        p.append(K.violin(), rotation: MeshMath.rotation(pitch: 20))
        return p
    }

    // MARK: Luggage Van

    static let vanDoor = RoomBuilder.Opening(center: -0.25, bottom: 0.05, width: 1.0, height: 2.15)
    static let tagDesk = SIMD3<Float>(0.58, 0, -1.55)
    static let musicTrunk = SIMD3<Float>(0.3, 0, 0.3)
    static let musicTrunkSize = SIMD3<Float>(0.75, 0.52, 0.45)

    /// The sliding door half open on the night, trunks and parcels, Fenn's music trunk, the tag desk and its book.
    static func luggageVanRoom() -> RoomSpec {
        let hx = width(1) / 2
        return RoomSpec(
            id: luggageVan, title: "Luggage Van", column: 1, storey: carStorey,
            shell: ShellSpec(backOpenings: [vanDoor]),
            props: [
                PropPlacement(parts: K.slidingVanDoor(width: vanDoor.width, height: vanDoor.height),
                              at: [vanDoor.center, vanDoor.bottom, RoomBuilder.backFace]),
                PropPlacement(parts: K.luggageRack(width: 1.5), at: [-hx, 0, -0.95], yawDegrees: 90),
                PropPlacement(parts: K.trunk([0.8, 0.45, 0.5]), at: [-0.72, 0, -1.45], yawDegrees: 90),
                PropPlacement(parts: K.trunk([0.6, 0.34, 0.42], body: Palette.velvet), at: [-0.7, 0.45, -1.45],
                              yawDegrees: 84),
                PropPlacement(parts: K.trunk([0.7, 0.4, 0.45], body: Palette.trim), at: [-0.76, 0, -0.55], yawDegrees: 90),
                PropPlacement(parts: K.trunk(musicTrunkSize, label: true), at: musicTrunk, yawDegrees: -14),
                PropPlacement(parts: K.tagDesk(), at: tagDesk, yawDegrees: -6),
                PropPlacement(parts: K.mailSacks(), at: [-0.62, 0, 0.85], yawDegrees: 20),
            ],
            lamp: sconce([0.66, 2.38, RoomBuilder.backFace]),
            anchors: ["figure": [0.25, 0, 1.4], "evidence0": tagDesk + [0, K.tagDeskTop, 0.05],
                      "evidence1": musicTrunk + [0, musicTrunkSize.y, 0], "hide": musicTrunk])
    }

    // MARK: Galley

    static let galleyDoor = RoomBuilder.Opening(center: -1.35, bottom: 0, width: 0.8, height: 2.05)
    static let galleyWindow = RoomBuilder.Opening(center: 0.45, bottom: 1.4, width: 0.8, height: 0.75)
    static let counter = SIMD3<Float>(0.4, 0, RoomBuilder.backFace + K.counterDepth / 2)
    static let counterLength: Float = 1.45
    static let locker = SIMD3<Float>(-width(2) / 2 + K.lockerSize.x / 2, 0, RoomBuilder.backFace + K.lockerSize.z / 2)
    static let keyHook = SIMD3<Float>(-0.49, 1.45, RoomBuilder.backFace)
    static let bin = SIMD3<Float>(0.75, K.counterTop, RoomBuilder.backFace + 0.28)
    static let orderSlips = SIMD3<Float>(0.27, K.counterTop, -1.98)
    static let hale = SIMD3<Float>(-0.4, 0, 0.5)

    /// The steward's galley: the doorway to the van with the key hook beside it, the locker, the counter with
    /// the order slips and the bread bin, a cup shelf, a window over the counter. Rufus Hale.
    static func galleyRoom() -> RoomSpec {
        var binLid = Parts()
        binLid.append(K.breadBinLid())
        var lockerDoor = Parts()
        lockerDoor.append(K.stewardsLockerDoor())
        return RoomSpec(
            id: galley, title: "Galley", column: 2, storey: carStorey,
            shell: ShellSpec(backOpenings: [galleyWindow], leftWindows: [galleyDoor]),
            props: [
                window(galleyWindow),
                PropPlacement(parts: K.galleyCounter(length: counterLength), at: counter),
                PropPlacement(parts: K.stewardsLocker(), at: locker,
                              opening: OpeningSpec(id: stewardsLocker, title: "the steward's locker", moving: lockerDoor,
                                                   pivot: K.lockerHinge, openEulerDegrees: [0, 105, 0])),
                PropPlacement(parts: K.breadBin(), at: bin,
                              opening: OpeningSpec(id: breadBin, title: "the bread bin", moving: binLid,
                                                   pivot: K.breadBinHinge, openEulerDegrees: [-100, 0, 0])),
                PropPlacement(parts: K.cupShelf(width: 0.8),
                              at: [galleyWindow.center, galleyWindow.bottom + galleyWindow.height + 0.08, RoomBuilder.backFace]),
            ],
            lamp: sconce([-0.22, 2.1, RoomBuilder.backFace]),
            anchors: ["figure": hale, "evidence0": orderSlips, "evidence1": [0.55, 0, 1.3], "hide": bin])
    }

    // MARK: Dining Saloon

    static let pianoWindow = RoomBuilder.Opening(center: -0.55, bottom: 1.45, width: 0.7, height: 0.75)
    static let tableWindow = RoomBuilder.Opening(center: 0.62, bottom: 1.0, width: 0.85, height: 0.95)
    static let table = SIMD3<Float>(0.62, 0, RoomBuilder.backFace + 0.37)
    static let fenn = SIMD3<Float>(0.0, 0, 0.9)

    /// Where the recital was: the upright piano and its stool, a table for two under the window with cocoa
    /// cups and the table lamp, banquettes, curtains. Odile Fenn by the piano.
    static func saloonRoom() -> RoomSpec {
        let hx = width(3) / 2
        return RoomSpec(
            id: diningSaloon, title: "Dining Saloon", column: 3, storey: carStorey,
            shell: ShellSpec(backOpenings: [pianoWindow, tableWindow]),
            props: [
                window(pianoWindow), window(tableWindow), curtains(pianoWindow), curtains(tableWindow),
                PropPlacement(parts: K.piano(), at: [-0.55, 0, RoomBuilder.backFace + 0.25]),
                PropPlacement(parts: K.pianoStool(), at: [-0.5, 0, -1.4]),
                PropPlacement(parts: K.rug([1.7, 1.3]), at: [0, 0, 0.75]),
                PropPlacement(parts: K.saloonTable(), at: table),
                PropPlacement(parts: K.banquette(width: 0.7), at: [0.12, 0, table.z], yawDegrees: 90),
                PropPlacement(parts: K.banquette(width: 0.7), at: [hx - 0.23, 0, table.z], yawDegrees: -90),
            ],
            lamp: LampPlacement(lamp: K.tableLamp(), at: table + [0, K.tableTop, -0.15], intensity: lampIntensity),
            anchors: ["figure": fenn, "evidence0": table + [-0.12, K.tableTop, 0.12],
                      "evidence1": [-0.55, 1.29, RoomBuilder.backFace + 0.2]])
    }

    // MARK: Compartments

    static let partitionZ: Float = 0.7
    static let crossPartitionX: Float = 0.47
    static let berthWindow = RoomBuilder.Opening(center: -0.37, bottom: 0.95, width: 0.8, height: 0.75)
    static let berth = SIMD3<Float>(-0.37, 0, RoomBuilder.backFace + K.berthDepth / 2)
    static let violinCase = SIMD3<Float>(-0.33, K.berthTop, -1.95)
    /// The violin's centre when it is back in its case (the well sits a little toward the case's wide end).
    static let violinRestsAt = violinCase + [-0.06, 0.12, 0]
    static let glove = SIMD3<Float>(0.35, 0.01, 1.5)

    /// Compartment 3 behind its glazed corridor partition, the door slid open: the berth with the open violin
    /// case, the folded upper berth, the window. A slice of Compartment 4 behind its shut door. The corridor in
    /// front with its runner and the grey glove.
    static func compartmentsRoom() -> RoomSpec {
        let w = width(4)
        let doors = [
            K.CompartmentDoor(centre: -0.3, width: 0.62, open: true, number: "3"),
            K.CompartmentDoor(centre: 0.82, width: 0.56, open: false, number: "4"),
        ]
        return RoomSpec(
            id: compartments, title: "Compartments", column: 4, storey: carStorey,
            shell: ShellSpec(backOpenings: [berthWindow]),
            props: [
                window(berthWindow), curtains(berthWindow),
                PropPlacement(parts: K.berth(length: 1.5), at: berth),
                PropPlacement(parts: K.foldedUpperBerth(length: 1.5), at: [berth.x, 2.0, RoomBuilder.backFace]),
                PropPlacement(parts: K.berth(length: 0.62), at: [0.85, 0, berth.z]),
                PropPlacement(parts: K.crossPartition(length: partitionZ - 0.03 - RoomBuilder.backFace),
                              at: [crossPartitionX, 0, RoomBuilder.backFace]),
                PropPlacement(parts: K.corridorPartition(width: w, doors: doors), at: [0, 0, partitionZ]),
                PropPlacement(parts: K.runner(length: w - 0.05), at: [0, 0, 1.55]),
            ],
            lamp: sconce([0.22, 1.85, RoomBuilder.backFace]),
            anchors: ["figure": [-0.5, 0, 1.65], "evidence0": violinCase, "evidence1": glove, "prize": violinRestsAt])
    }

    // MARK: Conductor's Cabin

    static let cabinWindow = RoomBuilder.Opening(center: -0.4, bottom: 1.25, width: 0.6, height: 0.8)
    static let desk = SIMD3<Float>(0.4, 0, RoomBuilder.backFace + K.deskDepth / 2)
    static let punchCard = desk + [0, K.deskTop, 0.09]
    static let brandt = SIMD3<Float>(-0.3, 0, 0.85)
    static let gloveBox = SIMD3<Float>(-0.55, 0, -0.2)

    /// The conductor's cabin at the end of the car: the flap desk and pigeonholes with the punch card, the stove,
    /// his spare greatcoat, the box of stray gloves. Ansel Brandt.
    static func cabinRoom() -> RoomSpec {
        let hx = width(5) / 2
        return RoomSpec(
            id: conductorCabin, title: "Conductor's Cabin", column: 5, storey: carStorey,
            // Column 6 is empty plinth, so the car's end wall is this room's to build.
            shell: ShellSpec(rightWall: true, backOpenings: [cabinWindow]),
            props: [
                window(cabinWindow),
                PropPlacement(parts: K.conductorDesk(width: 0.8), at: desk),
                PropPlacement(parts: K.stove(), at: [-0.6, 0, -1.72]),
                PropPlacement(parts: K.coatHooks(coat: Palette.coat(.coat4)), at: [-hx, 0, -0.85], yawDegrees: 90),
                PropPlacement(parts: K.strayGloveBox(), at: gloveBox, yawDegrees: 12),
            ],
            lamp: sconce([0.4, 2.05, RoomBuilder.backFace]),
            anchors: ["figure": brandt, "evidence0": punchCard, "evidence1": [0.6, 0, -1.2]])
    }

    // MARK: People and things

    static func figures() -> [FigurePlacement] {
        [
            FigurePlacement(look: FigureLook(suspect: who("hale"), build: .stout, heightScale: 0.98, coat: .coat3,
                                             skin: .skinMid, hair: .slick, accessory: .shirtAndBowTie, handProp: .tray,
                                             habit: .bowTie),
                            room: galley, feet: hale, yawDegrees: 12),
            FigurePlacement(look: FigureLook(suspect: who("brandt"), build: .tall, heightScale: 1.04, coat: .coat4,
                                             skin: .skinLight, hair: .peakedCap, accessory: .uniformButtons,
                                             handProp: .lantern, habit: .checkWatch),
                            room: conductorCabin, feet: brandt, yawDegrees: -14),
            FigurePlacement(look: FigureLook(suspect: who("fenn"), build: .slight, coat: .coat6, skin: .skinDeep,
                                             hair: .bun, accessory: .shawl, handProp: .rolledChart, habit: .smoothHair),
                            room: diningSaloon, feet: fenn, yawDegrees: 18),
        ]
    }

    static func evidence() -> [EvidencePlacement] {
        [
            EvidencePlacement(id: ev("violin-case"), form: .displayCase, room: compartments, at: violinCase,
                              parts: K.violinCase()),
            EvidencePlacement(id: ev("order-slips"), form: .ticket, room: galley, at: orderSlips, yawDegrees: 10),
            EvidencePlacement(id: ev("key-hook"), form: .keyTag, room: galley, at: keyHook, parts: K.keyHook()),
            EvidencePlacement(id: ev("telegram"), form: .memo, room: galley,
                              at: locker + [0, K.lockerShelf, 0.02], yawDegrees: 4, concealedIn: stewardsLocker,
                              scale: 1),
            EvidencePlacement(id: ev("punch-card"), form: .clipboard, room: conductorCabin, at: punchCard, yawDegrees: 90),
            EvidencePlacement(id: ev("tag-book"), form: .register, room: luggageVan, at: tagDesk + [0, K.tagDeskTop, 0.05],
                              yawDegrees: -8),
            EvidencePlacement(id: ev("glove"), form: .label, room: compartments, at: glove, yawDegrees: 25,
                              parts: K.glove(), scale: PropBuilder.evidenceScale),
        ]
    }
}
