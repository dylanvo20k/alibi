import Foundation

enum PresentationResult: Sendable, Hashable {
    case broke([Claim])                  // the admission claims now in force
    case noEffect
}

/// One suspect's memory and disclosure state. Disclosure changes in exactly two places: `present(_:)`
/// (a proof breaks a story) and `register(_:)` (rapport opens a guarded memory, SF1).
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
    /// `disclosed` in the order it happened, for snapshots.
    private var disclosureOrder: [MemoryID] = []
    private var servedOrder: [MemoryID] = []
    private var turn: [ClaimID] = []
    private var presentedText: [String] = []
    /// Every proof shown to this suspect, so a guarded memory that needs one can open later (SF1).
    private var shown: Set<Proof> = []
    private var shownOrder: [Proof] = []
    /// 0...4 (SF1). Changed only by `register(_:)`.
    private(set) var rapport = 0

    init(suspect: Suspect, caseFile: CaseFile) {
        self.init(suspect: suspect, caseFile: caseFile, restoring: MindSnapshot())
    }

    /// Rebuilds a mind from a saved snapshot. IDs this suspect does not have are dropped, only memories
    /// that can change are kept as disclosed, and rapport is clamped to 0...4.
    init(suspect: Suspect, caseFile: CaseFile, restoring snapshot: MindSnapshot) {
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

        let memories = Dictionary(suspect.memories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var order: [MemoryID] = []
        for id in snapshot.disclosed where memories[id]?.isDisclosable == true && !order.contains(id) { order.append(id) }
        var served: [MemoryID] = []
        for id in snapshot.servedOrder where memories[id] != nil && !served.contains(id) { served.append(id) }
        var proofs: [Proof] = []
        for proof in snapshot.shown where !proofs.contains(proof) { proofs.append(proof) }
        disclosed = Set(order)
        disclosureOrder = order
        servedOrder = served
        shown = Set(proofs)
        shownOrder = proofs
        presentedText = snapshot.presentedText
        rapport = Rapport.clamp(snapshot.rapport)
    }

    /// Everything a save needs to rebuild this mind. The turn in progress is not part of it.
    func snapshot() -> MindSnapshot {
        MindSnapshot(disclosed: disclosureOrder, servedOrder: servedOrder, presentedText: presentedText,
                     rapport: rapport, shown: shownOrder)
    }

    /// SF1: applies the move's approach to rapport (the temperament table in `Rapport`), then opens every
    /// guarded memory whose threshold is now met. Call once per question or presentation, before the
    /// answer is recalled, so a memory opened by this move can be told in this move's answer.
    func register(_ approach: Approach) -> RapportChange {
        let before = rapport
        rapport = Rapport.applying(approach, to: rapport, temperament: suspect.persona.temperament,
                                   storyBroken: !disclosed.isEmpty)
        var opened: [MemoryID] = []
        for memory in suspect.memories
        where !disclosed.contains(memory.id) && memory.opensThroughRapport(rapport: rapport, shown: shown) {
            disclose(memory.id)
            opened.append(memory.id)
        }
        return RapportChange(rapport: rapport, delta: rapport - before, opened: opened)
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
    /// A guarded memory opens only when rapport has reached its threshold; otherwise the proof is
    /// remembered and `register(_:)` opens the memory once rapport gets there.
    func present(_ proof: Proof) -> PresentationResult {
        switch proof {
        case .evidence(let id):
            if let evidence = evidenceByID[id] { presentedText.append(evidence.title + ". " + evidence.detail) }
        case .claim(let id):
            if let text = claimTitles[id] { presentedText.append(text) }
        }
        if shown.insert(proof).inserted { shownOrder.append(proof) }
        var admissions: [Claim] = []
        for memory in suspect.memories
        where !disclosed.contains(memory.id) && memory.opens(on: proof, rapport: rapport) {
            disclose(memory.id)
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

    private func disclose(_ memory: MemoryID) {
        guard disclosed.insert(memory).inserted else { return }
        disclosureOrder.append(memory)
    }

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
