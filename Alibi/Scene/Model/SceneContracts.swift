// Scene/Model/SceneContracts.swift
import Foundation
import simd

enum RoomID: String, CaseIterable, Codable, Sendable {
    case domeRoom, archive, reception, giftShop, keyNook, eastStairs
}

enum SceneTarget: Hashable, Sendable {
    case room(RoomID)
    case suspect(SuspectID)
    case evidence(EvidenceID)
    case background
}

enum Mood: String, CaseIterable, Sendable { case calm, evasive, nervous, caught }
enum Activity: String, CaseIterable, Sendable { case idle, listening, thinking, talking }

struct SuspectVisual: Hashable, Sendable {
    var mood: Mood = .calm
    var activity: Activity = .idle
    var isSelected = false
    var isSubdued = false            // at least one story broken earlier
    var talkPulse = 0                // increments as streamed text grows
}

enum EvidenceVisual: String, Sendable { case undiscovered, examining, collected }

enum RevealBeat: Int, CaseIterable, Sendable { case accused, archive, lensFound, restored }

enum CameraFocus: Hashable, Sendable {
    case title, overview, lineup
    case room(RoomID)
    case suspect(SuspectID)
    case evidence(EvidenceID)
    case reveal(RevealBeat)
}

enum SceneLighting: Hashable, Sendable {
    case title, gala, lineup, judging
    case interrogation(SuspectID)
    case reveal(Outcome)
}

enum LensLocation: String, Sendable { case hidden, risingFromBox, onDisplay }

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
    var presented: PresentedProp?
    var accused: SuspectID?          // lineup and reveal
    var culprit: SuspectID?          // set only from RevealBeat.restored onward
    var lens: LensLocation = .hidden
}

/// Everything the director needs, copied out of GameStore. Plain data.
struct SceneInput: Sendable {
    enum Phase: Sendable { case home, briefing, investigation, verdict }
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
}

// Declared and implemented by its owner (see PLAN-3D section 7):
// struct SceneDirector: Sendable {
//     static let tellsEnabled = true
//     static func snapshot(from input: SceneInput) -> SceneSnapshot
// }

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
