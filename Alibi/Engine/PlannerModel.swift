// Engine/PlannerModel.swift
// The cheapest-cost and chain-depth fixpoints over a case's proofs, shared by `SolutionPlanner` (to choose
// routes) and `CaseValidator` (reachability, required guarded memories, chain depth). Rapport-aware (SF1).
import Foundation

/// Questions per suspect. Presentations count as questions.
struct QuestionCost: Sendable, Hashable {
    private(set) var perSuspect: [SuspectID: Int] = [:]

    var total: Int { perSuspect.values.reduce(0, +) }

    func adding(_ suspect: SuspectID, _ count: Int = 1) -> QuestionCost {
        guard count > 0 else { return self }
        var copy = self
        copy.perSuspect[suspect, default: 0] += count
        return copy
    }

    func merged(_ other: QuestionCost) -> QuestionCost {
        QuestionCost(perSuspect: perSuspect.merging(other.perSuspect, uniquingKeysWith: +))
    }
}

/// Where a plan starts: what the player holds and what each suspect has given up so far.
struct PlannerStart: Sendable {
    var collected: Set<EvidenceID> = []
    /// Evidence that can still be found (in the scene, or listed by the caller).
    var findable: Set<EvidenceID> = []
    var pinned: Set<ClaimID> = []
    /// Claims in a pinnable reply that has not been pinned: one pin away.
    var servedUnpinned: Set<ClaimID> = []
    var disclosed: [SuspectID: Set<MemoryID>] = [:]
    var rapport: [SuspectID: Int] = [:]
    var shown: [SuspectID: Set<Proof>] = [:]

    /// A fresh game in which every item in `findable` can be picked up.
    static func fresh(caseFile: CaseFile, findable: Set<EvidenceID>) -> PlannerStart {
        PlannerStart(collected: Set(caseFile.evidence.filter(\.availableAtStart).map(\.id)), findable: findable)
    }

    /// A game in progress.
    init(caseFile: CaseFile, state: GameState, minds: [SuspectID: MindSnapshot], findable: Set<EvidenceID>) {
        self.findable = findable
        for entry in state.notebook {
            switch entry.content {
            case .evidence(let id): collected.insert(id)
            case .statement(let statement): pinned.formUnion(statement.claims)
            case .contradiction: break
            }
        }
        for messages in state.transcripts.values {
            for case let reply? in messages.map(\.reply) where reply.isPinnable {
                servedUnpinned.formUnion(reply.claims.filter { !pinned.contains($0) })
            }
        }
        for suspect in caseFile.suspects {
            let mind = minds[suspect.id] ?? MindSnapshot()
            disclosed[suspect.id] = Set(mind.disclosed)
            rapport[suspect.id] = Rapport.clamp(mind.rapport)
            shown[suspect.id] = Set(mind.shown)
        }
    }

    init(collected: Set<EvidenceID> = [], findable: Set<EvidenceID> = []) {
        self.collected = collected
        self.findable = findable
    }
}

struct PlannerModel: Sendable {
    let caseFile: CaseFile
    /// Memory ID to its owner and the memory.
    let owners: [MemoryID: (suspect: Suspect, memory: Memory)]

    init(caseFile: CaseFile) {
        self.caseFile = caseFile
        var owners: [MemoryID: (suspect: Suspect, memory: Memory)] = [:]
        for suspect in caseFile.suspects {
            for memory in suspect.memories where owners[memory.id] == nil { owners[memory.id] = (suspect, memory) }
        }
        self.owners = owners
    }

    // MARK: Cost

    /// Cheapest questions for every reachable proof from `start`, as an additive fixpoint (shared moves are
    /// counted once per use; the planner's simulation counts them once). `unopenable` memories never open.
    func costs(from start: PlannerStart, unopenable: Set<MemoryID> = []) -> [Proof: QuestionCost] {
        var costs: [Proof: QuestionCost] = [:]
        for item in caseFile.evidence where start.collected.contains(item.id) || start.findable.contains(item.id) {
            costs[.evidence(item.id)] = QuestionCost()
        }
        for claim in start.pinned.union(start.servedUnpinned) { costs[.claim(claim)] = QuestionCost() }
        for suspect in caseFile.suspects {
            let disclosed = start.disclosed[suspect.id] ?? []
            for memory in suspect.memories {
                let current = memory.claim(of: suspect.id, disclosed: disclosed.contains(memory.id))
                if costs[.claim(current.id)] == nil { costs[.claim(current.id)] = QuestionCost().adding(suspect.id) }
            }
        }
        var changed = true
        while changed {
            changed = false
            for suspect in caseFile.suspects {
                for memory in suspect.memories where memory.isDisclosable && !unopenable.contains(memory.id) {
                    let target = Proof.claim(ClaimID(memory: memory.id, kind: .admission))
                    guard let candidate = openingCost(of: memory, suspect: suspect, from: start, costs: costs,
                                                      unopenable: unopenable) else { continue }
                    if let current = costs[target], current.total <= candidate.total { continue }
                    costs[target] = candidate
                    changed = true
                }
            }
        }
        return costs
    }

