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
        case .title: .title
        case .cabinet: .cabinet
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
            tellsEnabled: tellsEnabled,
            activeWing: activeWing,
            revealStopsAfterAccused: pendingWrongVerdict,
            opened: opened)
        for feature in participants { feature.contribute(to: &input, store: self) }
        return input
    }

    /// The nervous tell: allowed by the case, wanted by the player (Hints), and not played with No Tell.
    var tellsEnabled: Bool {
        (caseFile?.meta.tellAllowed ?? true) && settings.hints && !record.modifiers.contains(.noTell)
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
                                                value: room(of: .evidence(evidence.id)).map(roomTitle) ?? "")
        }
        // A piece of a torn item reads as its own title, never the whole item's (D33).
        for piece in caseFile.evidence.flatMap({ $0.pieces ?? [] }) {
            out[.piece(piece.id)] = .init(label: piece.title, value: room(of: .piece(piece.id)).map(roomTitle) ?? "")
        }
        let dark = features.darkRooms.dark(in: self)
        for room in sceneLayout?.orderedRooms ?? [] {
            // The stage has no hint of its own: a dark room says so in its label, and its value is the hint.
            out[.room(room)] = dark.contains(room)
                ? .init(label: "\(roomTitle(room)), dark", value: "Double tap to light the lamp.")
                : .init(label: roomTitle(room), value: "")
        }
        return out
    }

    /// A room's name as the player reads it: the layout's title, else the built-in name.
    func roomTitle(_ room: RoomID) -> String {
        sceneLayout?.roomTitles[room] ?? room.displayName
    }

    /// Evidence taken into the notebook, out of everything in the case.
    var evidenceProgress: (found: Int, total: Int) {
        guard let caseFile else { return (0, 0) }
        let found = caseFile.evidence.filter { state?.hasCollected($0.id) == true }.count
        return (found, caseFile.evidence.count)
    }

    /// What there is to take in a room and how much of it has been taken, for the room list. A piece of a
    /// torn item counts as one thing in its own room (D38); the torn item itself lies nowhere and is counted
    /// only in `evidenceProgress`, once, when it is whole. Without a layout everything counts under any room.
    func searchProgress(in room: RoomID) -> (taken: Int, total: Int) {
        guard let caseFile else { return (0, 0) }
        let layout = sceneLayout
        let items = caseFile.evidence.filter { !$0.isTorn && (layout == nil || layout?.evidenceRoom[$0.id] == room) }
        let pieces = caseFile.evidence.flatMap { $0.pieces ?? [] }
            .filter { layout == nil || layout?.pieceRoom[$0.id] == room }
        let taken = items.filter { hasTaken($0.id) }.count + pieces.filter { hasTaken(piece: $0.id) }.count
        return (taken, items.count + pieces.count)
    }

    var isRevealRunning: Bool { phase == .verdict && !isRevealComplete }

    func hasTaken(_ evidence: EvidenceID) -> Bool { state?.hasCollected(evidence) ?? false }

    func handleSceneTap(_ target: SceneTarget) {
        switch phase {
        case .title, .briefing:
            return
        case .cabinet:
            if case .caseModel(let id) = target { browse(caseID: id) }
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
        // A tap on a dark room, or on anything of its that is out of reach, lights its lamp (D26).
        if case .room(let room) = target, features.darkRooms.isDark(room, in: self) { return lightLamp(in: room) }
        if let room = features.darkRooms.darkRoom(of: target, in: self) { return lightLamp(in: room) }
        switch target {
        case .suspect(let id):
            select(id)
        case .evidence(let id):
            examine(id)
        case .piece(let id):
            take(piece: id)   // no close-up yet: a tap takes it
        case .room(let room):
            if focusedRoom == room && examining == nil && selectedSuspect == nil { return }
            focusRoom(room)
        case .background:
            stepBack()
        case .wing(let wing):
            switchWing(wing)
        case .container(let id):
            open(container: id)
        case .caseModel, .coldCaseDrawer:
            return   // the cabinet's targets; the drawer belongs to Cold Cases
        }
    }

    /// The room a figure or a prop stands in, from the scene layout.
    func room(of target: SceneTarget) -> RoomID? {
        switch target {
        case .room(let room): room
        case .suspect(let id): sceneLayout?.suspectRoom[id]
        case .evidence(let id): sceneLayout?.evidenceRoom[id]
        case .piece(let id): sceneLayout?.pieceRoom[id]
        case .background, .wing, .caseModel, .coldCaseDrawer: nil
        case .container(let id): sceneLayout?.containerRoom[id]
        }
    }
}
