import Foundation

/// The bridge from the store to the diorama: one way, store -> `SceneInput` -> `SceneDirector` -> snapshot.
/// The stage sends back only taps, which land in `handleSceneTap(_:)`.
extension GameStore {
    /// True once the streamed reply has text (before that the suspect is thinking).
    var isStreaming: Bool { !(streamingText ?? "").isEmpty }

    /// Grows by one per streamed word, so the figure bobs in time with the text appearing.
    var talkPulse: Int {
        guard let text = streamingText else { return 0 }
        return text.split(whereSeparator: \.isWhitespace).count
    }

    var sceneInput: SceneInput {
        let scenePhase: SceneInput.Phase = switch phase {
        case .home: .title
        case .briefing: .briefing
        case .investigation: .investigation
        case .verdict: .verdict
        }
        var input = SceneInput(
            phase: scenePhase,
            caseFile: caseFile,
            state: state,
            selectedSuspect: selectedSuspect,
            answeringSuspect: answeringSuspect,
            isStreaming: isStreaming,
            talkPulse: talkPulse,
            pendingMove: pendingMove,
            isJudging: isJudging,
            examining: examining,
            focusedRoom: focusedRoom,
            accusationOpen: accusationOpen,
            accusationCulprit: accusationCulprit,
            revealBeat: revealBeat,
            tellsEnabled: caseFile?.meta.tellAllowed ?? true)
        features.contribute(to: &input, store: self)
        return input
    }

    var sceneSnapshot: SceneSnapshot {
        let snapshot = SceneDirector.snapshot(from: sceneInput, layout: sceneLayout)
        guard phase == .investigation, !accusationOpen else { return snapshot }
        return PressurePosture.apply(pressure.stances, to: snapshot)
    }

    /// What VoiceOver says for each thing in the diorama: names and short descriptions, not engine IDs.
    var sceneAccessibility: [SceneTarget: StageAccessibility] {
        var out: [SceneTarget: StageAccessibility] = [:]
        guard let caseFile else { return out }
        for suspect in caseFile.suspects {
            out[.suspect(suspect.id)] = .init(label: suspect.name, value: suspect.role)
        }
        for evidence in caseFile.evidence {
            out[.evidence(evidence.id)] = .init(label: evidence.title,
                                                value: room(of: .evidence(evidence.id))?.displayName ?? "")
        }
        for room in sceneLayout?.orderedRooms ?? [] {
            out[.room(room)] = .init(label: sceneLayout?.roomTitles[room] ?? room.displayName, value: "")
        }
        return out
    }

    /// Evidence taken into the notebook, out of everything in the case.
    var evidenceProgress: (found: Int, total: Int) {
        guard let caseFile else { return (0, 0) }
        let found = caseFile.evidence.filter { state?.hasCollected($0.id) == true }.count
        return (found, caseFile.evidence.count)
    }

    var isRevealRunning: Bool { phase == .verdict && !isRevealComplete }

    func hasTaken(_ evidence: EvidenceID) -> Bool { state?.hasCollected(evidence) ?? false }

    func handleSceneTap(_ target: SceneTarget) {
        switch phase {
        case .home, .briefing:
            return
        case .verdict:
            if isRevealRunning { skipReveal() }
            return
        case .investigation:
            break
        }
        if accusationOpen {
            if case .suspect(let id) = target, suspect(id) != nil { accusationCulprit = id }
            return
        }
        switch target {
        case .suspect(let id):
            select(id)
        case .evidence(let id):
            examine(id)
        case .room(let room):
            if focusedRoom == room && examining == nil && selectedSuspect == nil { return }
            focusRoom(room)
        case .background:
            stepBack()
        case .wing, .container, .caseModel, .coldCaseDrawer:
            return   // wings, openings and the cabinet arrive with CORE and UI (PLAN-GAME-DELTA)
        }
    }

    /// The room a figure or a prop stands in, from the scene layout.
    func room(of target: SceneTarget) -> RoomID? {
        switch target {
        case .room(let room): room
        case .suspect(let id): sceneLayout?.suspectRoom[id]
        case .evidence(let id): sceneLayout?.evidenceRoom[id]
        case .background, .wing, .caseModel, .coldCaseDrawer: nil
        case .container(let id): sceneLayout?.containerRoom[id]
        }
    }
}
