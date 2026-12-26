import Foundation

// The Sergeant's route: the cheapest remaining way from the player's notebook to a proven case, as explicit
// steps. Pure. Everything is read from `GameState` (the notebook and the replies the player received), so the
// route can never assume something the engine has not shown the player. A generalisation of the validator's
// cost fixpoint; it stands in for ENG's `SolutionPlanner` until that lands (docs/specs/SGT-sergeant.md 3.3).

/// One move on the route. Asking and presenting cost a question of that suspect's; the rest are free.
enum HintStep: Hashable, Sendable {
    /// Take an item from the scene.
    case search(EvidenceID)
    /// Take one piece of a torn item from the scene (D33). The item is in hand when its last piece is.
    case piece(PieceID)
    /// Ask a suspect about a subject.
    case ask(SuspectID, TopicID)
    /// Show something from the notebook to a suspect.
    case present(Proof, to: SuspectID)
    /// Pin the reply that served this claim.
    case pin(SuspectID, ClaimID)
    /// Ask this suspect anything in this approach, raising rapport to `toRapport` (SF1). One step per level,
    /// so routes that need the same suspect warmer share the steps.
    case warmUp(SuspectID, Approach, toRapport: Int)
    /// Name the culprit and cite these proofs.
    case accuse(SuspectID, cite: [Proof])

    /// The suspect whose question this step spends, if any.
    var spends: SuspectID? {
        switch self {
        case .ask(let suspect, _), .present(_, let suspect), .warmUp(let suspect, _, _): suspect
        case .search, .piece, .pin, .accuse: nil
        }
    }
}

/// Where the pieces of torn items lie, as the player reads it (D38). Diorama data, like the room titles and
/// the dark rooms the Sergeant is given for items; never from the case.
struct PieceSites: Sendable, Hashable {
    /// The room of each piece, by its title ("press hall").
    var rooms: [PieceID: String] = [:]
    /// What each concealed piece is inside, as the player reads it ("the box of spent type").
    var containers: [PieceID: String] = [:]
    /// The room of each piece that lies in a room still dark (D26), by its title.
    var dark: [PieceID: String] = [:]
}

enum HintRoute {
    /// How many candidate proofs per proof group are tried when choosing groups.
    static let candidatesPerGroup = 4

    /// The cheapest route to `solved` from this state, ending in `.accuse`. Nil when the case is closed or no
    /// route fits the questions left. `minds` gives each suspect's rapport and what they were shown (SF1);
    /// a missing suspect counts as untouched.
    static func plan(caseFile: CaseFile, state: GameState, minds: [SuspectID: MindSnapshot] = [:]) -> [HintStep]? {
        guard state.verdict == nil else { return nil }
        let recipes = Recipes(caseFile: caseFile, state: state, minds: minds).all()
        let solution = caseFile.solution
        let needed = max(1, solution.groupsNeededToSolve)

        // Each group's candidates, cheapest first.
        var options: [[Candidate]] = []
        for group in solution.requiredProof {
            let ranked: [Candidate] = group.anyOf.compactMap { proof in
                recipes[proof].map { Candidate(proof: proof, recipe: $0) }
            }
            options.append(Array(ranked.sorted { $0.recipe.isCheaper(than: $1.recipe) }.prefix(candidatesPerGroup)))
        }

        var best: (recipe: Recipe, cite: [Proof])?
        let indices: [Int] = Array(options.indices)
        for groups in combinations(indices, choose: needed) {
            let lists: [[Candidate]] = groups.map { options[$0] }
            guard lists.allSatisfy({ !$0.isEmpty }) else { continue }
            for choice in product(lists) {
                let merged = choice.reduce(Recipe()) { $0.merged($1.recipe) }
                guard merged.fits(state.questionsLeft) else { continue }
                if let current = best, !merged.isCheaper(than: current.recipe) { continue }
                best = (merged, choice.map(\.proof))
            }
        }
        guard let best else { return nil }
        return best.recipe.steps + [.accuse(solution.culprit, cite: best.cite)]
    }

    /// The dark room that stands before a step (decision D26): an item cannot be taken until the lamp of its
    /// room is lit, and lighting it is free, so the Sergeant names the room and not the item. `darkRooms`
    /// gives, for each item lying in a room that is still dark, that room as the player reads it; like the
    /// planner's `containers`, it comes from the diorama, never from the case. `darkPieces` gives the same for
    /// each piece of a torn item: pieces obey dark rooms exactly as items do (D38).
    static func darkRoom(before step: HintStep, darkRooms: [EvidenceID: String],
                         darkPieces: [PieceID: String] = [:]) -> String? {
        switch step {
        case .search(let item): darkRooms[item]
        case .piece(let piece): darkPieces[piece]
        case .ask, .present, .pin, .warmUp, .accuse: nil
        }
    }

