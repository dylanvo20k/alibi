import Foundation

/// The campaign (PLAN-GAME 1.1 to 1.3): choosing, starting, resuming and closing cases, the wrong-culprit
/// choice (D4), results and progress.
extension GameStore {
    // MARK: Navigation

    /// The case select. An open case is saved and closed first.
    func openCabinet() {
        leaveCase()
        if browsingCaseID == nil { browsingCaseID = progress.lastPlayed ?? availableCases().first?.id }
        phase = .cabinet
    }

    /// The case the cabinet's pager shows.
    func browse(caseID: String) {
        guard catalog.contains(where: { $0.id == caseID }) else { return }
        browsingCaseID = caseID
    }

    /// The title screen. An open case is saved and closed first.
    func backToTitle() {
        leaveCase()
        phase = .title
    }

    /// Linear unlock over the cases that can be played (decision D28), as the case select and the Next Case
    /// button count it: a bundled case that is still hidden neither opens nor holds up the case after it.
    func isUnlocked(_ caseID: String) -> Bool { progress.isUnlocked(caseID, in: availableCases()) }

    func hasSave(_ caseID: String) -> Bool {
        if case .saved = saveStatuses[caseID] { return true }
        return false
    }

    func saveStatus(_ caseID: String) -> SaveStatus { saveStatuses[caseID] ?? .none }

    /// The newest save of a playable case, for the title's Continue.
    var continueSummary: SaveSummary? {
        saveStatuses.values.compactMap { status -> SaveSummary? in
            guard case .saved(let summary) = status, DioramaCatalog.hasDiorama(summary.caseID) else { return nil }
            return summary
        }
        .max { $0.savedAt < $1.savedAt }
    }

    // MARK: Playing

    /// Opens a case of the campaign: resumes its save when `resume` and there is one, otherwise starts it
    /// fresh (replacing any save). Modifiers are for cases already closed.
    func play(caseID: String, resume: Bool, modifiers: CaseModifiers = []) throws {
        try open(caseID: caseID, resume: resume, modifiers: modifiers, checkUnlock: true)
    }

    /// Resumes the newest save.
    func continueLastGame() throws {
        guard let summary = continueSummary else { throw CaseError.noSave }
        try play(caseID: summary.caseID, resume: true)
    }

    /// The next playable case in campaign order after the one just played, resumed if it has a save. It
    /// opens what the Next Case button offers (decision D28): a bundled case whose diorama is not built is
    /// passed over, and after the last playable case there is nothing to open.
    func playNextCase() throws {
        guard let current = caseFile?.id ?? lastResult?.caseID else { throw CaseError.unknown("") }
        guard let next = nextPlayableCase(after: current) else { throw CaseError.unknown(current) }
        try play(caseID: next.id, resume: true)
    }

    /// The case Next Case leads to after `caseID`: the next one in campaign order that can be played.
    func nextPlayableCase(after caseID: String) -> CaseFile? {
        progress.nextCase(after: caseID, in: availableCases())
    }

    /// Pause menu: saves the case and goes to the case select, on the case just left.
    func saveAndExit() {
        let id = caseFile?.id
        leaveCase()
        if let id { browsingCaseID = id }
        phase = .cabinet
    }

    /// A cold case (SF5): played like any other but never saved or counted in campaign progress.
    func play(generated caseFile: CaseFile, diorama: DioramaSpec) {
        leaveCase()
        isGeneratedCase = true
        generatedDiorama = diorama
        begin(caseFile, modifiers: [])
    }

    func open(caseID: String, resume: Bool, modifiers: CaseModifiers, checkUnlock: Bool) throws {
        guard let file = catalog.first(where: { $0.id == caseID }) else { throw CaseError.unknown(caseID) }
        guard DioramaCatalog.hasDiorama(caseID) else { throw CaseError.noDiorama(caseID) }
        if checkUnlock {
            guard isUnlocked(caseID) else { throw CaseError.locked(caseID) }
            guard modifiers.isEmpty || progress.isClosed(caseID) else { throw CaseError.modifiersLocked(caseID) }
        }
        leaveCase()
        saveWriter.drain()
        let lookup = saves.lookupGame(caseID: caseID, revision: file.meta.revision)
        if resume, case .game(let saved) = lookup {
            resumeGame(saved, file: file)
            return
        }
        if case .game = lookup { saveWriter.deleteGame(caseID: caseID) }
        saveStatuses[caseID] = lookup.isDiscarded ? .discarded : SaveStatus.none
        begin(file, modifiers: modifiers)
    }

    /// A fresh game of `file` at the briefing.
    func begin(_ file: CaseFile, modifiers: CaseModifiers) {
        adoptPendingProvider()
        let running = modifiers.applied(to: file)
        install(running, state: GameState(caseFile: running), record: PlayRecord(modifiers: modifiers))
        restoreFeatures(from: [:])
        if file.meta.order > 0, progress.lastPlayed != file.id {
            progress.lastPlayed = file.id
            saveWriter.saveProgress(progress) { [weak self] ok in self?.saveFinished(ok) }
        }
        phase = .briefing
        emit(.caseStarted(file))
    }

    /// Saves an unfinished case, then clears it. Nothing happens outside a case.
    func leaveCase() {
        guard caseFile != nil else { return }
        withdrawTurn()
        autosave()
        resetCaseState()
        adoptPendingProvider()
    }

    // MARK: The verdict

    /// After a wrong culprit: the same game continues, the verdict cleared, the result capped at 2 stars.
    func reopenCase() {
        guard pendingWrongVerdict, !record.modifiers.contains(.oneShot), let before = preVerdictState else { return }
        revealTask?.cancel()
        revealTask = nil
        state = before
        preVerdictState = nil
        pendingWrongVerdict = false
        record.reopened = true
        clearScene()
        lastAccusation = nil
        phase = .investigation
        autosave()
    }

    /// After a wrong culprit: the full reveal plays, the case closes with no stars and stays unsolved.
    func showSolution() {
        guard pendingWrongVerdict else { return }
        record.sawSolutionAfterWrongCulprit = true
        pendingWrongVerdict = false
        preVerdictState = nil
        startReveal(from: .hidingPlace)
        closeCase()
    }

    /// The one path that closes a case: the result, progress, the save, and `caseClosed`.
    func closeCase() {
        guard let caseFile, let state, let result = Scoring.result(for: caseFile, state: state, record: record) else {
            return
        }
        lastResult = result
        if !isGeneratedCase {
            if caseFile.meta.order > 0 {
                progress.record(result)
                saveWriter.saveProgress(progress) { [weak self] ok in self?.saveFinished(ok) }
            }
            saveWriter.deleteGame(caseID: caseFile.id)
            saveStatuses[caseFile.id] = SaveStatus.none
        }
        emit(.caseClosed(result))
    }

    /// The display card for the case just closed (or being decided), from the one rating.
    var lastScore: CaseScore? {
        guard let state, let caseFile else { return nil }
        guard let result = lastResult ?? Scoring.result(for: caseFile, state: state, record: record) else { return nil }
        return CaseScore(result: result, hintsUsed: state.hints.used)
    }

    // MARK: Reset

    /// Deletes progress, every save and the Cold Case results, streak and unlock (D22), and returns to the
    /// title. Settings are kept, and so are the generated case files.
    func resetProgress() {
        cancelTurn()
        resetCaseState()
        saveWriter.resetAll()
        progress = ProgressState()
        features.coldCases.resetRecords(store: self)
        lastResult = nil
        browsingCaseID = nil
        saveStatuses = [:]
        saveNotice = nil
        phase = .title
    }
}
