import Foundation

enum PresentationResult: Sendable, Hashable {
    case broke([Claim])                  // the admission claims now in force
    case noEffect
}

/// One suspect's memory and disclosure state. The only place disclosure changes is `present(_:)`.
actor SuspectMind {
    /// Most claims a single `recall(matching:)` returns (PLAN section 4 per-turn budget).
    static let maxClaimsPerRecall = 3

    let suspect: Suspect
    private let matcher: TopicMatcher
    private let setting: String
    private let entityTerms: Set<String>
    private let evidenceByID: [EvidenceID: Evidence]
    private let claimTitles: [ClaimID: String]

    private var disclosed: Set<MemoryID> = []
    private var servedOrder: [MemoryID] = []
    private var turn: [ClaimID] = []
    private var presentedText: [String] = []

    init(suspect: Suspect, caseFile: CaseFile) {
        self.suspect = suspect
        matcher = TopicMatcher(topics: caseFile.topics)
        setting = caseFile.setting
        entityTerms = CaseVocabulary.entityTerms(in: caseFile)
        evidenceByID = Dictionary(caseFile.evidence.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var titles: [ClaimID: String] = [:]
        for owner in caseFile.suspects {
            for memory in owner.memories {
                for claim in memory.allClaims(of: owner.id) { titles[claim.id] = "\(owner.name): \(claim.text)" }
            }
        }
        claimTitles = titles
    }

    func beginTurn() {
        turn = []
    }

    /// Claims for the topics found in `text`, in the current disclosure state. Records them as served.
    func recall(matching text: String) -> [Claim] {
        var claims: [Claim] = []
        for topic in matcher.topics(in: text, limit: 3) {
            for claim in render(topic: topic) where !claims.contains(where: { $0.id == claim.id }) {
                claims.append(claim)
            }
        }
        let capped = Array(claims.prefix(Self.maxClaimsPerRecall))
        capped.forEach(serve)
        return capped
    }

    func recall(topic: TopicID) -> [Claim] {
        let claims = render(topic: topic)
        claims.forEach(serve)
        return claims
    }

    /// Flips disclosure for every memory this proof breaks or unlocks. Records admissions as served.
    func present(_ proof: Proof) -> PresentationResult {
        switch proof {
        case .evidence(let id):
            if let evidence = evidenceByID[id] { presentedText.append(evidence.title + ". " + evidence.detail) }
        case .claim(let id):
            if let text = claimTitles[id] { presentedText.append(text) }
        }
        var admissions: [Claim] = []
        for memory in suspect.memories
        where memory.isDisclosable && !disclosed.contains(memory.id) && memory.breakingProofs.contains(proof) {
            disclosed.insert(memory.id)
            let claim = memory.claim(of: suspect.id, disclosed: true)
            serve(claim)
            admissions.append(claim)
        }
        return admissions.isEmpty ? .noEffect : .broke(admissions)
    }

    /// Claim IDs served since `beginTurn()`.
    func endTurn() -> [ClaimID] {
        defer { turn = [] }
        return turn
    }

    /// Everything served so far, current state, deduplicated, oldest first.
    func saidSoFar() -> [Claim] {
        servedOrder.compactMap { id in
            suspect.memories.first { $0.id == id }.map { render($0) }
        }
    }

    /// Case entities and clock times this suspect may mention, given what has been served.
    /// Lowercase. Times are "h:mm" (or "h pm" / "h o'clock" when written that way).
    func allowedTerms() -> Set<String> {
        var sources = [setting, suspect.name, suspect.role]
        sources += saidSoFar().map(\.text)
        sources += turnClaimTexts()
        sources += presentedText
        var terms = CaseVocabulary.nameTerms(suspect.name)
        for source in sources {
            terms.formUnion(CaseVocabulary.clockTimes(in: source))
            for term in entityTerms where CaseVocabulary.mentions(source, term) { terms.insert(term) }
        }
        return terms
    }

    /// True once `present(_:)` has flipped this memory. Additive; for tests and reveals.
    func isDisclosed(_ memory: MemoryID) -> Bool {
        disclosed.contains(memory)
    }

    // MARK: Private

    private func render(topic: TopicID) -> [Claim] {
        suspect.memories.filter { $0.topic == topic }.map { render($0) }
    }

    private func render(_ memory: Memory) -> Claim {
        memory.claim(of: suspect.id, disclosed: disclosed.contains(memory.id))
    }

    private func serve(_ claim: Claim) {
        if !servedOrder.contains(claim.memory) { servedOrder.append(claim.memory) }
        if !turn.contains(claim.id) { turn.append(claim.id) }
    }

    /// Texts of claims served this turn that are no longer current (e.g. a cover served earlier
    /// in the same turn as its breaking presentation); they were said, so their terms are allowed.
    private func turnClaimTexts() -> [String] {
        turn.compactMap { id in
            guard let memoryID = id.memoryID, let kind = id.kind,
                  let memory = suspect.memories.first(where: { $0.id == memoryID }) else { return nil }
            return memory.allClaims(of: suspect.id).first { $0.kind == kind }?.text
        }
    }
}
