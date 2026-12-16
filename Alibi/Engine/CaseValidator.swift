import Foundation

/// Integrity, vocabulary, reachability and question-cap checks for an authored case.
struct CaseValidator: Sendable {
    /// Empty array means valid.
    func validate(_ caseFile: CaseFile) -> [String] {
        validate(caseFile, discoverable: [])
    }

    /// Like `validate(_:)`, but evidence in `discoverable` (found in the 3D scene, at no
    /// question cost) counts as reachable from the start alongside `availableAtStart` items.
    func validate(_ caseFile: CaseFile, discoverable: Set<EvidenceID>) -> [String] {
        var errors: [String] = []
        checkBasics(caseFile, &errors)
        checkIDs(caseFile, &errors)
        checkTopics(caseFile, &errors)
        checkSuspects(caseFile, &errors)
        checkProofReferences(caseFile, &errors)
        checkSolution(caseFile, &errors)
        checkVocabulary(caseFile, &errors)
        if errors.isEmpty {
            // Reachability and cost only make sense over a well-formed case.
            var reachable = caseFile
            for i in reachable.evidence.indices where discoverable.contains(reachable.evidence[i].id) {
                reachable.evidence[i].availableAtStart = true
            }
            checkReachability(reachable, &errors)
        }
        return errors
    }

    // MARK: Structure

    private func checkBasics(_ c: CaseFile, _ errors: inout [String]) {
        if c.id.isEmpty { errors.append("Case id is empty.") }
        if c.title.isEmpty { errors.append("Case title is empty.") }
        if c.briefing.isEmpty { errors.append("Case briefing is empty.") }
        if c.setting.isEmpty { errors.append("Case setting is empty.") }
        if c.questionsPerSuspect <= 0 { errors.append("questionsPerSuspect must be positive.") }
        if c.suspects.isEmpty { errors.append("Case has no suspects.") }
    }

    private func checkIDs(_ c: CaseFile, _ errors: inout [String]) {
        duplicates(c.topics.map(\.id.rawValue)).forEach { errors.append("Duplicate topic id '\($0)'.") }
        duplicates(c.facts.map(\.id.rawValue)).forEach { errors.append("Duplicate fact id '\($0)'.") }
        duplicates(c.suspects.map(\.id.rawValue)).forEach { errors.append("Duplicate suspect id '\($0)'.") }
        duplicates(c.evidence.map(\.id.rawValue)).forEach { errors.append("Duplicate evidence id '\($0)'.") }
        duplicates(c.suspects.flatMap(\.memories).map(\.id.rawValue))
            .forEach { errors.append("Duplicate memory id '\($0)' (memory ids must be unique across suspects).") }
        for memory in c.suspects.flatMap(\.memories) where memory.id.rawValue.contains("/") {
            errors.append("Memory id '\(memory.id.rawValue)' must not contain '/'.")
        }
    }

    private func checkTopics(_ c: CaseFile, _ errors: inout [String]) {
        let topicIDs = Set(c.topics.map(\.id))
        let factIDs = Set(c.facts.map(\.id))
        for topic in c.topics {
            if topic.keywords.isEmpty { errors.append("Topic '\(topic.id.rawValue)' has no keywords.") }
            for keyword in topic.keywords where keyword.isEmpty || keyword != keyword.lowercased()
                || TopicMatcher.tokenize(keyword).isEmpty {
                errors.append("Topic '\(topic.id.rawValue)' keyword '\(keyword)' must be non-empty lowercase.")
            }
        }
        for fact in c.facts {
            for topic in fact.topics where !topicIDs.contains(topic) {
                errors.append("Fact '\(fact.id.rawValue)' references unknown topic '\(topic.rawValue)'.")
            }
        }
        for suspect in c.suspects {
            for memory in suspect.memories {
                if !topicIDs.contains(memory.topic) {
                    errors.append("Memory '\(memory.id.rawValue)' references unknown topic '\(memory.topic.rawValue)'.")
                }
                if let about = memory.about, !factIDs.contains(about) {
                    errors.append("Memory '\(memory.id.rawValue)' references unknown fact '\(about.rawValue)'.")
                }
            }
        }
    }

