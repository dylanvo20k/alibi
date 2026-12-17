// Engine/Generator/ColdCaseRoute.swift
// The route that solves a case, as explicit moves, derived from the case data alone: the validator's cost
// fixpoint with a derivation kept per proof. Used to set par, to prove every generated case solvable, and by
// the self-play test. When ENG's `SolutionPlanner` lands its search can replace `derive`; the step type stays.
import Foundation

enum ColdCaseRoute {
    enum Step: Codable, Sendable, Hashable {
        case take(EvidenceID)
        case ask(SuspectID, TopicID, question: String)
        /// Pin the reply that served this claim.
        case pin(ClaimID)
        case present(Proof, to: SuspectID)
        case accuse(SuspectID, cite: [Proof])
    }

    struct Plan: Sendable, Hashable {
        var steps: [Step]
        /// Questions (asks and presentations) per suspect.
        var questions: [SuspectID: Int]
        var groups: [ProofGroup.Kind]
        var total: Int { questions.values.reduce(0, +) }
    }

    /// The cheapest route to `solved` that fits the per-suspect cap. With `allGroups`, the cheapest route that
    /// cites every proof group (the three-star route). Nil when no route fits.
    static func plan(_ caseFile: CaseFile, allGroups: Bool = false) -> Plan? {
        guard let questions = questionTexts(caseFile) else { return nil }
        let origins = derive(caseFile)
        let groups = caseFile.solution.requiredProof
        let needed = allGroups ? groups.count : caseFile.solution.groupsNeededToSolve
        guard needed >= 1, needed <= groups.count else { return nil }

        var best: Plan?
        for combo in combinations(Array(groups.indices), choose: needed) {
            let options = combo.map { index in groups[index].anyOf.filter { origins[$0] != nil } }
            if options.contains(where: \.isEmpty) { continue }
            for picks in product(options) {
                var builder = Builder(caseFile: caseFile, origins: origins, questions: questions)
                for proof in picks { builder.obtain(proof) }
                let counts = builder.questionCounts
                guard counts.values.allSatisfy({ $0 <= caseFile.questionsPerSuspect }) else { continue }
                let total = counts.values.reduce(0, +)
                if let current = best, current.total <= total { continue }
                var steps = takeEverything(caseFile) + builder.steps.filter { if case .take = $0 { false } else { true } }
                steps.append(.accuse(caseFile.solution.culprit, cite: picks))
                best = Plan(steps: steps, questions: counts, groups: combo.map { groups[$0].id })
            }
        }
        return best
    }

    /// Questions in the cheapest route that solves (the validator's "cheapest solution").
    static func cheapestCost(_ caseFile: CaseFile) -> Int? { plan(caseFile)?.total }

    /// Par (PLAN-GAME 1.3, 5.3): the three-star route plus a few questions per suspect for finding it (three,
    /// or two on the hardest days), never under 1.25 times the cheapest solution, never over the cap. On the
    /// campaign's scale: about 13 for three suspects and 17 for four, against Halley's 14 and the Prompt Book's 18.
    static func par(_ caseFile: CaseFile) -> Int? {
        guard let cheapest = plan(caseFile)?.total, let full = plan(caseFile, allGroups: true)?.total else { return nil }
        let cap = caseFile.questionsPerSuspect * caseFile.suspects.count
        let quarter = Int((Double(cheapest) * 1.25).rounded(.up))
        let allowance = caseFile.suspects.count * (caseFile.meta.difficulty >= 3 ? 2 : 3)
        return min(cap, max(quarter, full + allowance))
    }

    /// For each topic, a question whose strongest topic match is that topic. Nil if some topic has none.
    static func questionTexts(_ caseFile: CaseFile) -> [TopicID: String]? {
        let matcher = TopicMatcher(topics: caseFile.topics)
        var result: [TopicID: String] = [:]
        for topic in caseFile.topics {
            let candidates = topic.keywords.sorted {
                let a = TopicMatcher.tokenize($0).count, b = TopicMatcher.tokenize($1).count
                return a != b ? a > b : $0 < $1
            } + [topic.label.lowercased()]
            guard let question = candidates.first(where: { matcher.topics(in: $0, limit: 1).first == topic.id }) else {
                return nil
            }
            result[topic.id] = question
        }
        return result
    }

