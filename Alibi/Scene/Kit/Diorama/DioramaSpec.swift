// Scene/Kit/Diorama/DioramaSpec.swift
// A diorama is a value (PLAN-GAME 4.2): wings of rooms on a column-and-storey grid, the props in them, the
// figures, the evidence, the prize, and one bespoke envelope. `DioramaBuilder` turns a spec into the same
// `SceneBlueprint` the stage already realizes. Owned by KIT; each case's spec lives in
// `Scene/Dioramas/<Case>.swift` and is owned by that case's diorama author.
import Foundation
import simd

struct DioramaSpec: Sendable {
    var caseID: String
    var plinthTitle: String               // stroke capitals, at most 24 characters
    var theme: PaletteTheme
    var envelope: DioramaEnvelope                // roof, dome, carriage body, plinth dressing, weather; façade; proxies
    var wings: [WingSpec]                 // 1...2
    var figures: [FigurePlacement]
    var evidence: [EvidencePlacement]
    var prize: PrizeSpec
    var briefingRoom: RoomID
    /// Rooms that start unlit (decision D26). Each needs a room lamp: the player lights it with a tap.
    var darkRooms: [RoomID] = []
    /// The pieces of the case's torn items (D33), one placement each. A torn item has no `EvidencePlacement`:
    /// it exists only once its pieces are found.
    var pieces: [PiecePlacement] = []
}

/// The only bespoke geometry per case, built by the case's own function (about 150 lines).
struct DioramaEnvelope: Sendable {
    var nodes: [NodeSpec] = []
    /// Two front panels, role `.facade(left:)`, at most 300 triangles together (SF6). Fully open is the cutaway.
    var facade: [NodeSpec] = []
    /// Per wing: shell, roof and lit windows merged into at most 3 meshes and 1,500 triangles (PLAN-GAME 4.5).
    /// A wing without one gets a generated proxy (its outer box, a roof slab, a lit window per room).
    var proxies: [WingID: [NodeSpec]] = [:]
    /// Bespoke geometry that belongs to one wing (its roof, its end walls): culled with the wing.
    var wingNodes: [WingID: [NodeSpec]] = [:]
}

/// A wing: at most six rooms, at most 13 m wide, 7 m tall and 5.5 m deep.
struct WingSpec: Sendable {
    var id: WingID
    var title: String
    var origin: SIMD3<Float>              // world position of the wing's left edge, floor level, z = 0
    var columnWidths: [Float]             // outer wall to outer wall, left to right
    var storeys: Int
    var storeyHeight: Float = 3
    var rooms: [RoomSpec]
}

/// One room in a wing's grid. Positions inside are in room space (see `RoomBuilder`).
struct RoomSpec: Sendable {
    var id: RoomID
    var title: String                     // as the player reads it ("Dining Saloon")
    var column: Int
    var storey: Int
    var columnSpan: Int = 1
    var shell = ShellSpec()
    var props: [PropPlacement] = []
    var lamp: LampPlacement?
    /// Named points that make the room a reusable module for generated cases (SF5):
    /// "figure", "evidence0", "evidence1" ..., "prize", "hide".
    var anchors: [String: SIMD3<Float>] = [:]
}

/// The parameters of `RoomBuilder.buildShell`.
struct ShellSpec: Sendable {
    var leftWall = true
    var rightWall = false
    var backOpenings: [RoomBuilder.Opening] = []
    var leftWindows: [RoomBuilder.Opening] = []
    var rightWindows: [RoomBuilder.Opening] = []
    var floorHoles: [SceneLayout.Box] = []
}

struct PropPlacement: Sendable {
    var parts: Parts                      // from a `PropBuilder` function
    var at: SIMD3<Float>
    var yawDegrees: Float = 0
    var opening: OpeningSpec?             // when part of the prop swings open (a container)
}

/// A lid, drawer or door. The moving part is emitted as its own node with role `.opening(id)`.
struct OpeningSpec: Sendable {
    var id: String                        // container ID, unique in the diorama; also `SceneTarget.container`
    var title: String                     // as the player reads it ("the steward's locker")
    var moving: Parts                     // in the prop's space
    var pivot: SIMD3<Float>               // in the prop's space
    var openOffset: SIMD3<Float> = .zero
    var openEulerDegrees: SIMD3<Float> = .zero
}

struct LampPlacement: Sendable {
    var lamp: PropBuilder.Lamp
    var at: SIMD3<Float>
    var yawDegrees: Float = 0
    var intensity: Float = 9_000
}

