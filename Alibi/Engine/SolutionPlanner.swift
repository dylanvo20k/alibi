// Engine/SolutionPlanner.swift
// The cheapest remaining route to a proven case, as explicit steps (PLAN-GAME 8.2, SF4). Shared by the
// validator (the case's cheapest solution), the hints (what to do next) and the generator (is a seed
// solvable). Pure: it simulates the engine's own rules, never a model.
import Foundation

/// One move of a plan. Asks, warm-ups and presentations cost a question; the rest are free.
enum PlanStep: Codable, Sendable, Hashable {
    /// Light this room's lamp (decision D26). Nothing in a dark room can be taken, and no container in it
    /// opens, until this is done; it is free and done once.
    case light(room: String)
    /// Take every untaken item lying in this room, and every piece of a torn item lying there (D38).
    case search(room: String)
    /// Open this container (in this room) and take what is inside: items and pieces alike.
    case open(container: String, room: String)
    /// Ask this suspect about this topic, in their favoured approach.
    case ask(SuspectID, TopicID)
    /// Ask this suspect anything, in this approach, to raise rapport (SF1).
    case warmUp(SuspectID, Approach)
    /// Show a taken item or a pinned statement to this suspect, in their favoured approach.
    case present(Proof, to: SuspectID)
    /// Pin the latest reply from this suspect that served a claim of this memory.
    case pin(SuspectID, MemoryID)
    /// Accuse the culprit, citing `SolutionPlanner.citations`.
    case accuse

    /// True for the moves that use up one of a suspect's questions.
    var costsQuestion: Bool {
        switch self {
        case .ask, .warmUp, .present: true
        case .light, .search, .open, .pin, .accuse: false
        }
    }

    /// The suspect the step is addressed to, if any.
    var suspect: SuspectID? {
        switch self {
        case .ask(let id, _), .warmUp(let id, _), .present(_, let id), .pin(let id, _): id
        case .light, .search, .open, .accuse: nil
        }
    }
}

enum SolutionPlanner {
    /// The question a blind player asks for a `warmUp` step. Matches no topic in any bundled case, so it
    /// changes rapport and nothing else.
    static let warmUpQuestion = "How are you holding up?"

    /// Cheapest remaining route to `solved` from this game, ending in `.accuse`. `[.accuse]` when the
    /// notebook already proves the case; `[]` when the case is closed; nil when no route fits in the
    /// questions left.
    ///
    /// - Parameters:
    ///   - minds: each suspect's snapshot; a missing suspect counts as untouched.
    ///   - evidenceRooms: the room of every item still to be found (staging, or the layout's evidenceRoom).
    ///     An untaken item with no room cannot be found.
    ///   - containers: the container hiding each concealed item.
    ///   - darkRooms: the rooms (as named in `evidenceRooms`) whose lamp is not lit yet (D26). The plan
    ///     lights each one, for free, before the first thing it takes there. A lamp is a step, so of two
    ///     routes that cost the same questions the one with fewer lamps to light wins.
    ///   - pieceRooms: the room of every piece of a torn item still to be found (D33, D38). A torn item is
    ///     never listed in `evidenceRooms`: it is in hand when its last piece is, so the plan searches every
    ///     room that holds a missing piece before it uses the item. A torn item with a missing piece that
    ///     has no room cannot be found.
    ///   - pieceContainers: the container hiding each concealed piece.
    static func plan(caseFile: CaseFile, state: GameState, minds: [SuspectID: MindSnapshot],
                     evidenceRooms: [EvidenceID: String], containers: [EvidenceID: String] = [:],
                     darkRooms: Set<String> = [], pieceRooms: [PieceID: String] = [:],
                     pieceContainers: [PieceID: String] = [:]) -> [PlanStep]? {
        guard state.verdict == nil else { return [] }
        let findable = findable(caseFile: caseFile, state: state, evidenceRooms: evidenceRooms, pieceRooms: pieceRooms)
        let start = PlannerStart(caseFile: caseFile, state: state, minds: minds, findable: findable)
        var sim = Simulation(caseFile: caseFile, state: state, minds: minds,
                             evidenceRooms: evidenceRooms, containers: containers, darkRooms: darkRooms,
                             pieceRooms: pieceRooms, pieceContainers: pieceContainers)
        sim.budget = state.questionsLeft
        return best(caseFile: caseFile, start: start, simulation: sim)
    }