    /// The same for the next step of the route from this state, or nil when nothing dark is in the way.
    static func darkRoomAhead(caseFile: CaseFile, state: GameState, minds: [SuspectID: MindSnapshot] = [:],
                              darkRooms: [EvidenceID: String], darkPieces: [PieceID: String] = [:]) -> String? {
        guard !darkRooms.isEmpty || !darkPieces.isEmpty,
              let step = plan(caseFile: caseFile, state: state, minds: minds)?.first else { return nil }
        return darkRoom(before: step, darkRooms: darkRooms, darkPieces: darkPieces)
    }

    /// Questions a route spends, per suspect.
    static func cost(of steps: [HintStep]) -> [SuspectID: Int] {
        steps.reduce(into: [:]) { cost, step in
            if let suspect = step.spends { cost[suspect, default: 0] += 1 }
        }
    }

    struct Candidate: Sendable {
        var proof: Proof
        var recipe: Recipe
    }

    // MARK: Recipes

    /// An ordered list of steps that obtains a proof, prerequisites first.
    struct Recipe: Hashable, Sendable {
        var steps: [HintStep] = []

        var cost: [SuspectID: Int] { HintRoute.cost(of: steps) }
        var total: Int { steps.reduce(0) { $0 + ($1.spends == nil ? 0 : 1) } }

        /// Steps of both, each once, in first-seen order. A shared prerequisite is paid once.
        func merged(_ other: Recipe) -> Recipe {
            var result = self
            for step in other.steps where !result.steps.contains(step) { result.steps.append(step) }
            return result
        }

        func appending(_ more: HintStep...) -> Recipe {
            appending(contentsOf: more)
        }

        func appending(contentsOf more: [HintStep]) -> Recipe {
            var result = self
            for step in more where !result.steps.contains(step) { result.steps.append(step) }
            return result
        }

        func fits(_ questionsLeft: [SuspectID: Int]) -> Bool {
            cost.allSatisfy { suspect, used in used <= questionsLeft[suspect, default: 0] }
        }

        /// Fewer questions, then fewer steps.
        func isCheaper(than other: Recipe) -> Bool {
            total != other.total ? total < other.total : steps.count < other.steps.count
        }
    }

    /// The cheapest recipe for every reachable proof, from what the player holds and has heard.
    struct Recipes {
        let caseFile: CaseFile
        let held: Set<Proof>
        let broken: Set<MemoryID>
        /// Claims served in a pinnable reply, by the suspect who said them.
        let heard: [ClaimID: SuspectID]
        /// Each suspect's rapport and the proofs shown to them, from their mind.
        let minds: [SuspectID: MindSnapshot]
        /// The pieces of torn items found so far (D33).
        let foundPieces: Set<PieceID>

        init(caseFile: CaseFile, state: GameState, minds: [SuspectID: MindSnapshot] = [:]) {
            self.caseFile = caseFile
            self.minds = minds
            foundPieces = Set(state.foundPieces)
            held = MonologuePlanner.heldProofs(state)
            var heard: [ClaimID: SuspectID] = [:]
            var broken = Set<MemoryID>()
            for (suspect, messages) in state.transcripts {
                for message in messages {
                    guard let reply = message.reply else { continue }
                    broken.formUnion(reply.brokeMemories)
                    for claim in reply.claims {
                        if claim.kind == .admission, let memory = claim.memoryID { broken.insert(memory) }
                        if reply.isPinnable { heard[claim] = suspect }
                    }
                }
            }
            // A guarded memory rapport opened is told the next time its subject comes up.
            for mind in minds.values { broken.formUnion(mind.disclosed) }
            self.heard = heard
            self.broken = broken
        }

