import Foundation
import Observation

/// The detective's inner monologue for the game in progress: hints left, the last thought, and the rating.
/// Separate from `GameStore` so the feature stays additive; `RootView` resets it when a new game starts.
@MainActor @Observable
final class DetectiveMonologue {
    private(set) var budget = MonologueBudget()
    private(set) var thought: MonologueThought?
    private(set) var isThinking = false
    let isEnabled: Bool

    private let makeVoice: @MainActor (AIMode, CaseFile) -> any Monologuing
    private var generation = 0

    init(isEnabled: Bool = MonologueFeature.enabled,
         makeVoice: @escaping @MainActor (AIMode, CaseFile) -> any Monologuing = { MonologueFeature.makeVoice(mode: $0, caseFile: $1) }) {
        self.isEnabled = isEnabled
        self.makeVoice = makeVoice
    }

    /// The in-flight thought. Internal so tests can await it.
    var activeThought: Task<Void, Never>?

    func canThink(in store: GameStore) -> Bool {
        isEnabled && !isThinking && budget.canThink && store.phase == .investigation
            && store.state?.verdict == nil && store.caseFile != nil
    }

    /// Spends a hint and thinks aloud about the current notebook.
    func think(in store: GameStore) {
        guard canThink(in: store), let caseFile = store.caseFile, let state = store.state,
              let number = budget.spend()
        else { return }
        let brief = MonologuePlanner.brief(caseFile: caseFile, state: state)
        let voice = makeVoice(store.mode, caseFile)
        let token = generation
        isThinking = true
        activeThought = Task { [weak self] in
            let result = await voice.think(brief, hintNumber: number)
            guard let self, self.generation == token else { return }
            self.thought = result
            self.isThinking = false
            self.activeThought = nil
        }
    }

    func dismissThought() { thought = nil }

    /// A new game: full budget, no thought.
    func reset() {
        generation += 1
        activeThought?.cancel()
        activeThought = nil
        budget = MonologueBudget()
        thought = nil
        isThinking = false
    }

    /// The end-of-case rating, once there is a verdict.
    func rating(in store: GameStore) -> DetectiveRating? {
        guard isEnabled, let verdict = store.state?.verdict else { return nil }
        return DetectiveRating.rate(outcome: verdict.rules.outcome, provenGroups: verdict.rules.satisfied.count,
                                    hintsUsed: budget.used)
    }
}