    /// The plan for a fresh game in which every item in `evidenceRooms`, and every torn item whose pieces
    /// are all in `pieceRooms`, can be found. The validator's cheapest solution is `cost(of:)` of this plan.
    static func plan(caseFile: CaseFile, evidenceRooms: [EvidenceID: String],
                     containers: [EvidenceID: String] = [:], darkRooms: Set<String> = [],
                     pieceRooms: [PieceID: String] = [:], pieceContainers: [PieceID: String] = [:]) -> [PlanStep]? {
        plan(caseFile: caseFile, state: GameState(caseFile: caseFile), minds: [:],
             evidenceRooms: evidenceRooms, containers: containers, darkRooms: darkRooms,
             pieceRooms: pieceRooms, pieceContainers: pieceContainers)
    }

    /// The items that can still be found: every ordinary item with a room, and every torn item whose
    /// missing pieces all have one. A room given for a torn item itself counts for nothing.
    static func findable(caseFile: CaseFile, state: GameState, evidenceRooms: [EvidenceID: String],
                         pieceRooms: [PieceID: String]) -> Set<EvidenceID> {
        var findable = Set(evidenceRooms.keys)
        for item in caseFile.evidence where item.isTorn {
            let missing = (item.pieces ?? []).filter { !state.hasFound($0.id) }
            if missing.allSatisfy({ pieceRooms[$0.id] != nil }) { findable.insert(item.id) } else { findable.remove(item.id) }
        }
        return findable
    }

    /// Questions the plan uses (asks, warm-ups and presentations).
    static func cost(of plan: [PlanStep]) -> Int {
        plan.filter(\.costsQuestion).count
    }

    /// Questions the plan uses per suspect.
    static func questions(in plan: [PlanStep]) -> [SuspectID: Int] {
        plan.reduce(into: [:]) { counts, step in
            if step.costsQuestion, let suspect = step.suspect { counts[suspect, default: 0] += 1 }
        }
    }

    /// The chain depth the easiest solution is forced through (PLAN-GAME 2.1): 0 when no needed group
    /// depends on one admission breaking another. 0 for an unsolvable case.
    static func chainDepth(of caseFile: CaseFile) -> Int {
        PlannerModel(caseFile: caseFile).chainProfile()?.depth ?? 0
    }

    /// The chain depth and how many needed groups sit at it (the row's "2, twice"). Nil when unsolvable.
    static func chainProfile(of caseFile: CaseFile) -> (depth: Int, deepGroups: Int)? {
        PlannerModel(caseFile: caseFile).chainProfile()
    }

