import Foundation

/// Checks a pair of notebook items against the authored deductions. Pure and deterministic: the
/// engine decides whether a deduction holds; phrasing is a separate, optional step.
struct DeductionCrafter: Sendable {
    let book: DeductionBook

    init(book: DeductionBook) {
        self.book = book
    }

    /// The proofs an item can contribute: evidence and pinned statements only. Contradictions and
    /// other notes are already conclusions, so they do not combine.
    static func ingredientProofs(of entry: NotebookEntry) -> Set<Proof> {
        switch entry.content {
        case .evidence(let id): [.evidence(id)]
        case .statement(let statement): Set(statement.claims.map(Proof.claim))
        case .contradiction: []
        }
    }

    static func canCombine(_ entry: NotebookEntry) -> Bool {
        !ingredientProofs(of: entry).isEmpty
    }

    /// - Parameter known: IDs of authored deductions the player already holds.
    func combine(_ a: NotebookEntry, _ b: NotebookEntry, known: Set<String> = []) -> CraftOutcome {
        guard a.id != b.id else { return .invalid }
        return combine(proofs: Self.ingredientProofs(of: a), Self.ingredientProofs(of: b), known: known)
    }

    func combine(proofs a: Set<Proof>, _ b: Set<Proof>, known: Set<String> = []) -> CraftOutcome {
        guard !a.isEmpty, !b.isEmpty else { return .invalid }
        var knownMatch: AuthoredDeduction?
        for deduction in book.deductions {
            guard let proofs = Self.match(deduction, a, b) else { continue }
            if known.contains(deduction.id) {
                knownMatch = knownMatch ?? deduction
                continue
            }
            return .formed(deduction, proofs: proofs)
        }
        if let knownMatch { return .alreadyKnown(knownMatch) }
        let warm = book.deductions.contains { deduction in
            !known.contains(deduction.id) && deduction.slots.contains { slot in
                !a.isDisjoint(with: slot) || !b.isDisjoint(with: slot)
            }
        }
        return .nothing(warm: warm)
    }

    /// The proofs filling each slot, or nil when the pair does not form the deduction.
    static func match(_ deduction: AuthoredDeduction, _ a: Set<Proof>, _ b: Set<Proof>) -> [Proof]? {
        guard deduction.slots.count == 2 else { return nil }
        let first = deduction.slots[0], second = deduction.slots[1]
        if let x = first.first(where: a.contains), let y = second.first(where: b.contains) { return [x, y] }
        if let x = first.first(where: b.contains), let y = second.first(where: a.contains) { return [x, y] }
        return nil
    }

    /// Which deductions the given notebook could still form; used for the "deductions found" count.
    func reachable(from notebook: [NotebookEntry]) -> Set<String> {
        let items = notebook.map(Self.ingredientProofs).filter { !$0.isEmpty }
        var result = Set<String>()
        for deduction in book.deductions {
            outer: for i in items.indices {
                for j in items.indices where j != i {
                    if Self.match(deduction, items[i], items[j]) != nil {
                        result.insert(deduction.id)
                        break outer
                    }
                }
            }
        }
        return result
    }
}
