import Foundation

/// How cited deductions feed the deterministic verdict. A deduction counts toward the proof groups its
/// author listed, on top of whatever the cited notebook items already prove.
enum DeductionRules {
    /// Adds the groups of `deductions` to `result` and recomputes the outcome.
    static func augment(_ result: RulesResult, culprit: SuspectID, with deductions: [CraftedDeduction],
                        solution: Solution) -> RulesResult {
        let required = Set(solution.requiredProof.map(\.id))
        var satisfied = result.satisfied
        for deduction in deductions { satisfied.formUnion(deduction.supports.filter(required.contains)) }
        let outcome: Outcome
        if culprit != solution.culprit {
            outcome = .wrongCulprit
        } else if satisfied.count >= solution.groupsNeededToSolve {
            outcome = .solved
        } else {
            outcome = .rightCulpritWeakCase
        }
        return RulesResult(outcome: outcome, satisfied: satisfied)
    }

    /// A deduction cited in an accusation travels as a notebook-style note, so both judges can read its
    /// text. The entry's ID is the deduction's ID; `a`/`b` are the items it was made from.
    static func citation(for deduction: CraftedDeduction) -> NotebookEntry {
        let a = deduction.inputs.first ?? deduction.id
        let b = deduction.inputs.dropFirst().first ?? a
        return NotebookEntry(id: deduction.id, content: .contradiction(a: a, b: b, explanation: deduction.text))
    }

    /// Splits cited entries into ordinary notebook entries and the deductions among `held`.
    static func deductions(in cited: [NotebookEntry], held: [CraftedDeduction]) -> [CraftedDeduction] {
        let ids = Set(cited.map(\.id))
        return held.filter { ids.contains($0.id) }
    }
}
