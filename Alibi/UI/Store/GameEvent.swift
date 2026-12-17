// UI/Store/GameEvent.swift
// The store's event bus (PLAN-GAME 8.2, seams). The store emits each event exactly once per cause; features
// observe them and never call back into the store's internals. Integrator-created; owned by CORE.
import Foundation

enum GameEvent: Sendable {
    case caseStarted(CaseFile), caseResumed(CaseFile)
    case willAsk(SuspectID, text: String)
    case didReply(SuspectID, SuspectReply, move: PlayerMove)
    case evidenceTaken(EvidenceID), containerOpened(String), statementPinned(Statement)
    case hintTaken(HintStrength)
    case accusationSubmitted(Accusation), verdictReached(Verdict), caseClosed(CaseResult)
    case phaseChanged, suspended, resumed, memoryWarning
}

/// A feature that lives beside the store: it hears events, adds its field group to the scene input, and saves
/// one opaque blob with the game (`SavedGame.featureData[saveKey]`).
@MainActor protocol GameFeature: AnyObject {
    static var saveKey: String { get }
    func handle(_ event: GameEvent, store: GameStore)
    func contribute(to input: inout SceneInput, store: GameStore)
    func encode() -> Data?
    func restore(from data: Data?)
}

extension GameFeature {
    func handle(_ event: GameEvent, store: GameStore) {}
    func contribute(to input: inout SceneInput, store: GameStore) {}
    func encode() -> Data? { nil }
    func restore(from data: Data?) {}
}
