import Foundation
import Observation

/// Runs a two-detective race: one `GameStore` per detective on the same case, so each has their own
/// question budget, notebook and conversations, while the engine stays the single source of truth for
/// every answer and every verdict. The controller only watches the stores and applies `HotseatMatch`.
@MainActor @Observable
final class HotseatController {
    private(set) var match: HotseatMatch?
    private(set) var stores: [Detective: GameStore] = [:]
    /// The diorama, built once per match and shared by both detectives.
    private(set) var blueprint: SceneBlueprint?
    private(set) var caseID: String?
    /// After the match, which detective's file is on screen in pass-and-play.
    var viewing: Detective = .one

    @ObservationIgnored private let makeStore: @MainActor () -> GameStore
    @ObservationIgnored private var seenMoves: [Detective: Int] = [:]
    @ObservationIgnored private var generation = 0

    init(makeStore: @escaping @MainActor () -> GameStore = { AppEnvironment.make().store }) {
        self.makeStore = makeStore
    }

    var isActive: Bool { match != nil }

    func store(_ detective: Detective) -> GameStore? { stores[detective] }

    /// Opens the case for both detectives. `style` follows the current layout and can change later.
    func begin(caseID: String, style: HotseatStyle) throws {
        let one = makeStore(), two = makeStore()
        try one.startCase(id: caseID)
        try two.startCase(id: caseID)
        install(one, two, caseID: caseID, style: style)
    }

    /// Starts with stores that already hold the case (used by the debug demo and by tests).
    func install(_ one: GameStore, _ two: GameStore, caseID: String, style: HotseatStyle) {
        stores = [.one: one, .two: two]
        if let caseFile = one.caseFile, blueprint == nil || self.caseID != caseID {
            blueprint = SceneBuilder.halleyLens(caseFile: caseFile)
        }
        self.caseID = caseID
        for store in [one, two] { store.sceneLayout = blueprint?.layout }
        seenMoves = [.one: Self.answeredMoves(one), .two: Self.answeredMoves(two)]
        viewing = .one
        match = HotseatMatch(style: style)
        generation += 1
        observe(generation)
    }

    func rematch() {
        guard let caseID, let style = match?.style else { return }
        try? begin(caseID: caseID, style: style)
    }

    /// Leaves the mode; the single-player store underneath is untouched.
    func end() {
        generation += 1
        for store in stores.values { store.restart() }
        stores = [:]
        match = nil
    }

    func setStyle(_ style: HotseatStyle) {
        match?.setStyle(style)
    }

    func endTurn() {
        guard let active = match?.active else { return }
        stores[active]?.accusationOpen = false
        stores[active]?.dismissExamine()
        match?.endTurn()
    }

    func beginTurn() {
        match?.beginTurn()
    }

    /// Folds what the stores did since the last look into the match.
    func reconcile() {
        guard var updated = match else { return }
        for detective in Detective.allCases {
            guard let store = stores[detective] else { continue }
            if store.phase == .home {
                // "Restart Case" from a detective's menu leaves the match.
                end()
                return
            }
            let count = Self.answeredMoves(store)
            updated.recordMoves(count - (seenMoves[detective] ?? 0), by: detective)
            seenMoves[detective] = count
            if let outcome = store.state?.verdict?.rules.outcome, !updated.hasAccused(detective) {
                updated.recordAccusation(outcome, by: detective)
                if let winner = updated.winner { viewing = winner } else { viewing = detective }
            }
        }
        if updated != match { match = updated }
    }

    /// Answered moves that used up a question (refunded replies do not count).
    static func answeredMoves(_ store: GameStore) -> Int {
        guard let state = store.state else { return 0 }
        return state.transcripts.values.reduce(0) { total, messages in
            total + messages.filter { $0.reply?.countsAgainstLimit == true }.count
        }
    }

    // MARK: Observation

    private struct Signature: Equatable {
        var moves: [Int]
        var outcomes: [Outcome?]
        var phases: [GameStore.Phase]
    }

    private var signature: Signature {
        let ordered = Detective.allCases.compactMap { stores[$0] }
        return Signature(moves: ordered.map(Self.answeredMoves),
                         outcomes: ordered.map { $0.state?.verdict?.rules.outcome },
                         phases: ordered.map(\.phase))
    }

    private func observe(_ token: Int) {
        guard token == generation else { return }
        withObservationTracking {
            _ = signature
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, token == self.generation else { return }
                self.reconcile()
                self.observe(token)
            }
        }
    }
}
