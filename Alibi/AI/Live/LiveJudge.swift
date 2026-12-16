// AI/Live/LiveJudge.swift
// Layer 2 of the judge (PLAN section 3, "Judge design"). No FoundationModels import: the model is reached
// through `JudgeDriving`. The outcome always comes from `VerdictRules`; any failure uses the injected fallback.
import Foundation

struct JudgeAssessmentValues: Sendable, Hashable {
    var reasoning: String
    var opportunity: Support
    var means: Support
    var motive: Support
    var irrelevantItems: [String]
    var summary: String
}

struct ContradictionValues: Sendable, Hashable {
    var reasoning: String
    var relation: StatementRelation
    var confidence: Int
    var explanation: String
}

protocol JudgeDriving: Sendable {
    func prewarmVerdict(instructions: String) async
    func assess(instructions: String, prompt: String) async throws -> JudgeAssessmentValues
    func compare(instructions: String, prompt: String) async throws -> ContradictionValues
}

actor LiveJudge: Judging {
    private let caseFile: CaseFile
    private let fallback: any Judging
    private let driver: any JudgeDriving
    private let rules: VerdictRules

    static let maxItemCharacters = 300
    static let maxTheoryCharacters = 200
    static let maxCitedItems = 4

    init(caseFile: CaseFile, fallback: any Judging, driver: any JudgeDriving) {
        self.caseFile = caseFile
        self.fallback = fallback
        self.driver = driver
        self.rules = VerdictRules(caseFile: caseFile)
    }

    func prewarm() async {
        await driver.prewarmVerdict(instructions: Self.verdictInstructions)
    }

    func verdict(for accusation: Accusation, rules result: RulesResult) async -> Verdict {
        let items = citedItems(accusation.cited)
        do {
            let v = try await driver.assess(instructions: Self.verdictInstructions, prompt: verdictPrompt(accusation, result, items))
            let summary = v.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !summary.isEmpty else { throw JudgeOutputError.empty }
            let labels = Dictionary(items.map { ($0.label.lowercased(), $0.label) }, uniquingKeysWith: { a, _ in a })
            var irrelevant: [String] = []
            for raw in v.irrelevantItems {
                if let label = labels[raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()], !irrelevant.contains(label) {
                    irrelevant.append(label)
                }
            }
            return Verdict(
                rules: result,
                motive: Self.clamp(v.motive, satisfied: result.satisfied.contains(.motive)),
                means: Self.clamp(v.means, satisfied: result.satisfied.contains(.means)),
                opportunity: Self.clamp(v.opportunity, satisfied: result.satisfied.contains(.opportunity)),
                summary: summary,
                irrelevantItems: Array(irrelevant.prefix(4)),
                solutionNarrative: caseFile.solution.narrative,
                origin: .model
            )
        } catch {
            return await fallback.verdict(for: accusation, rules: result)
        }
    }

    func compare(_ a: Statement, _ b: Statement) async -> ContradictionFinding {
        // Authored pairs are answered by the case data alone. In the live spike the model's wording for an
        // authored pair misdescribed one statement, and the call took ~9 s, so the model is skipped here.
        if let authored = rules.authoredContradiction(between: a, and: b) {
            return ContradictionFinding(relation: .contradict, explanation: authored.explanation, isAuthored: true)
        }
        do {
            let v = try await driver.compare(instructions: Self.compareInstructions, prompt: comparePrompt(a, b))
            let explanation = v.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !explanation.isEmpty else { throw JudgeOutputError.empty }
            var relation = v.relation
            if relation == .contradict && v.confidence < 3 { relation = .unrelated }
            return ContradictionFinding(relation: relation, explanation: explanation, isAuthored: false)
        } catch {
            return await fallback.compare(a, b)
        }
    }

    // MARK: Mapping

    private enum JudgeOutputError: Error { case empty }

    /// A group the rules satisfied is established; otherwise the model may say partial at most.
    static func clamp(_ grade: Support, satisfied: Bool) -> Support {
        if satisfied { return .established }
        return grade == .established ? .partial : grade
    }

    // MARK: Prompts

    static let verdictInstructions = """
    You are the judge at the end of a mystery party game. A detective has named a guest and cited items from \
    their notebook. The game's rules have already decided the outcome; your job is to explain it fairly and briefly. \
    Use only the facts given in the prompt. Do not invent names, times or places.
    """

    static let compareInstructions = """
    You compare two statements made by guests in a mystery party game. Two statements conflict when they cannot \
    both be true. Use only the statements and setting given. Be brief.
    """

    struct CitedItem: Sendable, Hashable { var label: String; var text: String }

    func citedItems(_ entries: [NotebookEntry]) -> [CitedItem] {
        entries.prefix(Self.maxCitedItems).map { entry in
            switch entry.content {
            case .evidence(let id):
                let ev = caseFile.evidence.first { $0.id == id }
                let title = ev?.title ?? id.rawValue
                return CitedItem(label: title, text: Self.clip("\(title): \(ev?.detail ?? "")", Self.maxItemCharacters))
            case .statement(let s):
                let name = suspectName(s.suspect)
                return CitedItem(label: "\(name)'s statement", text: Self.clip("\(name) said: \"\(s.text)\"", Self.maxItemCharacters))
            case .contradiction(_, _, let explanation):
                return CitedItem(label: "Noted conflict", text: Self.clip("Noted conflict: \(explanation)", Self.maxItemCharacters))
            }
        }
    }

    func verdictPrompt(_ accusation: Accusation, _ result: RulesResult, _ items: [CitedItem]) -> String {
        let outcome: String = switch result.outcome {
        case .solved: "Solved. The detective named the right guest and proved enough of the case."
        case .rightCulpritWeakCase: "Right guest, weak case. The detective named the right guest but did not prove enough."
        case .wrongCulprit: "Wrong guest. The detective named someone who did not take the item."
        }
        let order: [ProofGroup.Kind] = [.opportunity, .means, .motive]
        let proven = order.filter { result.satisfied.contains($0) }.map(\.rawValue)
        let theory = Self.clip(accusation.theory.trimmingCharacters(in: .whitespacesAndNewlines), Self.maxTheoryCharacters)
        var lines = [
            "Outcome decided by the rules: \(outcome)",
            "Parts of the case the cited items prove: \(proven.isEmpty ? "none" : proven.joined(separator: ", "))",
            "The detective named: \(suspectName(accusation.culprit))",
            "Who actually took it: \(suspectName(caseFile.solution.culprit))",
            "What really happened: \(caseFile.solution.narrative)",
            "The detective's theory: \(theory.isEmpty ? "(none given)" : theory)",
            "Cited items:",
        ]
        for (i, item) in items.enumerated() { lines.append("\(i + 1). [\(item.label)] \(item.text)") }
        lines.append("Assess the accusation.")
        return lines.joined(separator: "\n")
    }

    func comparePrompt(_ a: Statement, _ b: Statement) -> String {
        """
        Setting: \(caseFile.setting)
        Statement A, from \(suspectName(a.suspect)): "\(Self.clip(a.text, Self.maxItemCharacters))"
        Statement B, from \(suspectName(b.suspect)): "\(Self.clip(b.text, Self.maxItemCharacters))"
        Do these two statements conflict?
        """
    }

    private func suspectName(_ id: SuspectID) -> String {
        caseFile.suspects.first { $0.id == id }?.name ?? id.rawValue
    }

    static func clip(_ s: String, _ n: Int) -> String {
        s.count <= n ? s : String(s.prefix(n - 1)) + "…"
    }
}
