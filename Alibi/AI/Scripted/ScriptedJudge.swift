// AI/Scripted/ScriptedJudge.swift
// Templated judge. Also the fallback judge injected into the live provider.
// Must not import FoundationModels.
import Foundation

struct ScriptedJudge: Judging {
    let caseFile: CaseFile
    private let rules: VerdictRules

    init(caseFile: CaseFile) {
        self.caseFile = caseFile
        self.rules = VerdictRules(caseFile: caseFile)
    }

    func prewarm() async {}

    func verdict(for accusation: Accusation, rules result: RulesResult) async -> Verdict {
        func grade(_ kind: ProofGroup.Kind) -> Support {
            result.satisfied.contains(kind) ? .established : .unsupported
        }
        return Verdict(
            rules: result,
            motive: grade(.motive),
            means: grade(.means),
            opportunity: grade(.opportunity),
            summary: summary(for: accusation, result: result),
            irrelevantItems: irrelevantItems(in: accusation),
            solutionNarrative: caseFile.solution.narrative,
            origin: .scripted
        )
    }

    func compare(_ a: Statement, _ b: Statement) async -> ContradictionFinding {
        if let authored = rules.authoredContradiction(between: a, and: b)
            ?? rules.authoredContradiction(between: b, and: a) {
            return ContradictionFinding(relation: .contradict, explanation: authored.explanation, isAuthored: true)
        }
        return ContradictionFinding(relation: .unrelated,
                                    explanation: "Nothing in these two statements clearly conflicts.",
                                    isAuthored: false)
    }

    // MARK: - Templates

    static let groupOrder: [ProofGroup.Kind] = [.motive, .means, .opportunity]

    private func summary(for accusation: Accusation, result: RulesResult) -> String {
        let name = suspectName(accusation.culprit)
        let groups = Self.groupOrder.filter { result.satisfied.contains($0) }.map(\.rawValue)
        let listed = Self.list(groups)
        switch result.outcome {
        case .solved:
            return "You named \(name), and the record holds. Your case establishes \(listed)."
        case .rightCulpritWeakCase:
            let established = groups.isEmpty ? "nothing beyond suspicion" : listed
            return "\(name) is the right person, but the case is thin. You established \(established); the rest is still open."
        case .wrongCulprit:
            return "The evidence does not support naming \(name). Someone else had the means and the reason."
        }
    }

    private func irrelevantItems(in accusation: Accusation) -> [String] {
        let relevant = Set(caseFile.solution.requiredProof.flatMap(\.anyOf))
        var labels: [String] = []
        for entry in accusation.cited {
            switch entry.content {
            case .evidence(let id):
                if !relevant.contains(.evidence(id)) {
                    labels.append(caseFile.evidence.first { $0.id == id }?.title ?? id.rawValue)
                }
            case .statement(let statement):
                if statement.claims.allSatisfy({ !relevant.contains(.claim($0)) }) {
                    labels.append("\(suspectName(statement.suspect)): \(Self.truncate(statement.text, to: 60))")
                }
            case .contradiction:
                continue
            }
        }
        return Array(labels.prefix(4))
    }

    private func suspectName(_ id: SuspectID) -> String {
        caseFile.suspects.first { $0.id == id }?.name ?? id.rawValue
    }

    static func list(_ items: [String]) -> String {
        switch items.count {
        case 0: return "nothing"
        case 1: return items[0]
        case 2: return "\(items[0]) and \(items[1])"
        default: return items.dropLast().joined(separator: ", ") + ", and " + items[items.count - 1]
        }
    }

    static func truncate(_ text: String, to limit: Int) -> String {
        guard text.count > limit else { return text }
        var cut = String(text.prefix(limit - 1))
        // End on a whole word, without trailing punctuation before the ellipsis.
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) > limit / 2 {
            cut = String(cut[..<space])
        }
        return cut.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters)) + "\u{2026}"
    }
}