    /// Notebook entries to cite for a proven case: fewest entries covering the needed groups, at most four,
    /// in notebook order. Nil when the notebook does not prove enough groups.
    static func citations(caseFile: CaseFile, state: GameState) -> [NotebookEntry]? {
        let rules = VerdictRules(caseFile: caseFile)
        let needed = caseFile.solution.groupsNeededToSolve
        var covered = Set<ProofGroup.Kind>()
        var chosen: [NotebookEntry] = []
        let helps = state.notebook.map { ($0, rules.groups(satisfiedBy: $0, context: state.notebook)) }
        while covered.count < needed, chosen.count < 4 {
            let next = helps.filter { entry, _ in !chosen.contains(entry) }
                .max { $0.1.subtracting(covered).count < $1.1.subtracting(covered).count }
            guard let (entry, groups) = next, !groups.subtracting(covered).isEmpty else { break }
            chosen.append(entry)
            covered.formUnion(groups)
        }
        guard covered.count >= needed, needed > 0 else { return nil }
        let order = Dictionary(state.notebook.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        return chosen.sorted { order[$0.id, default: 0] < order[$1.id, default: 0] }
    }

    /// A short question the topic matcher reads as `topic` first (alone when possible). For a blind player
    /// and for hint text; the topic's label when no keyword works.
    static func question(about topic: TopicID, in caseFile: CaseFile) -> String {
        let matcher = TopicMatcher(topics: caseFile.topics)
        guard let keywords = caseFile.topics.first(where: { $0.id == topic })?.keywords else { return "" }
        let phrases = keywords.map { "\($0)?" }
        if let alone = phrases.first(where: { matcher.topics(in: $0) == [topic] }) { return alone }
        if let first = phrases.first(where: { matcher.topics(in: $0).first == topic }) { return first }
        return caseFile.topics.first { $0.id == topic }.map { "\($0.label)?" } ?? ""
    }

    // MARK: Selection

    private static func best(caseFile: CaseFile, start: PlannerStart, simulation: Simulation) -> [PlanStep]? {
        let model = PlannerModel(caseFile: caseFile)
        let costs = model.costs(from: start)
        var best: (score: [Int], steps: [PlanStep])?
        var index = 0
        for combo in model.groupCombinations() {
            let options = combo.map { group in
                group.anyOf.filter { costs[$0] != nil }
                    .enumerated().sorted { a, b in
                        let (x, y) = (costs[a.element]!.total, costs[b.element]!.total)
                        return x != y ? x < y : a.offset < b.offset
                    }.map(\.element)
            }
            guard options.allSatisfy({ !$0.isEmpty }) else { continue }
            for selection in product(options) {
                defer { index += 1 }
                var sim = simulation
                sim.costs = costs
                guard sim.run(targets: selection), sim.fitsBudget else { continue }
                let steps = sim.finishedSteps()
                let score = [cost(of: steps), steps.count, index]
                if best == nil || score.lexicographicallyPrecedes(best!.score) { best = (score, steps) }
            }
        }
        return best?.steps
    }

    private static func product(_ lists: [[Proof]]) -> [[Proof]] {
        lists.reduce([[]]) { partial, list in partial.flatMap { prefix in list.map { prefix + [$0] } } }
    }
}

// MARK: - The engine, simulated

/// Plays moves against a copy of the engine's rules: rapport, guarded opening, topic recall with its
/// three-claim cap, presentations and pins. A value type, so a failed route is rolled back by copying.
private struct Simulation {
    struct Reply { var suspect: SuspectID; var claims: [ClaimID] }

    let caseFile: CaseFile
    let suspects: [SuspectID: Suspect]
    let owners: [MemoryID: SuspectID]
    let matcher: TopicMatcher
    let evidenceRooms: [EvidenceID: String]
    let containers: [EvidenceID: String]
    let pieceRooms: [PieceID: String]
    let pieceContainers: [PieceID: String]
    /// Every torn item's pieces, in the case's order (D33). A torn item is collected with its last piece.
    let torn: [EvidenceID: [PieceID]]
    /// Rooms whose lamp is still unlit; a room leaves the set when the plan lights it.
    var darkRooms: Set<String>
    var costs: [Proof: QuestionCost] = [:]
    var budget: [SuspectID: Int] = [:]

    var collected: Set<EvidenceID> = []
    var foundPieces: Set<PieceID> = []
    var pinned: Set<ClaimID> = []
    var replies: [Reply] = []
    var pinnedReplies: Set<Int> = []
    var disclosed: [SuspectID: Set<MemoryID>] = [:]
    var rapport: [SuspectID: Int] = [:]
    var shown: [SuspectID: Set<Proof>] = [:]
    var used: [SuspectID: Int] = [:]
    var steps: [PlanStep] = []

