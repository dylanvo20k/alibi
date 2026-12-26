import Foundation
import Observation

/// The detective's inner monologue for the game in progress, which is also the Sergeant (SF4): the last
/// thought and whether one is coming. The player asks for a nudge, a direction or the answer; every thought
/// spends one of the case's allowance. The budget itself lives in `GameState` (so it is saved with the game);
/// `RootView` resets this object when a new game starts.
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

    /// Thoughts this case allows in all (per-case tuning, `MonologueBudget.allowance(for:)`).
    func allowance(in store: GameStore) -> Int {
        store.caseFile.map(MonologueBudget.allowance(for:)) ?? MonologueBudget.hintsPerCase
    }

    func remaining(in store: GameStore) -> Int {
        max(0, allowance(in: store) - budget(in: store).used)
    }

    func canThink(in store: GameStore) -> Bool {
        isEnabled && !isThinking && remaining(in: store) > 0 && store.phase == .investigation
            && store.state?.verdict == nil && store.caseFile != nil
            && !store.isAnswering && !store.isJudging && !store.generations.isBackgroundBusy
    }

    /// Thinks aloud about the current notebook. The generation runs on the store's serial lane as background
    /// work: a question or the judge preempts it, and a preempted thought costs nothing. The hint is recorded
    /// in `GameState` only when the thought arrives, and not at all when it can only say that a room is still
    /// dark (decision D35).
    func think(in store: GameStore, strength: HintStrength = .nudge) {
        guard canThink(in: store), let caseFile = store.caseFile, let state = store.state else { return }
        let token = generation
        guard let claim = store.generations.beginBackground(foregroundBusy: store.isAnswering || store.isJudging,
                                                            preempt: { [weak self] in self?.abandon(token) })
        else { return }
        lane = (store.generations, claim)
        let brief = MonologuePlanner.brief(caseFile: caseFile, state: state, strength: strength,
                                           rooms: Self.rooms(in: store), minds: store.mindSnapshots,
                                           darkRooms: store.features.darkRooms.darkRoomTitles(in: store),
                                           pieces: store.pieceSites)
        let voice = makeVoice(store.mode, caseFile)
        let number = state.hints.used + 1
        isThinking = true
        activeThought = Task { [weak self, weak store] in
            let result = await voice.think(brief, hintNumber: number)
            guard let self, self.generation == token, !Task.isCancelled else { return }
            self.release()
            self.isThinking = false
            self.activeThought = nil
            guard let store else { return }
            // A thought that only says a room is still dark is free (decision D35): nothing is spent or recorded.
            if !brief.isFree {
                guard store.takeHint(brief.strength) != nil else { return }
                store.emit(.hintTaken(brief.strength))
            }
            self.thought = brief.settled(result)
        }
    }

    /// The same step, one strength up ("think harder"). Nil after an answer.
    func harder(than thought: MonologueThought) -> HintStrength? { thought.strength.stronger }

    func dismissThought() { thought = nil }

    /// The room each item stands in, as the player reads it, from the diorama's layout.
    static func rooms(in store: GameStore) -> [EvidenceID: String] {
        guard let layout = store.sceneLayout else { return [:] }
        return layout.evidenceRoom.reduce(into: [:]) { rooms, entry in
            rooms[entry.key] = roomTitle(entry.value, layout: layout)
        }
    }

    /// "Dome Room" -> "dome room"; an untitled room reads from its identifier ("orchidRoom" -> "orchid room").
    static func roomTitle(_ room: RoomID, layout: SceneLayout) -> String {
        let title = layout.roomTitles[room] ?? room.rawValue.reduce(into: "") { text, character in
            if character.isUppercase, !text.isEmpty { text.append(" ") }
            text.append(character)
        }
        return MonologuePlanner.lowercasedFirst(title.split(separator: " ").map { word in
            let w = String(word)
            return w.count > 1 && w.dropFirst().allSatisfy(\.isLowercase) ? w.lowercased() : w
        }.joined(separator: " "))
    }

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