    private func checkSuspects(_ c: CaseFile, _ errors: inout [String]) {
        for suspect in c.suspects {
            let name = suspect.id.rawValue
            if suspect.name.isEmpty { errors.append("Suspect '\(name)' has no name.") }
            if suspect.memories.isEmpty { errors.append("Suspect '\(name)' has no memories.") }
            // The dontKnow line is the answer path for every topic without a memory.
            if suspect.fallbackLines.dontKnow.isEmpty { errors.append("Suspect '\(name)' has no dontKnow line.") }
            if suspect.fallbackLines.deflect.isEmpty { errors.append("Suspect '\(name)' has no deflect line.") }
            if suspect.fallbackLines.noEffect.isEmpty { errors.append("Suspect '\(name)' has no noEffect line.") }
            if suspect.persona.openers.isEmpty { errors.append("Suspect '\(name)' has no openers.") }
            for memory in suspect.memories {
                switch memory.policy {
                case .truthful(let text):
                    if text.isEmpty { errors.append("Memory '\(memory.id.rawValue)' has empty text.") }
                case .lie(let a, let b, let proofs), .withhold(let a, let b, let proofs):
                    if a.isEmpty || b.isEmpty { errors.append("Memory '\(memory.id.rawValue)' has empty text.") }
                    if proofs.isEmpty { errors.append("Memory '\(memory.id.rawValue)' can never be broken (no proofs).") }
                }
            }
        }
    }

    private func checkProofReferences(_ c: CaseFile, _ errors: inout [String]) {
        let claimIDs = Set(c.allClaims.map(\.id))
        let evidenceIDs = Set(c.evidence.map(\.id))
        func check(_ proof: Proof, _ context: String) {
            switch proof {
            case .evidence(let id) where !evidenceIDs.contains(id):
                errors.append("\(context) references unknown evidence '\(id.rawValue)'.")
            case .claim(let id) where !claimIDs.contains(id):
                errors.append("\(context) references unknown claim '\(id.rawValue)'.")
            default: break
            }
        }
        for memory in c.suspects.flatMap(\.memories) {
            memory.breakingProofs.forEach { check($0, "Memory '\(memory.id.rawValue)'") }
        }
        for group in c.solution.requiredProof {
            group.anyOf.forEach { check($0, "Proof group '\(group.id.rawValue)'") }
        }
        for pair in c.contradictions {
            check(.claim(pair.a), "Contradiction")
            check(.claim(pair.b), "Contradiction")
            if pair.explanation.isEmpty { errors.append("Contradiction \(pair.a.rawValue) / \(pair.b.rawValue) has no explanation.") }
        }
    }

    private func checkSolution(_ c: CaseFile, _ errors: inout [String]) {
        let s = c.solution
        if !c.suspects.contains(where: { $0.id == s.culprit }) {
            errors.append("Solution culprit '\(s.culprit.rawValue)' is not a suspect.")
        }
        duplicates(s.requiredProof.map(\.id.rawValue)).forEach { errors.append("Duplicate proof group '\($0)'.") }
        for group in s.requiredProof where group.anyOf.isEmpty {
            errors.append("Proof group '\(group.id.rawValue)' is empty.")
        }
        if s.groupsNeededToSolve < 1 || s.groupsNeededToSolve > s.requiredProof.count {
            errors.append("groupsNeededToSolve must be between 1 and the number of proof groups.")
        }
        let words = TopicMatcher.tokenize(s.narrative).count
        if words > 80 { errors.append("Solution narrative is \(words) words; at most 80.") }
    }

    private func checkVocabulary(_ c: CaseFile, _ errors: inout [String]) {
        for (label, text) in authoredTexts(c) {
            for word in CaseVocabulary.bannedWords where CaseVocabulary.mentions(text, word) {
                errors.append("Banned word '\(word)' in \(label).")
            }
        }
    }

    private func authoredTexts(_ c: CaseFile) -> [(String, String)] {
        var texts: [(String, String)] = [("title", c.title), ("briefing", c.briefing), ("setting", c.setting)]
        // Topic keywords are matcher input only (never shown or sent to a model), so they may
        // include player words such as "stole"; the label is checked.
        texts += c.topics.map { ("topic \($0.id.rawValue)", $0.label) }
        texts += c.facts.map { ("fact \($0.id.rawValue)", ($0.place ?? "") + " " + $0.text) }
        texts += c.evidence.map { ("evidence \($0.id.rawValue)", $0.title + " " + $0.detail) }
        texts += c.contradictions.map { ("contradiction \($0.a.rawValue)", $0.explanation) }
        texts += [("solution", [c.solution.motive, c.solution.method, c.solution.narrative].joined(separator: " "))]
        for s in c.suspects {
            let lines = [s.name, s.role, s.persona.voice, s.persona.demeanor] + s.persona.openers
                + [s.fallbackLines.dontKnow, s.fallbackLines.deflect, s.fallbackLines.noEffect]
            texts.append(("suspect \(s.id.rawValue)", lines.joined(separator: " ")))
        }
        texts += c.allClaims.map { ("claim \($0.id.rawValue)", $0.text) }
        return texts
    }