    /// Questions to get `memory`'s admission said, given the proof costs found so far. Nil when not yet
    /// reachable.
    private func openingCost(of memory: Memory, suspect: Suspect, from start: PlannerStart,
                             costs: [Proof: QuestionCost], unopenable: Set<MemoryID>) -> QuestionCost? {
        let proofs = memory.breakingProofs
        guard let opensAt = memory.opensAt else {
            // One presentation of the cheapest breaking proof.
            return cheapest(proofs, in: costs)?.adding(suspect.id)
        }
        let disclosed = start.disclosed[suspect.id] ?? []
        var cost = QuestionCost()
        var rapport = start.rapport[suspect.id] ?? 0
        if suspect.persona.temperament == .steady, disclosed.isEmpty {
            // A steady suspect warms only after a story broke: break the cheapest one first.
            let breaks = suspect.memories.filter { $0.id != memory.id && $0.opensAt == nil && $0.isDisclosable
                && !unopenable.contains($0.id) }
                .map { Proof.claim(ClaimID(memory: $0.id, kind: .admission)) }
            guard let first = cheapest(breaks, in: costs) else { return nil }
            cost = first
            rapport = 0
        }
        // The opening move is one of the favoured-approach moves.
        let moves = max(1, opensAt - rapport)
        let shown = start.shown[suspect.id] ?? []
        if proofs.isEmpty || proofs.contains(where: shown.contains) {
            return cost.adding(suspect.id, moves)
        }
        guard let proof = cheapest(proofs, in: costs) else { return nil }
        return cost.merged(proof).adding(suspect.id, moves)
    }

    private func cheapest(_ proofs: [Proof], in costs: [Proof: QuestionCost]) -> QuestionCost? {
        proofs.compactMap { costs[$0] }.min { $0.total < $1.total }
    }

    // MARK: Chain depth

    /// Chain depth of every reachable proof over a fresh case with everything findable: evidence and
    /// first-heard claims are 0; an admission is 0 when anything but an admission opens it, else one more than
    /// the opening admission. Rapport alone opens at 0 (a steady suspect's guarded memory at its first break).
    func depths(unopenable: Set<MemoryID> = []) -> [Proof: Int] {
        var depth: [Proof: Int] = [:]
        for item in caseFile.evidence { depth[.evidence(item.id)] = 0 }
        for suspect in caseFile.suspects {
            for memory in suspect.memories { depth[.claim(memory.claim(of: suspect.id, disclosed: false).id)] = 0 }
        }
        var changed = true
        while changed {
            changed = false
            for suspect in caseFile.suspects {
                for memory in suspect.memories where memory.isDisclosable && !unopenable.contains(memory.id) {
                    var options = memory.breakingProofs.compactMap { proof -> Int? in
                        guard let d = depth[proof] else { return nil }
                        if case .claim(let id) = proof, id.kind == .admission { return d + 1 }
                        return 0
                    }
                    if memory.opensAt != nil, memory.breakingProofs.isEmpty {
                        if suspect.persona.temperament == .steady {
                            options += suspect.memories
                                .filter { $0.id != memory.id && $0.opensAt == nil && $0.isDisclosable }
                                .compactMap { depth[.claim(ClaimID(memory: $0.id, kind: .admission))] }
                        } else {
                            options.append(0)
                        }
                    }
                    guard let best = options.min() else { continue }
                    let target = Proof.claim(ClaimID(memory: memory.id, kind: .admission))
                    if let current = depth[target], current <= best { continue }
                    depth[target] = best
                    changed = true
                }
            }
        }
        return depth
    }

    // MARK: Groups

    /// Every way to pick `groupsNeededToSolve` of the solution's groups, in group order.
    func groupCombinations() -> [[ProofGroup]] {
        let groups = caseFile.solution.requiredProof
        let needed = caseFile.solution.groupsNeededToSolve
        func choose(_ items: ArraySlice<ProofGroup>, _ k: Int) -> [[ProofGroup]] {
            guard k > 0 else { return [[]] }
            guard let first = items.first, items.count >= k else { return [] }
            return choose(items.dropFirst(), k - 1).map { [first] + $0 } + choose(items.dropFirst(), k)
        }
        guard needed > 0, needed <= groups.count else { return [] }
        return choose(ArraySlice(groups), needed)
    }

    /// The chain depth the easiest solution is forced through, and how many of its groups sit at that depth.
    func chainProfile(unopenable: Set<MemoryID> = []) -> (depth: Int, deepGroups: Int)? {
        let depth = depths(unopenable: unopenable)
        var groupDepth: [ProofGroup.Kind: Int] = [:]
        for group in caseFile.solution.requiredProof {
            if let d = group.anyOf.compactMap({ depth[$0] }).min() { groupDepth[group.id] = d }
        }
        return groupCombinations().compactMap { combo -> (Int, Int)? in
            let depths = combo.compactMap { groupDepth[$0.id] }
            guard depths.count == combo.count, let d = depths.max() else { return nil }
            return (d, depths.filter { $0 == d }.count)
        }.min { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
    }

    /// True when enough groups stay reachable with `unopenable` memories closed for good.
    func isSolvable(from start: PlannerStart, unopenable: Set<MemoryID> = []) -> Bool {
        let costs = costs(from: start, unopenable: unopenable)
        let reachable = caseFile.solution.requiredProof.filter { $0.anyOf.contains { costs[$0] != nil } }
        return reachable.count >= caseFile.solution.groupsNeededToSolve && caseFile.solution.groupsNeededToSolve > 0
    }
}
