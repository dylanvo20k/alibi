import Foundation

/// What a case card and Continue show about a save, without decoding it again.
struct SaveSummary: Sendable, Hashable {
    var caseID: String
    var title: String
    var questionsUsed: Int
    var phase: SavedGame.Phase
    var savedAt: Date
}

enum SaveStatus: Sendable, Hashable {
    case none
    case saved(SaveSummary)
    /// The save could not be used and was removed: "This case was updated. Your notes were cleared."
    case discarded
}

extension SaveLookup {
    var isDiscarded: Bool { if case .discarded = self { true } else { false } }
}

/// Autosave and resume (PLAN-GAME 1.4), and the feature save blobs.
extension GameStore {
    static let saveFailedNotice = "Couldn't save your progress. The game will keep trying."

    // MARK: Features

    /// Everything that hears events and saves a blob: the hub, then the merged features that conform to
    /// `GameFeature` (found at run time, so the store names no conformance), then registered features.
    var participants: [any GameFeature] {
        var list = features.all
        if let pressure = (pressure as AnyObject) as? any GameFeature { list.append(pressure) }
        if let overheard, let feature = (overheard as AnyObject) as? any GameFeature { list.append(feature) }
        list += registeredFeatures
        return list
    }

    /// Adds a feature that lives outside the hub (the monologue, rewind, the replay). A feature with the same
    /// save key replaces the earlier one.
    func register(_ feature: any GameFeature) {
        let key = type(of: feature).saveKey
        registeredFeatures.removeAll { type(of: $0).saveKey == key || $0 === feature }
        registeredFeatures.append(feature)
    }

    func unregister(_ feature: any GameFeature) {
        registeredFeatures.removeAll { $0 === feature }
    }

    /// Every participant's blob, keyed by its save key.
    func featureData() -> [String: Data] {
        var data: [String: Data] = [:]
        for feature in participants {
            let key = type(of: feature).saveKey
            assert(data[key] == nil, "Two features share the save key \(key)")
            if let blob = feature.encode() { data[key] = blob }
        }
        return data
    }

    /// Gives each participant its blob; a fresh case passes none, which means "start clean".
    func restoreFeatures(from data: [String: Data]) {
        for feature in participants { feature.restore(from: data[type(of: feature).saveKey]) }
    }

    // MARK: Saving

    /// The game as it would be saved now, or nil when there is nothing to save (no case, a closed case,
    /// a cold case).
    func makeSavedGame(at date: Date = .now) -> SavedGame? {
        guard let caseFile, var saved = state, !isGeneratedCase else { return nil }
        var record = record
        let savePhase: SavedGame.Phase
        switch phase {
        case .briefing:
            savePhase = .briefing
        case .investigation:
            savePhase = .investigation
        case .verdict:
            // Waiting at the reopen choice: keep the game from before the verdict, already counted as
            // reopened, so closing the app here cannot dodge the cap.
            guard pendingWrongVerdict, let before = preVerdictState else { return nil }
            saved = before
            record.reopened = true
            savePhase = .investigation
        case .title, .cabinet:
            return nil
        }
        let minds = Dictionary(caseFile.suspects.map { suspect in
            (suspect.id, mindSnapshots[suspect.id]
                ?? MindArchive.snapshot(of: suspect, in: caseFile, transcript: saved.transcripts[suspect.id] ?? []))
        }, uniquingKeysWith: { first, _ in first })
        return SavedGame(caseID: caseFile.id, caseRevision: caseFile.meta.revision, phase: savePhase, state: saved,
                         minds: minds, record: record, featureData: featureData(), savedAt: date,
                         opened: opened, activeWing: activeWing)
    }

    /// Writes the game in the background; the newest write wins. Called after every completed move.
    func autosave() {
        guard let game = makeSavedGame() else { return }
        saveStatuses[game.caseID] = .saved(summary(of: game))
        saveWriter.saveGame(game) { [weak self] ok in self?.saveFinished(ok) }
    }

    /// Waits for every queued write (tests, and before the app is suspended).
    func flushSaves() async {
        await saveWriter.flush()
    }

    func saveFinished(_ ok: Bool) {
        if ok {
            saveFailures = 0
            saveNotice = nil
        } else {
            saveFailures += 1
            saveNotice = Self.saveFailedNotice
        }
    }

    func summary(of game: SavedGame) -> SaveSummary {
        let cap: Int
        let title: String
        if let file = catalog.first(where: { $0.id == game.caseID }) {
            cap = game.record.modifiers.questionCap(for: file)
            title = file.title
        } else if let caseFile, caseFile.id == game.caseID {
            cap = caseFile.questionsPerSuspect     // the running file already has its modifiers applied
            title = caseFile.title
        } else {
            cap = 0
            title = game.caseID
        }
        return SaveSummary(caseID: game.caseID, title: title, questionsUsed: game.questionsUsed(cap: cap),
                           phase: game.phase, savedAt: game.savedAt)
    }

    /// Reads every campaign case's save once (at launch). Unusable saves are removed and remembered.
    func refreshSaveStatuses() {
        saveWriter.drain()
        var statuses: [String: SaveStatus] = [:]
        for file in catalog {
            switch saves.lookupGame(caseID: file.id, revision: file.meta.revision) {
            case .none: break
            case .discarded: statuses[file.id] = .discarded
            case .game(let game): statuses[file.id] = .saved(summary(of: game))
            }
        }
        saveStatuses = statuses
    }

    // MARK: Resuming

    func resumeGame(_ saved: SavedGame, file: CaseFile) {
        adoptPendingProvider()
        let running = saved.record.modifiers.applied(to: file)
        install(running, state: saved.state, record: saved.record)
        opened = saved.opened
        activeWing = saved.activeWing
        rebuildMinds(from: saved.minds)
        restoreFeatures(from: saved.featureData)
        saveStatuses[file.id] = .saved(summary(of: saved))
        phase = saved.phase == .briefing ? .briefing : .investigation
        emit(.caseResumed(file))
    }
}

extension GameStore {
    /// Resumes `file` from its save without the campaign's diorama and unlock checks (tests, and cases loaded
    /// from elsewhere). False when there is no usable save.
    @discardableResult
    func resumeSave(of file: CaseFile) -> Bool {
        leaveCase()
        saveWriter.drain()
        guard case .game(let saved) = saves.lookupGame(caseID: file.id, revision: file.meta.revision) else {
            return false
        }
        resumeGame(saved, file: file)
        return true
    }
}
