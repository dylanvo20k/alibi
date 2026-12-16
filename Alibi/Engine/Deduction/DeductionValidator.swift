import Foundation

/// Checks a deduction book against its case: every proof must name real evidence or a claim the engine
/// can actually serve, every deduction has two non-empty slots, and IDs are unique.
enum DeductionValidator {
    static func validate(_ book: DeductionBook, against caseFile: CaseFile) -> [String] {
        var problems: [String] = []
        if book.caseID != caseFile.id { problems.append("book is for \(book.caseID), not \(caseFile.id)") }
        let evidence = Set(caseFile.evidence.map(\.id))
        let claims = servableClaims(caseFile)
        let suspects = Set(caseFile.suspects.map(\.id))
        var seen = Set<String>()
        for deduction in book.deductions {
            let label = deduction.id
            if !seen.insert(deduction.id).inserted { problems.append("\(label): duplicate id") }
            if deduction.slots.count != 2 { problems.append("\(label): needs exactly two slots") }
            if deduction.slots.contains(where: \.isEmpty) { problems.append("\(label): empty slot") }
            if deduction.title.isEmpty || deduction.text.isEmpty { problems.append("\(label): missing text") }
            if let about = deduction.about, !suspects.contains(about) { problems.append("\(label): unknown suspect") }
            if deduction.slots.count == 2, !Set(deduction.slots[0]).isDisjoint(with: deduction.slots[1]) {
                problems.append("\(label): slots overlap")
            }
            for proof in deduction.slots.joined() {
                switch proof {
                case .evidence(let id) where !evidence.contains(id):
                    problems.append("\(label): unknown evidence \(id.rawValue)")
                case .claim(let id) where !claims.contains(id):
                    problems.append("\(label): unknown claim \(id.rawValue)")
                default:
                    break
                }
            }
        }
        return problems
    }

    /// "<memory>/<kind>" for every claim a suspect can ever say.
    static func servableClaims(_ caseFile: CaseFile) -> Set<ClaimID> {
        var result = Set<ClaimID>()
        for suspect in caseFile.suspects {
            for memory in suspect.memories {
                let kinds: [ClaimKind] = switch memory.policy {
                case .truthful: [.truth]
                case .lie: [.cover, .admission]
                case .withhold: [.deflection, .admission]
                }
                for kind in kinds { result.insert(ClaimID(memory: memory.id, kind: kind)) }
            }
        }
        return result
    }
}