    init(caseFile: CaseFile, state: GameState, minds: [SuspectID: MindSnapshot],
         evidenceRooms: [EvidenceID: String], containers: [EvidenceID: String], darkRooms: Set<String> = [],
         pieceRooms: [PieceID: String] = [:], pieceContainers: [PieceID: String] = [:]) {
        self.caseFile = caseFile
        self.darkRooms = darkRooms
        self.pieceRooms = pieceRooms
        self.pieceContainers = pieceContainers
        torn = Dictionary(caseFile.evidence.filter(\.isTorn).map { ($0.id, ($0.pieces ?? []).map(\.id)) },
                          uniquingKeysWith: { first, _ in first })
        foundPieces = Set(state.foundPieces)
        suspects = Dictionary(caseFile.suspects.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var owners: [MemoryID: SuspectID] = [:]
        for suspect in caseFile.suspects { for memory in suspect.memories { owners[memory.id] = owners[memory.id] ?? suspect.id } }
        self.owners = owners
        matcher = TopicMatcher(topics: caseFile.topics)
        self.evidenceRooms = evidenceRooms
        self.containers = containers
        for entry in state.notebook {
            switch entry.content {
            case .evidence(let id): collected.insert(id)
            case .statement(let statement): pinned.formUnion(statement.claims)
            case .contradiction: break
            }
        }
        for suspect in caseFile.suspects {
            let mind = minds[suspect.id] ?? MindSnapshot()
            disclosed[suspect.id] = Set(mind.disclosed)
            rapport[suspect.id] = Rapport.clamp(mind.rapport)
            shown[suspect.id] = Set(mind.shown)
            // Replies already on screen, newest last, so `pin` can reach them.
            for message in state.transcripts[suspect.id] ?? [] {
                guard let reply = message.reply, reply.isPinnable, !reply.claims.isEmpty else { continue }
                if reply.claims.allSatisfy(pinned.contains) { continue }
                replies.append(Reply(suspect: suspect.id, claims: reply.claims))
            }
        }
    }

    var fitsBudget: Bool {
        used.allSatisfy { suspect, count in count <= (budget[suspect] ?? 0) }
    }

    /// Light, search and open steps first (free, and they depend on nothing but each other's order: a room is
    /// lit before anything is taken from it), then the rest in order, then accuse.
    func finishedSteps() -> [PlanStep] {
        let finds = steps.filter {
            switch $0 {
            case .light, .search, .open: true
            default: false
            }
        }
        return finds + steps.filter { !finds.contains($0) } + [.accuse]
    }

    // MARK: Targets

    /// Acquires every target proof. First-heard claims anywhere in the route go first, because a cover
    /// cannot be heard once its memory has broken.
    mutating func run(targets: [Proof]) -> Bool {
        var early: [Proof] = []
        for target in targets { collectFirstHeard(target, into: &early, visiting: []) }
        for proof in early + targets where !acquire(proof) { return false }
        return true
    }

    private func collectFirstHeard(_ proof: Proof, into list: inout [Proof], visiting: Set<Proof>) {
        guard !visiting.contains(proof), !have(proof), case .claim(let id) = proof,
              let memory = memory(of: id), let kind = id.kind else { return }
        if kind != .admission {
            if !list.contains(proof) { list.append(proof) }
            return
        }
        guard let route = cheapestBreaker(of: memory) else { return }
        collectFirstHeard(route, into: &list, visiting: visiting.union([proof]))
    }

    // MARK: Acquiring proofs

    func have(_ proof: Proof) -> Bool {
        switch proof {
        case .evidence(let id): collected.contains(id)
        case .claim(let id): pinned.contains(id)
        }
    }

    mutating func acquire(_ proof: Proof) -> Bool {
        if have(proof) { return true }
        var trial = self
        guard trial.tryAcquire(proof) else { return false }
        self = trial
        return true
    }

    private mutating func tryAcquire(_ proof: Proof) -> Bool {
        switch proof {
        case .evidence(let id):
            if let pieces = torn[id] {
                // A torn item: every room that holds a missing piece, in the case's order of pieces.
                for piece in pieces where !foundPieces.contains(piece) {
                    guard let room = pieceRooms[piece] else { return false }
                    take(from: room, container: pieceContainers[piece])
                }
                return collected.contains(id)
            }
            guard let room = evidenceRooms[id] else { return false }
            take(from: room, container: containers[id])
            return collected.contains(id)
        case .claim(let id):
            guard let kind = id.kind, let memory = memory(of: id), let suspect = owners[memory.id] else { return false }
            if served(id) { return pin(suspect, memory.id, wanting: id) }
            if kind != .admission {
                // A first-heard claim is only said while the memory has not changed.
                guard memory.claim(of: suspect, disclosed: isDisclosed(memory.id, of: suspect)).id == id else { return false }
                return ask(suspect, memory.topic, wanting: id) && pin(suspect, memory.id, wanting: id)
            }
            return admit(memory, of: suspect, claim: id)
        }
    }

    /// Lights the room if it is dark, then opens the container, or searches the room when there is none.
    /// Either takes everything there, items and pieces alike (D38); a torn item is collected with the last
    /// of its pieces, never by a search of a room listed for it.
    private mutating func take(from room: String, container: String?) {
        if darkRooms.remove(room) != nil { emit(.light(room: room)) }
        let pieces: [PieceID]
        if let container {
            emit(.open(container: container, room: room))
            collected.formUnion(containers.filter { $0.value == container && torn[$0.key] == nil }.map(\.key))
            pieces = pieceContainers.filter { $0.value == container }.map(\.key)
        } else {
            emit(.search(room: room))
            collected.formUnion(evidenceRooms.filter { $0.value == room && containers[$0.key] == nil && torn[$0.key] == nil }
                .map(\.key))
            pieces = pieceRooms.filter { $0.value == room && pieceContainers[$0.key] == nil }.map(\.key)
        }
        foundPieces.formUnion(pieces)
        for (item, parts) in torn where parts.allSatisfy(foundPieces.contains) { collected.insert(item) }
    }

    /// Gets `memory`'s admission said and pinned.
    private mutating func admit(_ memory: Memory, of suspect: SuspectID, claim id: ClaimID) -> Bool {
        if isDisclosed(memory.id, of: suspect) {
            return ask(suspect, memory.topic, wanting: id) && pin(suspect, memory.id, wanting: id)
        }
        guard let opensAt = memory.opensAt else {
            // A lie or a withhold: show the cheapest proof that breaks it.
            for proof in breakers(of: memory) {
                var trial = self
                if trial.acquire(proof), trial.present(proof, to: suspect), trial.isDisclosed(memory.id, of: suspect),
                   trial.pin(suspect, memory.id, wanting: id) {
                    self = trial
                    return true
                }
            }
            return false
        }
        // Guarded (SF1). A steady suspect warms only after one of their stories broke.
        if suspects[suspect]?.persona.temperament == .steady, disclosed[suspect, default: []].isEmpty,
           !breakFirstStory(of: suspect, sparing: memory.id) {
            return false
        }
        let proofs = memory.breakingProofs
        if proofs.isEmpty || proofs.contains(where: { shown[suspect, default: []].contains($0) }) {
            // Rapport alone (or a proof already shown): warm up, then the question that reaches the
            // threshold opens it and is told the admission.
            return warmUp(suspect, toReach: opensAt) && ask(suspect, memory.topic, wanting: id)
                && pin(suspect, memory.id, wanting: id)
        }
        for proof in breakers(of: memory) {
            var trial = self
            if trial.acquire(proof), trial.warmUp(suspect, toReach: opensAt), trial.present(proof, to: suspect),
               trial.isDisclosed(memory.id, of: suspect), trial.pin(suspect, memory.id, wanting: id) {
                self = trial
                return true
            }
        }
        return false
    }

    /// Breaks the cheapest story of a steady suspect that is not guarded, so their rapport can rise.
    private mutating func breakFirstStory(of suspect: SuspectID, sparing spared: MemoryID) -> Bool {
        guard let memories = suspects[suspect]?.memories else { return false }
        let candidates = memories.filter { $0.id != spared && $0.opensAt == nil && $0.isDisclosable }
            .sorted { cost(ofAdmission: $0) < cost(ofAdmission: $1) }
        for candidate in candidates {
            for proof in breakers(of: candidate) {
                var trial = self
                if trial.acquire(proof), trial.present(proof, to: suspect), !trial.disclosed[suspect, default: []].isEmpty {
                    self = trial
                    return true
                }
            }
        }
        return false
    }

    // MARK: Moves

    private mutating func register(_ suspect: SuspectID) {
        guard let person = suspects[suspect] else { return }
        let temperament = person.persona.temperament
        let now = Rapport.applying(temperament.favouredApproach, to: rapport[suspect, default: 0],
                                   temperament: temperament, storyBroken: !disclosed[suspect, default: []].isEmpty)
        rapport[suspect] = now
        for memory in person.memories
        where !isDisclosed(memory.id, of: suspect) && memory.opensThroughRapport(rapport: now, shown: shown[suspect, default: []]) {
            disclosed[suspect, default: []].insert(memory.id)
        }
        used[suspect, default: 0] += 1
    }

    /// Warm-ups until the next favoured move brings rapport to `threshold`. False when rapport cannot rise.
    private mutating func warmUp(_ suspect: SuspectID, toReach threshold: Int) -> Bool {
        guard let temperament = suspects[suspect]?.persona.temperament else { return false }
        while true {
            let current = rapport[suspect, default: 0]
            let next = Rapport.applying(temperament.favouredApproach, to: current, temperament: temperament,
                                        storyBroken: !disclosed[suspect, default: []].isEmpty)
            if next >= threshold { return true }
            guard next > current else { return false }
            emit(.warmUp(suspect, temperament.favouredApproach))
            register(suspect)
            recall(suspect, SolutionPlanner.warmUpQuestion)
        }
    }

    private mutating func ask(_ suspect: SuspectID, _ topic: TopicID, wanting claim: ClaimID) -> Bool {
        emit(.ask(suspect, topic))
        register(suspect)
        recall(suspect, SolutionPlanner.question(about: topic, in: caseFile))
        return served(claim)
    }

    /// `SuspectMind.recall(matching:)`: the claims for the matched topics, current state, at most three.
    private mutating func recall(_ suspect: SuspectID, _ text: String) {
        guard let person = suspects[suspect] else { return }
        var claims: [ClaimID] = []
        for topic in matcher.topics(in: text, limit: 3) {
            for memory in person.memories where memory.topic == topic {
                let id = memory.claim(of: suspect, disclosed: isDisclosed(memory.id, of: suspect)).id
                if !claims.contains(id) { claims.append(id) }
            }
        }
        claims = Array(claims.prefix(SuspectMind.maxClaimsPerRecall))
        if !claims.isEmpty { replies.append(Reply(suspect: suspect, claims: claims)) }
    }

    private mutating func present(_ proof: Proof, to suspect: SuspectID) -> Bool {
        guard have(proof), let person = suspects[suspect] else { return false }
        emit(.present(proof, to: suspect))
        register(suspect)
        shown[suspect, default: []].insert(proof)
        var admissions: [ClaimID] = []
        for memory in person.memories
        where !isDisclosed(memory.id, of: suspect) && memory.opens(on: proof, rapport: rapport[suspect, default: 0]) {
            disclosed[suspect, default: []].insert(memory.id)
            admissions.append(ClaimID(memory: memory.id, kind: .admission))
        }
        if !admissions.isEmpty { replies.append(Reply(suspect: suspect, claims: admissions)) }
        return true
    }

    /// Pins the latest reply from `suspect` serving a claim of `memory`; succeeds when `claim` is pinned.
    private mutating func pin(_ suspect: SuspectID, _ memory: MemoryID, wanting claim: ClaimID) -> Bool {
        if pinned.contains(claim) { return true }
        guard let index = replies.indices.last(where: { i in
            replies[i].suspect == suspect && replies[i].claims.contains { $0.memoryID == memory }
        }) else { return false }
        emit(.pin(suspect, memory))
        if pinnedReplies.insert(index).inserted { pinned.formUnion(replies[index].claims) }
        return pinned.contains(claim)
    }

    private mutating func emit(_ step: PlanStep) {
        switch step {
        case .light, .search, .open:
            if steps.contains(step) { return }
        default: break
        }
        steps.append(step)
    }

    // MARK: Lookups

    private func served(_ claim: ClaimID) -> Bool {
        replies.indices.contains { !pinnedReplies.contains($0) && replies[$0].claims.contains(claim) }
    }

    private func isDisclosed(_ memory: MemoryID, of suspect: SuspectID) -> Bool {
        disclosed[suspect, default: []].contains(memory)
    }

    private func memory(of claim: ClaimID) -> Memory? {
        guard let id = claim.memoryID, let owner = owners[id] else { return nil }
        return suspects[owner]?.memories.first { $0.id == id }
    }

    /// The memory's breaking proofs that can be reached, cheapest first.
    private func breakers(of memory: Memory) -> [Proof] {
        memory.breakingProofs.enumerated()
            .filter { costs[$0.element] != nil }
            .sorted { a, b in
                let (x, y) = (costs[a.element]!.total, costs[b.element]!.total)
                return x != y ? x < y : a.offset < b.offset
            }.map(\.element)
    }

    private func cheapestBreaker(of memory: Memory) -> Proof? {
        breakers(of: memory).first
    }

    private func cost(ofAdmission memory: Memory) -> Int {
        costs[.claim(ClaimID(memory: memory.id, kind: .admission))]?.total ?? .max
    }
}