    // MARK: Reachability and cost

    /// Moves needed per suspect to obtain a proof. Presentations count as questions.
    private struct Cost: Equatable {
        var perSuspect: [SuspectID: Int] = [:]
        var total: Int { perSuspect.values.reduce(0, +) }

        func adding(_ suspect: SuspectID) -> Cost {
            var copy = self
            copy.perSuspect[suspect, default: 0] += 1
            return copy
        }

        func merged(_ other: Cost) -> Cost {
            Cost(perSuspect: perSuspect.merging(other.perSuspect, uniquingKeysWith: +))
        }
    }

    private func checkReachability(_ c: CaseFile, _ errors: inout [String]) {
        let costs = proofCosts(c)
        for suspect in c.suspects {
            for memory in suspect.memories where memory.isDisclosable {
                let admission = Proof.claim(ClaimID(memory: memory.id, kind: .admission))
                if costs[admission] == nil {
                    errors.append("Memory '\(memory.id.rawValue)' can never be broken from the starting evidence.")
                }
            }
        }
        var groupCosts: [(ProofGroup.Kind, Cost)] = []
        for group in c.solution.requiredProof {
            let best = group.anyOf.compactMap { costs[$0] }.min { $0.total < $1.total }
            if let best { groupCosts.append((group.id, best)) } else {
                errors.append("Proof group '\(group.id.rawValue)' has no reachable proof.")
            }
        }
        for pair in c.contradictions {
            for id in [pair.a, pair.b] where costs[.claim(id)] == nil {
                errors.append("Contradiction claim '\(id.rawValue)' is unreachable.")
            }
        }
        let needed = c.solution.groupsNeededToSolve
        guard groupCosts.count >= needed, needed > 0 else {
            errors.append("Not enough reachable proof groups to solve the case.")
            return
        }
        let fits = combinations(of: groupCosts.map(\.1), choose: needed).contains { combo in
            let total = combo.reduce(Cost()) { $0.merged($1) }
            return total.perSuspect.values.allSatisfy { $0 <= c.questionsPerSuspect }
        }
        if !fits { errors.append("The solution cannot be reached within \(c.questionsPerSuspect) questions per suspect.") }
    }

    /// Cheapest cost for every reachable proof (fixpoint over admissions).
    private func proofCosts(_ c: CaseFile) -> [Proof: Cost] {
        var costs: [Proof: Cost] = [:]
        for evidence in c.evidence where evidence.availableAtStart { costs[.evidence(evidence.id)] = Cost() }
        for suspect in c.suspects {
            for memory in suspect.memories {
                let claim = memory.claim(of: suspect.id, disclosed: false)
                costs[.claim(claim.id)] = Cost().adding(suspect.id)
            }
        }
        var changed = true
        while changed {
            changed = false
            for suspect in c.suspects {
                for memory in suspect.memories where memory.isDisclosable {
                    let target = Proof.claim(ClaimID(memory: memory.id, kind: .admission))
                    guard let best = memory.breakingProofs.compactMap({ costs[$0] }).min(by: { $0.total < $1.total })
                    else { continue }
                    let candidate = best.adding(suspect.id)
                    if let current = costs[target], current.total <= candidate.total { continue }
                    costs[target] = candidate
                    changed = true
                }
            }
        }
        return costs
    }

    private func combinations<T>(of items: [T], choose k: Int) -> [[T]] {
        guard k > 0 else { return [[]] }
        guard items.count >= k else { return [] }
        var result: [[T]] = []
        for (index, item) in items.enumerated() {
            for rest in combinations(of: Array(items[(index + 1)...]), choose: k - 1) {
                result.append([item] + rest)
            }
        }
        return result
    }

    private func duplicates(_ values: [String]) -> [String] {
        var seen = Set<String>(), dupes: [String] = []
        for value in values where !seen.insert(value).inserted && !dupes.contains(value) { dupes.append(value) }
        return dupes
    }
}
