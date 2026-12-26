// Scene/Model/SceneContracts.swift
import Foundation
import simd

/// A room of a diorama. Each `DioramaSpec` names its own rooms; the layout lists them in order
/// (`SceneLayout.roomOrder`). Encodes as a plain string.
struct RoomID: RawRepresentable, Hashable, Codable, Sendable {
    var rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    init(_ rawValue: String) { self.rawValue = rawValue }
}

/// A wing of a diorama: at most six rooms; exactly one wing is active at a time (PLAN-GAME 4.5).
struct WingID: RawRepresentable, Hashable, Codable, Sendable {
    var rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    init(_ rawValue: String) { self.rawValue = rawValue }
}

enum SceneTarget: Hashable, Sendable {
    case room(RoomID)
    case suspect(SuspectID)
    case evidence(EvidenceID)
    case piece(PieceID)              // one piece of a torn item (D33); a tap takes it
    case background
    case wing(WingID)                // the inactive wing's proxy
    case container(String)           // something that opens (a drawer, a lid, a coat)
    case caseModel(String)           // a miniature on the case-select cabinet, by case ID
    case coldCaseDrawer
}

enum Mood: String, CaseIterable, Sendable { case calm, evasive, nervous, caught }
enum Activity: String, CaseIterable, Sendable { case idle, listening, thinking, talking }

struct SuspectVisual: Hashable, Sendable {
    var mood: Mood = .calm
    var activity: Activity = .idle
    var isSelected = false
    var isSubdued = false            // at least one story broken earlier
    var talkPulse = 0                // increments as streamed text grows
    var visiting: SuspectID?         // Face to Face: standing at this host's guest spot
}

enum EvidenceVisual: String, Sendable { case undiscovered, examining, collected }

/// The four generic reveal beats: the accused, the prize's hiding place, the prize found, the prize restored.
enum RevealBeat: Int, CaseIterable, Sendable { case accused, hidingPlace, prizeFound, restored }

enum CameraFocus: Hashable, Sendable {
    case title, overview, lineup
    case cabinet                     // the case-select shelf
    case room(RoomID)
    case suspect(SuspectID)
    case evidence(EvidenceID)
    case container(String)
    case faceToFace(host: SuspectID, visitor: SuspectID)
    case reveal(RevealBeat)
}

enum SceneLighting: Hashable, Sendable {
    case title, gala, lineup, judging
    case interrogation(SuspectID)
    case reveal(Outcome)
}

/// Where the case's prize is: in its hiding place, rising out of it, or back home.
enum PrizeLocation: String, Sendable { case hidden, risingFromHide, onDisplay }

struct PresentedProp: Hashable, Sendable {
    var to: SuspectID
    var evidence: EvidenceID?        // nil: a statement, shown as a paper card
    var token: UUID                  // changes for each presentation
}

struct SceneSnapshot: Hashable, Sendable {
    var focus: CameraFocus = .title
    var lighting: SceneLighting = .title
    var suspects: [SuspectID: SuspectVisual] = [:]
    var evidence: [EvidenceID: EvidenceVisual] = [:]
    var pieces: [PieceID: EvidenceVisual] = [:]     // pieces of torn items (D33): undiscovered, then collected
    var presented: PresentedProp?
    var accused: SuspectID?          // lineup and reveal
    var culprit: SuspectID?          // set only from RevealBeat.restored onward
    var prize: PrizeLocation = .hidden
    var wing: WingID?                // active wing; nil means the layout's first
    var highlight: SceneTarget?      // tutorial coach line, hints: a stronger glint
    var opened: Set<String> = []     // containers standing open
    var opening: Float = 1           // the façade: 0 closed ... 1 fully open (SF6, cosmetic only)
    var dark: Set<RoomID> = []       // rooms whose lamp is not lit yet (D26); empty in the reveal
}

/// Everything the director needs, copied out of GameStore. Plain data.
struct SceneInput: Sendable {
    enum Phase: Sendable { case title, cabinet, briefing, investigation, verdict }
    var phase: Phase
    var caseFile: CaseFile?
    var state: GameState?
    var selectedSuspect: SuspectID?
    var answeringSuspect: SuspectID?
    var isStreaming: Bool
    var talkPulse: Int
    var pendingMove: PlayerMove?
    var isJudging: Bool
    var examining: EvidenceID?
    var focusedRoom: RoomID?
    var accusationOpen: Bool
    var accusationCulprit: SuspectID?
    var revealBeat: RevealBeat?
    /// The tell (nervous suspects). Off when the case or the Hints setting says so (PLAN-GAME 2.2, 1.5).
    var tellsEnabled = true
    var activeWing: WingID?
    /// After a wrong accusation the reveal stops after beat 1 so the solution is not spoiled (PLAN-GAME 1.3).
    var revealStopsAfterAccused = false
    var opened: Set<String> = []
    /// One plain field group per feature; each feature fills only its own (see `FeatureSceneInput`).
    var features = FeatureSceneInput()
}

// Declared and implemented by its owner (see PLAN-3D section 7, PLAN-GAME-DELTA):
// struct SceneDirector: Sendable {
//     static func snapshot(from input: SceneInput, layout: SceneLayout? = nil) -> SceneSnapshot
// }
// It calls each feature director in Scene/Model/Directors/ after its own work.

struct CameraShot: Hashable, Sendable {
    var target: SIMD3<Float>
    var yaw: Float                   // radians around +Y, 0 looks along -Z
    var pitch: Float                 // radians, positive looks down
    var distance: Float
    var fieldOfViewDegrees: Float
}

// Declared and implemented by its owner (see PLAN-3D section 7):
// struct ShotPlanner: Sendable {
//     /// `covered` is the fraction of the view hidden at each edge (sheet, reserved regions).
//     static func shot(for focus: CameraFocus, layout: SceneLayout, aspect: Float,
//                      covered: Covered) -> CameraShot
//     struct Covered: Hashable, Sendable { var top: Float = 0, bottom: Float = 0, leading: Float = 0, trailing: Float = 0 }
// }
