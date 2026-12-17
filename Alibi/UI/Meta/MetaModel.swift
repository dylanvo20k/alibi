// UI/Meta/MetaModel.swift
// The front of house's per-game state that lives beside the store (PLAN-GAME 1.3, 1.6): the tutorial's latched
// facts and its Skip, whether the investigation has begun (so the briefing reads as a review, QA-12), and the
// Hints setting as the scene sees it. Owned by UI. Saved with the game as the `meta` blob.
import Foundation
import Observation

@MainActor @Observable final class MetaModel: GameFeature {
    static let saveKey = "meta"

    struct Saved: Codable, Equatable {
        var caseID: String?
        var facts = TutorialFacts()
        var skipped = false
        var investigationBegun = false
    }

    private(set) var caseID: String?
    private(set) var facts = TutorialFacts()
    /// "Skip tips" was tapped in this case.
    private(set) var skipped = false
    /// The player has been in the investigation at least once in this case.
    private(set) var investigationBegun = false

    /// Mirrors of the settings, set by the front of house (`configure`). Hints off also hides the tell.
    private(set) var hintsEnabled = true
    private(set) var tutorialCompleted = false

    func configure(hints: Bool, tutorialCompleted: Bool) {
        if hintsEnabled != hints { hintsEnabled = hints }
        if self.tutorialCompleted != tutorialCompleted { self.tutorialCompleted = tutorialCompleted }
    }

    // MARK: Tutorial

    /// The coach step for the case on screen, or nil. Nothing until the model has observed this case (the coach
    /// banner observes it on screen; CORE's events do once they are emitted), so a stale case never leaks in.
    func step(caseFile: CaseFile?) -> TutorialStep? {
        guard !skipped, !tutorialCompleted, let caseID, caseFile?.id == caseID else { return nil }
        return TutorialCoach.step(facts: facts, caseFile: caseFile, enabled: hintsEnabled)
    }

    func skipTips() {
        skipped = true
    }

    /// Latches what the player has done from the store's current state. Returns true the moment the tutorial
    /// is finished (the accusation sheet opened during the tutorial), so the caller can record it.
    @discardableResult
    func observe(_ store: GameStore) -> Bool {
        let id = store.caseFile?.id
        if id != caseID { reset(for: id) }
        guard let caseFile = store.caseFile, let state = store.state else { return false }
        if store.phase == .investigation, !investigationBegun { investigationBegun = true }

        let before = step(caseFile: caseFile)
        var seen = TutorialFacts()
        seen.examined = store.examining != nil
        seen.taken = caseFile.evidence.filter { state.hasCollected($0.id) }.count
        seen.selectedSuspect = store.selectedSuspect != nil
        let replies = state.transcripts.values.joined().filter { $0.reply != nil }
        seen.replies = replies.count
        seen.brokeStory = replies.contains { $0.reply?.brokeMemories.isEmpty == false }
        seen.pins = store.statementEntries.count
        seen.accusationOpened = store.accusationOpen
        if before != nil, !facts.sawNervous, seen.replies > 0 {
            seen.sawNervous = store.sceneSnapshot.suspects.values.contains { $0.mood == .nervous }
        }
        var merged = facts
        merged.merge(seen)
        if TutorialCoach.step(facts: merged, caseFile: caseFile, enabled: hintsEnabled) == .tell,
           merged.tellShownAt == nil {
            merged.tellShownAt = merged.replies
        }
        if merged != facts { facts = merged }

        let finished = before != nil && facts.accusationOpened && caseFile.meta.isTutorial
        return finished
    }

    private func reset(for id: String?) {
        caseID = id
        facts = TutorialFacts()
        skipped = false
        investigationBegun = false
    }

    // MARK: GameFeature

    func contribute(to input: inout SceneInput, store: GameStore) {
        if !hintsEnabled { input.tellsEnabled = false }
        guard input.phase == .investigation, let caseFile = input.caseFile,
              let step = step(caseFile: caseFile) else { return }
        input.features.tutorial.highlight = TutorialCoach.target(
            for: step, caseFile: caseFile, facts: facts,
            hasTaken: { input.state?.hasCollected($0) ?? false })
    }

    func handle(_ event: GameEvent, store: GameStore) {
        switch event {
        case .caseStarted, .caseResumed, .evidenceTaken, .statementPinned, .didReply, .accusationSubmitted,
             .phaseChanged:
            observe(store)
        default:
            break
        }
    }

    func encode() -> Data? {
        try? JSONEncoder().encode(Saved(caseID: caseID, facts: facts, skipped: skipped,
                                        investigationBegun: investigationBegun))
    }

    func restore(from data: Data?) {
        guard let data, let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            reset(for: nil)
            return
        }
        caseID = saved.caseID
        facts = saved.facts
        skipped = saved.skipped
        investigationBegun = saved.investigationBegun
    }
}
