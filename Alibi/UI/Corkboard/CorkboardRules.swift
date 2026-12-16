import Foundation

/// Pure rules of the corkboard: which cards go up, which strings the engine has confirmed, and what tying
/// two cards together does. The engine stays the authority: a string glows only when the notebook holds a
/// contradiction entry for that pair.
enum CorkboardRules {
    /// What tying a string between two cards should do.
    enum Tie: Equatable, Sendable {
        /// Two statements: ask the judge whether they can both be true.
        case check
        /// Anything else: a plain red string for the player's own reasoning.
        case note
        /// The pair already has a plain string: take it down.
        case untie
        /// The pair is a recorded contradiction: show why.
        case explain
        /// The pair is being checked right now.
        case wait
    }

    static func tie(_ a: CorkCard.Kind, _ b: CorkCard.Kind, existing: CorkThread.State?) -> Tie {
        switch existing {
        case .contradiction: return .explain
        case .note: return .untie
        case .checking: return .wait
        case .cleared, nil: return a == .statement && b == .statement ? .check : .note
        }
    }

    /// Evidence and statements, in notebook order. Contradiction entries become strings, not cards.
    static func cards(from notebook: [NotebookEntry], describe: (NotebookEntry) -> CorkCard?) -> [CorkCard] {
        notebook.compactMap { entry in
            switch entry.content {
            case .evidence, .statement: describe(entry)
            case .contradiction: nil
            }
        }
    }

    /// Glowing strings from the notebook's contradiction entries. Their ends may name either the notebook
    /// entry or the statement inside it; both resolve to the entry, which is the card.
    static func engineThreads(in notebook: [NotebookEntry]) -> [CorkThread] {
        var cardForID: [UUID: UUID] = [:]
        for entry in notebook {
            cardForID[entry.id] = entry.id
            if case .statement(let statement) = entry.content { cardForID[statement.id] = entry.id }
        }
        var seen = Set<String>()
        return notebook.compactMap { entry in
            guard case .contradiction(let a, let b, _) = entry.content,
                  let ca = cardForID[a], let cb = cardForID[b], ca != cb
            else { return nil }
            let thread = CorkThread(ca, cb, state: .contradiction)
            return seen.insert(thread.id).inserted ? thread : nil
        }
    }

    /// The explanation recorded for a pair, if the engine holds a contradiction for it.
    static func explanation(for a: UUID, _ b: UUID, in notebook: [NotebookEntry]) -> String? {
        let key = CorkThread.key(a, b)
        let engine = engineThreads(in: notebook)
        guard engine.contains(where: { $0.id == key }) else { return nil }
        var cardForID: [UUID: UUID] = [:]
        for entry in notebook {
            cardForID[entry.id] = entry.id
            if case .statement(let statement) = entry.content { cardForID[statement.id] = entry.id }
        }
        for entry in notebook {
            guard case .contradiction(let x, let y, let explanation) = entry.content,
                  let cx = cardForID[x], let cy = cardForID[y], CorkThread.key(cx, cy) == key
            else { continue }
            return explanation
        }
        return nil
    }

    /// Every string on the board: the engine's first, then the player's own where the engine has nothing
    /// to say about that pair. Strings to cards that are gone are dropped.
    static func threads(engine: [CorkThread], local: [CorkThread], cards: Set<UUID>) -> [CorkThread] {
        let confirmed = Set(engine.map(\.id))
        let all = engine + local.filter { !confirmed.contains($0.id) }
        return all.filter { cards.contains($0.a) && cards.contains($0.b) }
    }

    /// Back-to-front order: the remembered order first, new cards on top in notebook order.
    static func order(remembered: [UUID], cards: [UUID]) -> [UUID] {
        let present = Set(cards)
        let kept = remembered.filter(present.contains)
        let keptSet = Set(kept)
        return kept + cards.filter { !keptSet.contains($0) }
    }

    /// Moves a card to the front.
    static func raise(_ id: UUID, in order: [UUID]) -> [UUID] {
        order.filter { $0 != id } + [id]
    }
}
