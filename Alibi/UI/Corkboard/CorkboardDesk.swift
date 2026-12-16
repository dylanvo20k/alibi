import Foundation
import Observation
import simd

/// The corkboard feature flag. On by default; `-AlibiFeaturecorkboard NO` brings back the list compare.
/// `-AlibiCorkboardOpen YES` (debug) opens the board as soon as the notebook shows, for screenshots.
enum CorkboardFeature {
    static let flag = "AlibiFeaturecorkboard"

    static var isEnabled: Bool {
        guard let value = UserDefaults.standard.object(forKey: flag) else { return true }
        if let on = value as? Bool { return on }
        return !["no", "false", "0"].contains("\(value)".lowercased())
    }

    static var opensAtLaunch: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "AlibiCorkboardOpen")
        #else
        false
        #endif
    }
}

/// What the player has done on the board that the engine does not track: where cards were moved, the
/// player's own strings, which card holds a loose string. One desk per case, kept while the app runs.
@MainActor @Observable
final class CorkboardDesk {
    struct Message: Equatable {
        enum Tone { case contradiction, cleared, note, info }
        var tone: Tone
        var title: String
        var text: String
    }

    /// Normalised (0...1, top-left origin) places of cards the player moved.
    private(set) var placed: [UUID: SIMD2<Float>] = [:]
    private(set) var local: [String: CorkThread] = [:]
    private(set) var remembered: [UUID] = []
    private(set) var selected: UUID?
    private(set) var lifted: UUID?
    /// The card whose full text shows under the board.
    private(set) var focused: UUID?
    private(set) var message: Message?
    /// Width over height of the board's view.
    var aspect: Float = 1

    @ObservationIgnored private var drag: (id: UUID, grab: SIMD2<Float>)?
    @ObservationIgnored private var messageToken = UUID()
    /// How long a slack string hangs before it drops. Tests shorten it.
    @ObservationIgnored var clearedLinger: Duration = .seconds(1.6)
    /// The judge call in flight, and the slack string waiting to drop. Internal so tests can await them.
    @ObservationIgnored var pendingCheck: Task<Void, Never>?
    @ObservationIgnored var pendingDrop: Task<Void, Never>?

    let caseID: String

    init(caseID: String) {
        self.caseID = caseID
    }

    private static var desks: [String: CorkboardDesk] = [:]

    /// The desk for a case. A new game of the same case starts with fresh notebook IDs, so stale places
    /// and strings simply match no card.
    static func shared(for caseID: String) -> CorkboardDesk {
        if let desk = desks[caseID] { return desk }
        let made = CorkboardDesk(caseID: caseID)
        desks[caseID] = made
        return made
    }

    // MARK: Snapshot

    func geometry(cardCount: Int) -> CorkboardGeometry {
        CorkboardGeometry(aspect: aspect, cardCount: cardCount)
    }

    func snapshot(cards: [CorkCard], notebook: [NotebookEntry]) -> CorkboardSnapshot {
        let geometry = geometry(cardCount: cards.count)
        let slots = geometry.slots(count: cards.count)
        var positions: [UUID: SIMD2<Float>] = [:]
        for (i, card) in cards.enumerated() {
            positions[card.id] = placed[card.id].map { geometry.boardPoint(normalized: $0) } ?? slots[i]
        }
        let ids = cards.map(\.id)
        let threads = CorkboardRules.threads(engine: CorkboardRules.engineThreads(in: notebook),
                                             local: Array(local.values).sorted { $0.id < $1.id },
                                             cards: Set(ids))
        return CorkboardSnapshot(cards: cards, positions: positions,
                                 order: CorkboardRules.order(remembered: remembered, cards: ids),
                                 threads: threads, selected: selected.flatMap { ids.contains($0) ? $0 : nil },
                                 lifted: lifted, geometry: geometry)
    }

    // MARK: Gestures

    func handle(_ gesture: CorkboardGesture, store: GameStore) {
        let cards = store.corkCards()
        let snapshot = snapshot(cards: cards, notebook: store.notebook)
        switch gesture {
        case .tap(let point):
            if let id = snapshot.geometry.card(at: point, positions: snapshot.positions, order: snapshot.order) {
                tap(id, cards: cards, store: store)
            } else {
                selected = nil
            }
        case .dragBegan(let point):
            guard let id = snapshot.geometry.card(at: point, positions: snapshot.positions, order: snapshot.order),
                  let center = snapshot.positions[id]
            else { drag = nil; return }
            drag = (id, point - center)
            lifted = id
            focused = id
            remembered = CorkboardRules.raise(id, in: snapshot.order)
        case .dragMoved(let point):
            guard let drag else { return }
            let center = snapshot.geometry.clamp(point - drag.grab)
            placed[drag.id] = snapshot.geometry.normalized(center)
        case .dragEnded:
            drag = nil
            lifted = nil
        }
    }

