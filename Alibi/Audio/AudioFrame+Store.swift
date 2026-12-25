// Audio/AudioFrame+Store.swift
// Copies what the audio needs out of the store. Reading these properties inside
// `withObservationTracking` is what subscribes the director to them.
import Foundation

extension AudioFrame {
    @MainActor
    init(store: GameStore) {
        self.init()
        phase = switch store.phase {
        case .title, .cabinet: .home
        case .briefing: .briefing
        case .investigation: .investigation
        case .verdict: .verdict
        }
        tab = switch store.boardTab {
        case .talk: .talk
        case .notebook: .notebook
        case .people: .people
        }
        let snapshot = store.sceneSnapshot
        focus = snapshot.focus
        moods = snapshot.suspects.mapValues(\.mood)
        presentToken = snapshot.presented?.token

        selectedSuspect = store.selectedSuspect
        answeringSuspect = store.answeringSuspect
        isStreaming = store.isStreaming
        examining = store.examining
        focusedRoom = store.focusedRoom
        accusationOpen = store.accusationOpen
        accusationCulprit = store.accusationCulprit
        isJudging = store.isJudging
        findingRelation = store.lastFinding?.relation
        revealBeat = store.revealBeat
        outcome = store.state?.verdict?.rules.outcome
        questionsPerSuspect = store.questionsPerSuspect
        suspects = store.suspects.map(\.id)

        for s in suspects {
            questionsLeft[s] = store.questionsLeft(for: s)
            broken[s] = store.transcript(for: s).reduce(0) { $0 + ($1.reply?.brokeMemories.count ?? 0) }
        }
        for entry in store.notebook {
            switch entry.content {
            case .evidence: collectedCount += 1
            case .statement: pinnedCount += 1
            case .contradiction: contradictionCount += 1
            }
        }
        lampsLit = store.features.darkRooms.lit.count
        // Nothing glints in a room that is still dark.
        if let room = store.focusedRoom, let layout = store.sceneLayout, let caseFile = store.caseFile,
           !store.features.darkRooms.isDark(room, in: store) {
            undiscoveredInFocusedRoom = caseFile.evidence.contains { item in
                layout.evidenceRoom[item.id] == room && !store.hasTaken(item.id)
            }
        }
    }
}
