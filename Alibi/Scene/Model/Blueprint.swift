// Scene/Model/Blueprint.swift
import Foundation
import simd

enum FigureJoint: String, CaseIterable, Sendable {
    case root, body, head, browL, browR, eyeL, eyeR, handL, handR, prop
}

/// Colour slots. The structural slots (`night` ... `moon`) are re-tinted per `PaletteTheme`; their names now
/// mean a role (wall, floor, trim ...). Brass, paper, skins, coats and `alarm` are global.
enum PaletteColor: String, CaseIterable, Sendable {
    case night, slateDeep, slate, slateLight, plywood, walnut, velvet, brass, paper,
         lampWarm, moon, skinLight, skinMid, skinDeep, alarm
    case coat1, coat2, coat3, coat4, coat5, coat6, coat7, coat8
}

/// One per diorama, plus the case-select cabinet. Values live in `Scene/Kit/Palette*.swift`.
enum PaletteTheme: String, CaseIterable, Codable, Sendable {
    case observatory, sleeper, theatre, glasshouse, auction, lighthouse, cabinet
}

/// The sky a theme stands under (decision D36): clear has stars and a moon; a storm has low cloud and rain,
/// and neither. The moonlight is the same light in both.
enum SkyKind: String, CaseIterable, Sendable { case clear, storm }

extension PaletteTheme {
    /// Gull Rock Light stands in a storm; every other night is clear.
    var sky: SkyKind { self == .lighthouse ? .storm : .clear }
}

struct MaterialSpec: Hashable, Sendable {
    enum Finish: String, Sendable { case matte, metal, glass, velvet, emissive, unlit }
    var color: PaletteColor
    var finish: Finish
}

indirect enum ShapeSpec: Hashable, Sendable {
    case box(size: SIMD3<Float>, cornerRadius: Float)
    case sphere(radius: Float)
    case cylinder(height: Float, radius: Float)
    case cone(height: Float, radius: Float)
    case plane(width: Float, depth: Float, cornerRadius: Float)
    case lathe(profile: [SIMD2<Float>], segments: Int, sweepRadians: Float, smooth: Bool)
    case extrusion(outline: [SIMD2<Float>], depth: Float, chamfer: Float)
    case text(String, height: Float, depth: Float)
    case triangles(positions: [SIMD3<Float>], normals: [SIMD3<Float>], indices: [UInt32])
}

struct LightSpec: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case directional
        case point(radius: Float)
        case spot(innerDegrees: Float, outerDegrees: Float, radius: Float)
    }
    enum Role: Hashable, Sendable { case moon, roomLamp(RoomID), hero, selection, rim }
    var kind: Kind
    var role: Role
    var color: PaletteColor
    var intensity: Float
    var castsShadow: Bool
}

enum NodeRole: Hashable, Sendable {
    case interactable(SceneTarget, collision: ShapeSpec)
    case joint(FigureJoint)
    case figure(SuspectID)
    case evidenceProp(EvidenceID)
    case pieceProp(PieceID)          // the prop of one piece of a torn item (D33)
    case roomShell(RoomID)
    case dioramaRoot                 // what the turntable drag rotates
    case prize                       // the case's missing object
    case hidingLid                   // the lid of the prize's hiding place (becomes an `opening`, KIT)
    case skyGlow                     // an opening to the night sky that brightens while judging
    case lampGlow(RoomID)
    case wing(WingID), wingProxy(WingID)
    case opening(String)             // a lid, drawer or door that a container's tap swings open
    case facade(left: Bool)          // SF6 front panels, hinged at the outer edges
}

struct NodeSpec: Hashable, Sendable {
    var name: String
    var position: SIMD3<Float> = .zero
    var rotation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])
    var scale: SIMD3<Float> = .one
    var shape: ShapeSpec?
    var material: MaterialSpec?
    var light: LightSpec?
    var role: NodeRole?
    var castsShadow = true
    var children: [NodeSpec] = []
}

/// Where things stand, computed from the blueprint's tree (never typed in).
struct SceneLayout: Hashable, Sendable {
    struct Box: Hashable, Sendable { var center: SIMD3<Float>; var size: SIMD3<Float> }
    var bounds: Box
    var rooms: [RoomID: Box]
    var suspects: [SuspectID: Box]           // figure bounds at rest
    var suspectRoom: [SuspectID: RoomID]
    var evidence: [EvidenceID: Box]
    var evidenceRoom: [EvidenceID: RoomID]
    var hidingPlace: Box                     // where the prize is hidden (was the lens box)
    var prizeHome: Box                       // where the prize belongs (was the display case)
    var roomOrder: [RoomID] = []             // reading order for lists; replaces RoomID.allCases
    var roomTitles: [RoomID: String] = [:]
    var wings: [WingID] = []
    var wingBounds: [WingID: Box] = [:]
    var wingTitles: [WingID: String] = [:]
    var roomWing: [RoomID: WingID] = [:]
    var guestSpot: [SuspectID: SIMD3<Float>] = [:]   // Face to Face: a clear floor point beside each figure
    var evidenceContainer: [EvidenceID: String] = [:]  // concealed items only
    var containers: [String: Box] = [:]
    var containerRoom: [String: RoomID] = [:]
    var containerTitles: [String: String] = [:]      // as the player reads them ("the steward's locker")
    var pieces: [PieceID: Box] = [:]                 // the pieces of torn items (D33), each a prop of its own
    var pieceRoom: [PieceID: RoomID] = [:]
    var pieceContainer: [PieceID: String] = [:]      // concealed pieces only
    var hidingContainer: String = ""
    var prizeRoom: RoomID?
    var hidingRoom: RoomID?
    var briefingRoom: RoomID?

    /// Rooms in reading order: `roomOrder` when the builder gave one, else by raw value.
    var orderedRooms: [RoomID] {
        roomOrder.isEmpty ? rooms.keys.sorted { $0.rawValue < $1.rawValue } : roomOrder.filter { rooms[$0] != nil }
    }
}

struct SceneBlueprint: Hashable, Sendable {
    var root: NodeSpec
    var layout: SceneLayout
    var caseID: String = ""
    var theme: PaletteTheme = .observatory
    struct Stats: Hashable, Sendable { var nodes, drawnMeshes, triangles, materials, lights, shadowLights: Int }
    // `var stats: Stats` is provided in an extension by workstream K (MeshMath).
}

struct FigurePose: Hashable, Sendable {
    var joints: [FigureJoint: JointPose]
    struct JointPose: Hashable, Sendable {
        var offset: SIMD3<Float> = .zero     // from the rest position
        var euler: SIMD3<Float> = .zero      // radians
        var scale: SIMD3<Float> = .one
    }
    // Provided in an extension by workstream K (pose tables):
    //   static func resting(mood: Mood, activity: Activity, suspect: SuspectID, subdued: Bool) -> FigurePose
    //   static func blend(_ a: FigurePose, _ b: FigurePose, t: Float) -> FigurePose
    //   /// Additive motion at time `t`. `talkEnergy` decays from 1 after each talk pulse.
    //   static func motion(mood: Mood, activity: Activity, t: Float, talkEnergy: Float, reduceMotion: Bool) -> FigurePose
}
