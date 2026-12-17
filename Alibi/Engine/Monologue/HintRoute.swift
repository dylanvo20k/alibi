import Foundation

// The Sergeant's route: the cheapest remaining way from the player's notebook to a proven case, as explicit
// steps. Pure. Everything is read from `GameState` (the notebook and the replies the player received), so the
// route can never assume something the engine has not shown the player. A generalisation of the validator's
// cost fixpoint; it stands in for ENG's `SolutionPlanner` until that lands (docs/specs/SGT-sergeant.md 3.3).

/// One move on the route. Asking and presenting cost a question of that suspect's; the rest are free.
enum HintStep: Hashable, Sendable {
    /// Take an item from the scene.
    case search(EvidenceID)
    /// Ask a suspect about a subject.
    case ask(SuspectID, TopicID)
    /// Show something from the notebook to a suspect.
    case present(Proof, to: SuspectID)
    /// Pin the reply that served this claim.
    case pin(SuspectID, ClaimID)
    /// Name the culprit and cite these proofs.
    case accuse(SuspectID, cite: [Proof])

    /// The suspect whose question this step spends, if any.
    var spends: SuspectID? {
        switch self {
        case .ask(let suspect, _), .present(_, let suspect): suspect
        case .search, .pin, .accuse: nil
        }
    }
}

enum HintRoute {
    /// How many candidate proofs per proof group are tried when choosing groups.
    static let candidatesPerGroup = 4

    /// The cheapest route to `solved` from this state, ending in `.accuse`. Nil when the case is closed or no
    /// route fits the questions left.
    static func plan(caseFile: CaseFile, state: GameState) -> [HintStep]? {
        guard state.verdict == nil else { return nil }
        let recipes = Recipes(caseFile: caseFile, state: state).all()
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

        init(caseFile: CaseFile, state: GameState) {
            self.caseFile = caseFile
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
            self.heard = heard
            self.broken = broken
        }

        func all() -> [Proof: Recipe] {
            var recipes: [Proof: Recipe] = [:]
            for proof in held { recipes[proof] = Recipe() }
            for evidence in caseFile.evidence where recipes[.evidence(evidence.id)] == nil {
                recipes[.evidence(evidence.id)] = Recipe(steps: [.search(evidence.id)])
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
                        let candidates = memory.breakingProofs.compactMap { proof in
                            recipes[proof].map { $0.appending(.present(proof, to: suspect.id), .pin(suspect.id, admission)) }
                        }
                        guard let cheapest = candidates.min(by: { $0.isCheaper(than: $1) }) else { continue }
                        if let current = recipes[target], !cheapest.isCheaper(than: current) { continue }
                        recipes[target] = cheapest
                        changed = true
                    }
                }
            }
            return recipes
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