/// A figure is data (PLAN-GAME 4.3). KIT maps a look to a `FigureSpec` and a `FigureRig`.
struct FigureLook: Hashable, Sendable {
    enum Build: String, CaseIterable, Sendable { case tall, short, broad, slight, stout }
    enum Hair: String, CaseIterable, Sendable { case bun, flatCap, slick, bob, curls, bald, peakedCap, headscarf }
    enum Accessory: String, CaseIterable, Sendable {
        case collarAndGlasses, beltAndKeys, shirtAndBowTie, apron, scarf, waistcoat, uniformButtons, shawl
    }
    enum HandProp: String, CaseIterable, Sendable {
        case rolledChart, torch, flute, tray, clipboard, wateringCan, gavel, brush, lantern, none
    }
    /// The evasive gesture.
    enum Habit: String, CaseIterable, Sendable { case glasses, keys, bowTie, wringHands, checkWatch, smoothHair }

    var suspect: SuspectID
    var build: Build
    var heightScale: Float = 1            // 0.92...1.08
    var coat: PaletteColor                // .coat1 ... .coat8
    var skin: PaletteColor                // .skinLight, .skinMid, .skinDeep
    var hair: Hair
    var accessory: Accessory
    var handProp: HandProp
    var habit: Habit
}

struct FigurePlacement: Sendable {
    var look: FigureLook
    var room: RoomID
    var feet: SIMD3<Float>                // room space
    var yawDegrees: Float = 0
}

/// Generic brass evidence shapes. Decoys use the same forms, or they would be spotted by shape.
enum EvidenceForm: String, CaseIterable, Sendable {
    case ledger, ticket, memo, clipboard, keyTag, photo, envelope, tool, label, register, tube, displayCase
}

struct EvidencePlacement: Sendable {
    var id: EvidenceID
    var form: EvidenceForm
    var room: RoomID
    var at: SIMD3<Float>                  // room space
    var yawDegrees: Float = 0
    var concealedIn: String?              // an `OpeningSpec.id`
    var parts: Parts?                     // a bespoke prop instead of the form, when the case needs one
    /// Scale of the prop. Default: `PropBuilder.evidenceScale` for a form, 1 for bespoke parts (built to size).
    var scale: Float?
}

/// One piece of a torn item (D33): a prop of its own with its own tap target, found like an item. The pieces
/// of one item lie in different rooms. The fields are `EvidencePlacement`'s, keyed by the piece.
struct PiecePlacement: Sendable {
    var id: PieceID
    var form: EvidenceForm
    var room: RoomID
    var at: SIMD3<Float>                  // room space
    var yawDegrees: Float = 0
    var concealedIn: String?              // an `OpeningSpec.id`
    var parts: Parts?                     // a bespoke prop instead of the form
    /// Scale of the prop. Default: `PropBuilder.evidenceScale` for a form, 1 for bespoke parts (built to size).
    var scale: Float?
}

/// Every case has a prize: missing from its home, hidden in a container somewhere in the diorama.
struct PrizeSpec: Sendable {
    var name: String                      // "The Kestrel Violin"
    var parts: Parts
    var homeRoom: RoomID
    var home: SIMD3<Float>                // room space
    var hidingRoom: RoomID
    var hiddenIn: String                  // an `OpeningSpec.id`
    /// Size of the display volume at `home` (`SceneLayout.prizeHome`; `home` is its centre). Default: the
    /// prize's bounds grown by half.
    var display: SIMD3<Float>?
}

extension WingSpec {
    /// Column boundaries in world x, left to right (one more than there are columns).
    var boundaries: [Float] {
        columnWidths.reduce(into: [origin.x]) { $0.append($0.last! + $1) }
    }

    var width: Float { columnWidths.reduce(0, +) }
    var height: Float { Float(storeys) * storeyHeight }

    /// World y of a storey's floor top.
    func floor(storey: Int) -> Float { origin.y + Float(storey) * storeyHeight }

    /// The world x range of the interior of a room spanning `span` columns from `column`: a full wall inside
    /// the outer columns, half a partition elsewhere. Room space has its origin at the range's centre.
    func interior(column: Int, span: Int = 1) -> (x0: Float, x1: Float, width: Float) {
        let b = boundaries, t = RoomBuilder.wallThickness
        let last = min(column + span, columnWidths.count)
        let x0 = b[column] + (column == 0 ? t : t / 2)
        let x1 = b[last] - (last == columnWidths.count ? t : t / 2)
        return (x0, x1, x1 - x0)
    }

    /// World position of a room's origin.
    func roomOrigin(_ room: RoomSpec) -> SIMD3<Float> {
        let i = interior(column: room.column, span: room.columnSpan)
        return [(i.x0 + i.x1) / 2, floor(storey: room.storey), origin.z]
    }
}
