import Foundation

/// Layer 1 of the judge: deterministic outcome from claim and evidence IDs.
struct VerdictRules: Sendable {
    private let solution: Solution
    private let contradictions: [AuthoredContradiction]

    init(caseFile: CaseFile) {
        solution = caseFile.solution
        contradictions = caseFile.contradictions
    }

    func evaluate(_ accusation: Accusation) -> RulesResult {
        let proofs = Self.proofs(in: accusation.cited)
        let satisfied = Set(solution.requiredProof.filter { !proofs.isDisjoint(with: $0.anyOf) }.map(\.id))
        let outcome: Outcome
        if accusation.culprit != solution.culprit {
            outcome = .wrongCulprit
        } else if satisfied.count >= solution.groupsNeededToSolve {
            outcome = .solved
        } else {
            outcome = .rightCulpritWeakCase
        }
        return RulesResult(outcome: outcome, satisfied: satisfied)
    }

    func authoredContradiction(between a: Statement, and b: Statement) -> AuthoredContradiction? {
        contradictions.first { pair in
            (a.claims.contains(pair.a) && b.claims.contains(pair.b))
                || (a.claims.contains(pair.b) && b.claims.contains(pair.a))
        }
    }

    /// Additive: which proof groups this single entry helps (resolved against `context` for
    /// contradiction entries). Empty means the item is irrelevant to the solution.
    func groups(satisfiedBy entry: NotebookEntry, context: [NotebookEntry] = []) -> Set<ProofGroup.Kind> {
        let proofs = Self.proofs(of: entry, among: context + [entry])
        return Set(solution.requiredProof.filter { !proofs.isDisjoint(with: $0.anyOf) }.map(\.id))
    }

    /// Union of proofs behind the cited entries. Contradiction entries resolve only through
    /// statements that are themselves in `entries`.
    static func proofs(in entries: [NotebookEntry]) -> Set<Proof> {
        entries.reduce(into: Set<Proof>()) { $0.formUnion(proofs(of: $1, among: entries)) }
    }

    static func proofs(of entry: NotebookEntry, among entries: [NotebookEntry]) -> Set<Proof> {
        switch entry.content {
        case .evidence(let id):
            return [.evidence(id)]
        case .statement(let statement):
            return Set(statement.claims.map(Proof.claim))
        case .contradiction(let a, let b, _):
            var result = Set<Proof>()
            for other in entries {
                guard case .statement(let statement) = other.content,
                      [a, b].contains(other.id) || [a, b].contains(statement.id) else { continue }
                result.formUnion(statement.claims.map(Proof.claim))
            }
            return result
        }
    }
}
