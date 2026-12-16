import Foundation
import Observation

/// The detective's inner monologue for the game in progress: the last thought and whether one is coming.
/// The hint budget itself lives in `GameState` (so it is saved with the game); `RootView` resets this object
/// when a new game starts.
@MainActor @Observable
final class DetectiveMonologue {
    private(set) var thought: MonologueThought?
    private(set) var isThinking = false
    let isEnabled: Bool

    private let makeVoice: @MainActor (AIMode, CaseFile) -> any Monologuing
    private var generation = 0
    /// The claim on the store's generation lane while a thought is being generated.
    @ObservationIgnored private var lane: (lane: GenerationLane, id: UUID)?

    init(isEnabled: Bool = MonologueFeature.enabled,
         makeVoice: @escaping @MainActor (AIMode, CaseFile) -> any Monologuing = { MonologueFeature.makeVoice(mode: $0, caseFile: $1) }) {
        self.isEnabled = isEnabled
        self.makeVoice = makeVoice
    }

    /// The in-flight thought. Internal so tests can await it.
    var activeThought: Task<Void, Never>?

    func budget(in store: GameStore) -> MonologueBudget {
        store.state?.hints ?? MonologueBudget()
    }

    func canThink(in store: GameStore) -> Bool {
        isEnabled && !isThinking && budget(in: store).canThink && store.phase == .investigation
            && store.state?.verdict == nil && store.caseFile != nil
            && !store.isAnswering && !store.isJudging && !store.generations.isBackgroundBusy
    }

    /// Thinks aloud about the current notebook. The generation runs on the store's serial lane as background
    /// work: a question or the judge preempts it, and a preempted thought costs nothing. The hint is recorded
    /// in `GameState` only when the thought arrives.
    func think(in store: GameStore) {
        guard canThink(in: store), let caseFile = store.caseFile, let state = store.state else { return }
        let token = generation
        guard let claim = store.generations.beginBackground(foregroundBusy: store.isAnswering || store.isJudging,
                                                            preempt: { [weak self] in self?.abandon(token) })
        else { return }
        lane = (store.generations, claim)
        let brief = MonologuePlanner.brief(caseFile: caseFile, state: state)
        let voice = makeVoice(store.mode, caseFile)
        let number = state.hints.used + 1
        isThinking = true
        activeThought = Task { [weak self, weak store] in
            let result = await voice.think(brief, hintNumber: number)
            guard let self, self.generation == token, !Task.isCancelled else { return }
            self.release()
            self.isThinking = false
            self.activeThought = nil
            guard let store, store.takeHint(brief.lead.strength) != nil else { return }
            self.thought = result
        }
    }

    func dismissThought() { thought = nil }

    /// A new game: no thought, nothing in flight. The budget resets with the new `GameState`.
    func reset() {
        abandon(generation)
        thought = nil
    }

    /// Drops the thought in flight (preempted or reset). Nothing is spent.
    private func abandon(_ token: Int) {
        guard token == generation else { return }
        generation += 1
        activeThought?.cancel()
        activeThought = nil
        isThinking = false
        release()
    }

    private func release() {
        if let lane { lane.lane.end(lane.id) }
        lane = nil
    }
}