    func tap(_ id: UUID, cards: [CorkCard], store: GameStore) {
        focused = id
        guard let from = selected else {
            selected = id
            remembered = CorkboardRules.raise(id, in: CorkboardRules.order(remembered: remembered, cards: cards.map(\.id)))
            return
        }
        selected = nil
        guard from != id,
              let a = cards.first(where: { $0.id == from }), let b = cards.first(where: { $0.id == id })
        else { return }
        tie(a, b, store: store)
    }

    func dismissMessage() { message = nil }

    // MARK: Strings

    private func tie(_ a: CorkCard, _ b: CorkCard, store: GameStore) {
        let key = CorkThread.key(a.id, b.id)
        let engine = CorkboardRules.engineThreads(in: store.notebook)
        let existing = engine.first { $0.id == key }?.state ?? local[key]?.state
        switch CorkboardRules.tie(a.kind, b.kind, existing: existing) {
        case .explain:
            show(.init(tone: .contradiction, title: "Contradiction",
                       text: CorkboardRules.explanation(for: a.id, b.id, in: store.notebook) ?? ""))
        case .untie:
            local[key] = nil
            show(.init(tone: .info, title: "String removed", text: "\(a.title) and \(b.title) are no longer tied."))
        case .wait:
            break
        case .note:
            local[key] = CorkThread(a.id, b.id, state: .note)
            show(.init(tone: .note, title: "Tied with string",
                       text: "A note for yourself. Only two statements can be checked for a contradiction."))
        case .check:
            check(a, b, key: key, store: store)
        }
    }

    private func check(_ a: CorkCard, _ b: CorkCard, key: String, store: GameStore) {
        guard store.state?.verdict == nil else {
            show(.init(tone: .info, title: "Case closed", text: "The verdict is in; the board is for looking back."))
            return
        }
        guard !store.isAnswering, !store.isJudging,
              let ea = store.entry(id: a.id), let eb = store.entry(id: b.id)
        else {
            show(.init(tone: .info, title: "One moment", text: "Wait for the current answer, then tie the string again."))
            return
        }
        local[key] = CorkThread(a.id, b.id, state: .checking)
        show(.init(tone: .info, title: "Checking…", text: "Can \(a.title) and \(b.title) both be telling the truth?"))
        pendingCheck = Task { [weak self] in
            await store.compare(ea, eb)
            self?.finishCheck(key: key, a: a, b: b, store: store)
        }
    }

    private func finishCheck(key: String, a: CorkCard, b: CorkCard, store: GameStore) {
        if let explanation = CorkboardRules.explanation(for: a.id, b.id, in: store.notebook) {
            local[key] = nil
            show(.init(tone: .contradiction, title: "Contradiction recorded", text: explanation))
            return
        }
        local[key] = CorkThread(a.id, b.id, state: .cleared)
        let finding = store.lastFinding
        let text = finding?.explanation ?? "Nothing in these two statements clearly conflicts."
        show(.init(tone: .cleared, title: finding?.relation == .consistent ? "They agree" : "No clear conflict", text: text))
        let linger = clearedLinger
        pendingDrop = Task { [weak self] in
            try? await Task.sleep(for: linger)
            guard let self, self.local[key]?.state == .cleared else { return }
            self.local[key] = nil
        }
    }

    private func show(_ message: Message) {
        self.message = message
        let token = UUID()
        messageToken = token
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard let self, self.messageToken == token else { return }
            self.message = nil
        }
    }
}

// MARK: - Store bridge

extension GameStore {
    /// The notebook as corkboard cards.
    func corkCards() -> [CorkCard] {
        CorkboardRules.cards(from: notebook) { entry in
            switch entry.content {
            case .evidence(let id):
                guard let item = evidence(id) else { return nil }
                return CorkCard(id: entry.id, kind: .evidence, label: "Exhibit", title: item.title,
                                body: item.detail, accent: .brass)
            case .statement(let statement):
                return CorkCard(id: entry.id, kind: .statement, label: "Statement", title: name(of: statement.suspect),
                                body: statement.text, accent: corkAccent(for: statement.suspect))
            case .contradiction:
                return nil
            }
        }
    }

    /// Each suspect's coat colour, as the diorama dresses them (in case order).
    func corkAccent(for suspect: SuspectID) -> PaletteColor {
        let coats: [PaletteColor] = [.vanceTeal, .parkMustard, .bellBurgundy]
        guard let index = suspects.firstIndex(where: { $0.id == suspect }) else { return .slateLight }
        return coats[index % coats.count]
    }

    var corkContradictionCount: Int {
        notebook.filter { if case .contradiction = $0.content { true } else { false } }.count
    }
}