    // MARK: Derivation

    private enum Origin: Hashable {
        case evidence
        case asked(SuspectID, TopicID)
        case presented(Proof, to: SuspectID)
    }

    /// The cheapest way to obtain each reachable proof, by total questions (the validator's fixpoint).
    private static func derive(_ c: CaseFile) -> [Proof: Origin] {
        var origins: [Proof: Origin] = [:]
        var cost: [Proof: [SuspectID: Int]] = [:]
        for evidence in c.evidence {
            origins[.evidence(evidence.id)] = .evidence
            cost[.evidence(evidence.id)] = [:]
        }
        for suspect in c.suspects {
            for memory in suspect.memories {
                let claim = Proof.claim(memory.claim(of: suspect.id, disclosed: false).id)
                origins[claim] = .asked(suspect.id, memory.topic)
                cost[claim] = [suspect.id: 1]
            }
        }
        func total(_ cost: [SuspectID: Int]) -> Int { cost.values.reduce(0, +) }
        var changed = true
        while changed {
            changed = false
            for suspect in c.suspects {
                for memory in suspect.memories where memory.isDisclosable {
                    let target = Proof.claim(ClaimID(memory: memory.id, kind: .admission))
                    let candidates = memory.breakingProofs.compactMap { proof in cost[proof].map { (proof, $0) } }
                    guard let (proof, base) = candidates.min(by: { total($0.1) < total($1.1) }) else { continue }
                    var candidate = base
                    candidate[suspect.id, default: 0] += 1
                    if let current = cost[target], total(current) <= total(candidate) { continue }
                    cost[target] = candidate
                    origins[target] = .presented(proof, to: suspect.id)
                    changed = true
                }
            }
        }
        return origins
    }

    /// Accumulates the steps for a set of proofs, each move once.
    private struct Builder {
        let caseFile: CaseFile
        let origins: [Proof: Origin]
        let questions: [TopicID: String]
        private(set) var steps: [Step] = []
        private var seen = Set<Step>()

        init(caseFile: CaseFile, origins: [Proof: Origin], questions: [TopicID: String]) {
            self.caseFile = caseFile
            self.origins = origins
            self.questions = questions
        }

        var questionCounts: [SuspectID: Int] {
            var counts: [SuspectID: Int] = [:]
            for step in steps {
                switch step {
                case .ask(let suspect, _, _), .present(_, let suspect): counts[suspect, default: 0] += 1
                default: break
                }
            }
            return counts
        }

        mutating func obtain(_ proof: Proof) {
            guard let origin = origins[proof] else { return }
            switch origin {
            case .evidence:
                if case .evidence(let id) = proof { add(.take(id)) }
            case .asked(let suspect, let topic):
                add(.ask(suspect, topic, question: questions[topic] ?? topic.rawValue))
                if case .claim(let id) = proof { add(.pin(id)) }
            case .presented(let breaker, let suspect):
                obtain(breaker)
                add(.present(breaker, to: suspect))
                if case .claim(let id) = proof { add(.pin(id)) }
            }
        }

        private mutating func add(_ step: Step) {
            if seen.insert(step).inserted { steps.append(step) }
        }
    }

    /// Every genuine item, in case order: taking is free and the third star needs them all.
    private static func takeEverything(_ c: CaseFile) -> [Step] {
        c.evidence.filter { !$0.isDecoy }.map { .take($0.id) }
    }

    // MARK: Combinatorics

    private static func combinations(_ items: [Int], choose k: Int) -> [[Int]] {
        guard k > 0 else { return [[]] }
        guard items.count >= k else { return [] }
        var result: [[Int]] = []
        for (index, item) in items.enumerated() {
            for rest in combinations(Array(items[(index + 1)...]), choose: k - 1) { result.append([item] + rest) }
        }
        return result
    }

    private static func product(_ options: [[Proof]]) -> [[Proof]] {
        options.reduce([[]]) { partial, choices in partial.flatMap { prefix in choices.map { prefix + [$0] } } }
    }
}
