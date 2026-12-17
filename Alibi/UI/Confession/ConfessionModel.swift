// UI/Confession/ConfessionModel.swift
// SF8 The Confession: the culprit's words after a proven case, or the non-confession after a weak one, streamed
// one checked sentence at a time. Owned by SGT; lives in `store.features.confession`.
import Foundation
import Observation

@MainActor @Observable final class ConfessionModel: GameFeature {
    static let saveKey = "confession"

    /// What makes one verdict different from another, for the cache.
    struct Key: Hashable {
        var caseID: String
        var accused: SuspectID
        var outcome: Outcome
        var questionsUsed: Int
        var notebookCount: Int
    }

    /// The culprit's name and role, for the card; set when speaking begins.
    private(set) var brief: ConfessionBrief?
    /// The sentences released so far.
    private(set) var text = ""
    /// The finished confession.
    private(set) var line: ConfessionLine?
    private(set) var isSpeaking = false
    @ObservationIgnored private(set) var key: Key?

    private let makeVoice: @MainActor (AIMode, CaseFile) -> any Confessing
    /// Speaks when the generation lane is held by other work.
    private let busyVoice: any Confessing
    private var generation = 0
    @ObservationIgnored private var lane: (lane: GenerationLane, id: UUID)?
    /// The confession in flight. Internal so tests can await it.
    @ObservationIgnored var activeSpeech: Task<Void, Never>?

    init(makeVoice: @escaping @MainActor (AIMode, CaseFile) -> any Confessing = { MonologueFeature.makeConfessor(mode: $0, caseFile: $1) },
         busyVoice: any Confessing = ScriptedConfession()) {
        self.makeVoice = makeVoice
        self.busyVoice = busyVoice
    }

    // MARK: When it applies

    /// The cache key for the store's current verdict, or nil before there is one.
    static func key(for store: GameStore) -> Key? {
        guard let caseFile = store.caseFile, let state = store.state, let outcome = state.verdict?.rules.outcome,
              let accused = store.lastAccusation?.culprit else { return nil }
        let used = caseFile.suspects.reduce(0) { sum, suspect in
            sum + max(0, caseFile.questionsPerSuspect - (state.questionsLeft[suspect.id] ?? caseFile.questionsPerSuspect))
        }
        return Key(caseID: caseFile.id, accused: accused, outcome: outcome, questionsUsed: used,
                   notebookCount: state.notebook.count)
    }

    /// True when this verdict has a confession or non-confession to give.
    static func applies(to store: GameStore) -> Bool {
        guard let caseFile = store.caseFile, let state = store.state else { return false }
        return ConfessionBrief(caseFile: caseFile, state: state) != nil
    }

    /// True while the confession for the current verdict is still to come or still being spoken. The morning
    /// paper waits for this, so the two endings play one after the other.
    func holdsTheStage(in store: GameStore) -> Bool {
        guard Self.applies(to: store) else { return false }
        // `line` is read first so a view asking this always observes it: `key` is not observed, and when it
        // was checked first a view that asked before speaking began never saw the line arrive.
        return line == nil || key != Self.key(for: store)
    }

    // MARK: Speaking

    /// Starts the confession for the current verdict unless it is already spoken or being spoken. The live
    /// voice runs on the store's generation lane as background work; if the lane is held, the authored line
    /// is spoken instead, so the confession never waits on other work.
    func begin(for store: GameStore) {
        guard let key = Self.key(for: store), let caseFile = store.caseFile, let state = store.state,
              let brief = ConfessionBrief(caseFile: caseFile, state: state) else { return }
        if self.key == key, line != nil || isSpeaking { return }
        abandon(generation)
        self.key = key
        self.brief = brief
        text = ""
        line = nil

        let token = generation
        let voice: any Confessing
        if let claim = store.generations.beginBackground(foregroundBusy: store.isAnswering || store.isJudging,
                                                         preempt: { [weak self] in self?.abandon(token) }) {
            lane = (store.generations, claim)
            voice = makeVoice(store.mode, caseFile)
        } else {
            voice = busyVoice
        }
        isSpeaking = true
        activeSpeech = Task { [weak self] in
            var finished: ConfessionLine?
            do {
                for try await event in voice.confess(brief) {
                    guard let self, self.generation == token else { return }
                    switch event {
                    case .partial(let spoken): self.text = spoken
                    case .final(let done): finished = done
                    }
                }
            } catch {
                // Cancelled: `abandon` already cleaned up.
            }
            guard let self, self.generation == token, !Task.isCancelled else { return }
            self.release()
            self.isSpeaking = false
            self.activeSpeech = nil
            let done = finished ?? ConfessionLine(text: brief.authored, origin: .authored)
            self.text = done.text
            self.line = done
        }
    }

    /// The player taps the card while it speaks: show the rest at once. The model's sentences stand as
    /// released; a scripted line is shown whole.
    func finishNow() {
        guard isSpeaking, let brief else { return }
        let isAuthored = text.isEmpty || brief.authored.hasPrefix(text)
        let full = isAuthored ? brief.authored : text
        let origin: ConfessionLine.Origin = isAuthored ? .authored : .model
        abandon(generation)
        text = full
        line = ConfessionLine(text: full, origin: origin)
    }

    /// A new game or a new verdict: forget the confession and stop any speech.
    func reset() {
        abandon(generation)
        key = nil
        brief = nil
        text = ""
        line = nil
    }

    func handle(_ event: GameEvent, store: GameStore) {
        switch event {
        case .caseStarted, .caseResumed: reset()
        default: break
        }
    }

    private func abandon(_ token: Int) {
        guard token == generation else { return }
        generation += 1
        activeSpeech?.cancel()
        activeSpeech = nil
        isSpeaking = false
        release()
    }

    private func release() {
        if let lane { lane.lane.end(lane.id) }
        lane = nil
    }
}
