import Foundation

/// Pause and app lifecycle (PLAN-GAME 1.7, 6.6), and adopting a model that became ready late (QA-18).
extension GameStore {
    /// The app is leaving the foreground (a call, Control Center, the home screen). A reply in flight is
    /// cancelled and refunded, its text goes back into the field, the game is saved, and the stage freezes.
    func sceneDidBecomeInactive() {
        guard !isSuspended else { return }
        withdrawTurn()
        generations.preemptBackground()
        autosave()
        isSuspended = true
        emit(.suspended)
    }

    func sceneDidBecomeActive() {
        guard isSuspended else { return }
        isSuspended = false
        emit(.resumed)
    }

    /// Keeps only the selected suspect's model session; the others are made again, with the engine's recap,
    /// the next time they are asked. Background talk is cancelled.
    func handleMemoryWarning() {
        let keep = answeringSuspect ?? selectedSuspect
        interrogators = interrogators.filter { $0.key == keep }
        generations.preemptBackground()
        emit(.memoryWarning)
    }

    /// A better provider is available (Debug: the model finished loading after launch). It is used at once
    /// when no case is open, otherwise from the next case, so an interview never changes voice midway.
    /// `apply` runs when it is adopted, for anything else that follows the provider (overheard talk).
    func adoptProvider(_ provider: any AIProvider, apply: @escaping @MainActor (GameStore) -> Void = { _ in }) {
        pendingProvider = (provider, apply)
        if caseFile == nil { adoptPendingProvider() }
    }

    func adoptPendingProvider() {
        guard caseFile == nil, let pending = pendingProvider else { return }
        pendingProvider = nil
        provider = pending.provider
        mode = pending.provider.mode
        pressure = PressureTracker(provider: pending.provider)
        pending.apply(self)
    }

    /// True while a better provider waits for the current case to end.
    var hasPendingProvider: Bool { pendingProvider != nil }
}