        func all() -> [Proof: Recipe] {
            var recipes: [Proof: Recipe] = [:]
            for proof in held { recipes[proof] = Recipe() }
            for evidence in caseFile.evidence where recipes[.evidence(evidence.id)] == nil {
                // A torn item is found piece by piece, in the case's order; it is in hand with the last.
                let pieces = (evidence.pieces ?? []).map(\.id)
                recipes[.evidence(evidence.id)] = pieces.isEmpty
                    ? Recipe(steps: [.search(evidence.id)])
                    : Recipe(steps: pieces.filter { !foundPieces.contains($0) }.map(HintStep.piece))
            }
            // Claims that need no presentation: heard (pin), or askable in the memory's current state.
            for suspect in caseFile.suspects {
                for memory in suspect.memories {
                    for claim in memory.allClaims(of: suspect.id) where recipes[.claim(claim.id)] == nil {
                        if let recipe = direct(claim, memory: memory, suspect: suspect.id) {
                            recipes[.claim(claim.id)] = recipe
                        }
                    }
                }
            }
            // Admissions of unbroken memories, through their cheapest breaking proof, to a fixpoint.
            var changed = true
            while changed {
                changed = false
                for suspect in caseFile.suspects {
                    for memory in suspect.memories where memory.isDisclosable && !broken.contains(memory.id) {
                        let admission = ClaimID(memory: memory.id, kind: .admission)
                        let target = Proof.claim(admission)
                        if held.contains(target) { continue }
                        let candidates = breaking(memory, of: suspect, admission: admission, recipes: recipes)
                        guard let cheapest = candidates.min(by: { $0.isCheaper(than: $1) }) else { continue }
                        if let current = recipes[target], !cheapest.isCheaper(than: current) { continue }
                        recipes[target] = cheapest
                        changed = true
                    }
                }
            }
            return recipes
        }

        /// Ways to break `memory`, each a recipe ending in pinning its admission. A guarded memory below its
        /// rapport first needs warm-ups; one that opens on rapport alone, or whose proof was already shown,
        /// then needs its subject asked about.
        private func breaking(_ memory: Memory, of suspect: Suspect, admission: ClaimID,
                              recipes: [Proof: Recipe]) -> [Recipe] {
            let pin = HintStep.pin(suspect.id, admission)
            guard let opensAt = memory.opensAt else {
                return memory.breakingProofs.compactMap { proof in
                    recipes[proof].map { $0.appending(.present(proof, to: suspect.id), pin) }
                }
            }
            let mind = minds[suspect.id] ?? MindSnapshot()
            let rapport = Rapport.clamp(mind.rapport)
            let shown = Set(mind.shown)
            var warmUps: [HintStep] = []
            if rapport < opensAt {
                // A steady suspect warms only once one of their stories has broken.
                let storyBroken = suspect.memories.contains { broken.contains($0.id) }
                if suspect.persona.temperament == .steady, !storyBroken { return [] }
                let approach = suspect.persona.temperament.favouredApproach
                warmUps = ((rapport + 1)...opensAt).map { .warmUp(suspect.id, approach, toRapport: $0) }
            }
            let proofs = memory.breakingProofs
            if proofs.isEmpty || proofs.contains(where: shown.contains) {
                return [Recipe(steps: warmUps + [.ask(suspect.id, memory.topic), pin])]
            }
            return proofs.compactMap { proof in
                recipes[proof].map { $0.appending(contentsOf: warmUps + [.present(proof, to: suspect.id), pin]) }
            }
        }

        /// A claim obtained without presenting anything: pin it if heard, otherwise ask for it when asking
        /// would serve it now. Nil for the admission of an unbroken memory, and for a story that can no longer
        /// be heard (its memory broke before the player heard it).
        private func direct(_ claim: Claim, memory: Memory, suspect: SuspectID) -> Recipe? {
            if heard[claim.id] != nil { return Recipe(steps: [.pin(suspect, claim.id)]) }
            let isBroken = broken.contains(memory.id)
            let servedNow: Bool = switch claim.kind {
            case .truth: true
            case .cover, .deflection: !isBroken
            case .admission: isBroken
            }
            guard servedNow else { return nil }
            return Recipe(steps: [.ask(suspect, memory.topic), .pin(suspect, claim.id)])
        }
    }

    // MARK: Combinatorics

    static func combinations<T>(_ items: [T], choose k: Int) -> [[T]] {
        guard k > 0 else { return [[]] }
        guard items.count >= k else { return [] }
        var result: [[T]] = []
        for (index, item) in items.enumerated() {
            for rest in combinations(Array(items[(index + 1)...]), choose: k - 1) { result.append([item] + rest) }
        }
        return result
    }

    static func product<T>(_ lists: [[T]]) -> [[T]] {
        lists.reduce([[]]) { partial, list in partial.flatMap { prefix in list.map { prefix + [$0] } } }
    }
}
