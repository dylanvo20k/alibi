// AlibiTests/Catalog/CaseCatalogTests.swift
// Every bundled case, checked against the validator, its row of the difficulty table
// (PLAN-GAME 2.2), the authoring rules of PLAN-GAME 5.3 and its own walkthrough.
// Content comes from content/cases/*.py through scripts/build_cases.py; that script runs the same
// rules in Python while authoring, and these tests are the binding copy. Owned by workstream CASE.
import Foundation
import Testing
@testable import Alibi

// MARK: - Loading

/// The forward-looking fields of a case file (PLAN-GAME 8.2) that the engine does not decode yet.
struct CaseExtras: Decodable {
    struct Meta: Decodable {
        struct Audio: Decodable { var rooms: [String: String]; var voices: [String: String] }
        var order: Int, revision: Int, location: String, tagline: String, difficulty: Int
        var tellAllowed: Bool, parQuestions: Int, isTutorial: Bool, clockStart: Int, clockEnd: Int
        var audio: Audio
    }
    struct Place: Decodable, Hashable {
        var who: String, room: String, from: Int, to: Int
        /// Half-open minutes; a single minute is one minute long.
        var span: Range<Int> { from..<(to > from ? to : from + 1) }
    }
    struct Persona: Decodable { var temperament: String }
    struct Guard: Decodable { var opensAt: Int }
    struct MemoryExtras: Decodable { var id: String; var coverPlaces: [Place]; var truthPlaces: [Place]; var guarded: Guard? }
    struct SuspectExtras: Decodable { var id: String; var persona: Persona; var memories: [MemoryExtras] }
    struct EvidenceExtras: Decodable { var id: String; var isDecoy: Bool; var whereabouts: [Place] }
    struct FactExtras: Decodable { var id: String; var minute: Int?; var room: String?; var who: [String] }
    struct SolutionExtras: Decodable { var confession: String; var nonConfession: String }

    var meta: Meta
    var suspects: [SuspectExtras]
    var evidence: [EvidenceExtras]
    var facts: [FactExtras]
    var solution: SolutionExtras
}

struct Walkthrough: Decodable {
    struct Staging: Decodable { var evidenceRooms: [String: String]; var concealed: [String: String] }
    struct Move: Decodable {
        var move: String
        var evidence: String?
        var suspect: String?
        var text: String?
        var tone: String?
        var expect: [String]?
        var proof: Proof?
        var breaks: [String]?
        var claim: String?
        var culprit: String?
        var cite: [Proof]?
    }
    struct Expected: Decodable { var outcome: Outcome; var groups: [String]; var stars: Int }
    var caseID: String
    var staging: Staging
    var pending: [String]
    var moves: [Move]
    var expected: Expected
}

struct CatalogEntry {
    var file: CaseFile
    var extras: CaseExtras
    var walkthrough: Walkthrough

    /// Evidence as found in the diorama. Until the dioramas exist every item counts as discoverable.
    var discoverable: Set<EvidenceID> { Set(file.evidence.map(\.id)) }
    var decoys: Set<EvidenceID> { Set(extras.evidence.filter(\.isDecoy).map { EvidenceID(rawValue: $0.id) }) }
    var genuine: [Evidence] { file.evidence.filter { !decoys.contains($0.id) } }

    func isPending(_ knob: String) -> Bool { walkthrough.pending.contains(knob) }
}

enum Catalog {
    static let bundle = Bundle.main

    /// Case IDs in the app bundle, as the game lists them.
    static func ids() -> [String] { CaseRepository(bundle: bundle).availableCaseIDs() }

    static func load(_ id: String) throws -> CatalogEntry {
        let caseURL = try #require(bundle.url(forResource: id, withExtension: "json", subdirectory: "Cases")
            ?? bundle.url(forResource: id, withExtension: "json"), "no case file for \(id)")
        let walkName = "\(id)-walkthrough"
        let walkURL = try #require(bundle.url(forResource: walkName, withExtension: "json", subdirectory: "Walkthroughs")
            ?? bundle.url(forResource: walkName, withExtension: "json"), "no walkthrough for \(id)")
        let data = try Data(contentsOf: caseURL)
        return CatalogEntry(file: try CaseRepository.decode(data),
                            extras: try JSONDecoder().decode(CaseExtras.self, from: data),
                            walkthrough: try JSONDecoder().decode(Walkthrough.self, from: Data(contentsOf: walkURL)))
    }
}

// MARK: - Difficulty table (PLAN-GAME 2.2)

struct DifficultyRow {
    var suspects: Int, rooms: Int, genuine: Int, decoys: Int, redHerrings: Int
    var chainDepth: Int, deepGroups: Int?
    var questions: Int, groupsNeeded: Int, tell: Bool, tutorial: Bool, par: Int
    var guarded: Int, guardedRequired: Int, concealed: Int, freeConflicts: Int

    static let rows: [Int: DifficultyRow] = [
        1: .init(suspects: 3, rooms: 6, genuine: 5, decoys: 0, redHerrings: 1, chainDepth: 0, deepGroups: nil,
                 questions: 10, groupsNeeded: 2, tell: true, tutorial: true, par: 14,
                 guarded: 1, guardedRequired: 0, concealed: 0, freeConflicts: 2),
        2: .init(suspects: 3, rooms: 5, genuine: 6, decoys: 1, redHerrings: 1, chainDepth: 0, deepGroups: nil,
                 questions: 9, groupsNeeded: 2, tell: true, tutorial: false, par: 15,
                 guarded: 2, guardedRequired: 0, concealed: 1, freeConflicts: 2),
        3: .init(suspects: 4, rooms: 6, genuine: 7, decoys: 1, redHerrings: 2, chainDepth: 1, deepGroups: nil,
                 questions: 8, groupsNeeded: 2, tell: true, tutorial: false, par: 18,
                 guarded: 2, guardedRequired: 0, concealed: 2, freeConflicts: 1),
        4: .init(suspects: 4, rooms: 8, genuine: 8, decoys: 2, redHerrings: 2, chainDepth: 2, deepGroups: nil,
                 questions: 8, groupsNeeded: 3, tell: false, tutorial: false, par: 20,
                 guarded: 3, guardedRequired: 1, concealed: 3, freeConflicts: 1),
        5: .init(suspects: 5, rooms: 10, genuine: 9, decoys: 3, redHerrings: 3, chainDepth: 2, deepGroups: 2,
                 questions: 7, groupsNeeded: 3, tell: false, tutorial: false, par: 24,
                 guarded: 4, guardedRequired: 2, concealed: 4, freeConflicts: 0),
    ]
}

// MARK: - Measurements

/// Mirrors of the validator's cost fixpoint plus the measures the difficulty table names.
/// Presentations count as questions, as in `CaseValidator`.
struct CaseMetrics {
    let file: CaseFile
    let extras: CaseExtras

    /// Cheapest moves per suspect for every reachable proof; `unopenable` memories never open.
    func costs(unopenable: Set<MemoryID> = []) -> [Proof: [SuspectID: Int]] {
        var costs: [Proof: [SuspectID: Int]] = [:]
        for item in file.evidence { costs[.evidence(item.id)] = [:] }
        for suspect in file.suspects {
            for memory in suspect.memories {
                costs[.claim(memory.claim(of: suspect.id, disclosed: false).id)] = [suspect.id: 1]
            }
        }
        func total(_ cost: [SuspectID: Int]) -> Int { cost.values.reduce(0, +) }
        var changed = true
        while changed {
            changed = false
            for suspect in file.suspects {
                for memory in suspect.memories where memory.isDisclosable && !unopenable.contains(memory.id) {
                    guard let best = memory.breakingProofs.compactMap({ costs[$0] }).min(by: { total($0) < total($1) })
                    else { continue }
                    var candidate = best
                    candidate[suspect.id, default: 0] += 1
                    let target = Proof.claim(ClaimID(memory: memory.id, kind: .admission))
                    if let current = costs[target], total(current) <= total(candidate) { continue }
                    costs[target] = candidate
                    changed = true
                }
            }
        }
        return costs
    }

    /// Chain depth: evidence and first-heard claims are 0; an admission is 0 when anything but an
    /// admission breaks it, else one more than the breaking admission.
    func depths() -> [Proof: Int] {
        var depth: [Proof: Int] = [:]
        for item in file.evidence { depth[.evidence(item.id)] = 0 }
        for suspect in file.suspects {
            for memory in suspect.memories { depth[.claim(memory.claim(of: suspect.id, disclosed: false).id)] = 0 }
        }
        var changed = true
        while changed {
            changed = false
            for memory in file.suspects.flatMap(\.memories) where memory.isDisclosable {
                let options = memory.breakingProofs.compactMap { proof -> Int? in
                    guard let d = depth[proof] else { return nil }
                    if case .claim(let id) = proof, id.kind == .admission { return d + 1 }
                    return 0
                }
                guard let best = options.min() else { continue }
                let target = Proof.claim(ClaimID(memory: memory.id, kind: .admission))
                if let current = depth[target], current <= best { continue }
                depth[target] = best
                changed = true
            }
        }
        return depth
    }

    private var groupsNeeded: Int { file.solution.groupsNeededToSolve }

    private func combinations(_ kinds: [ProofGroup.Kind]) -> [[ProofGroup.Kind]] {
        func choose(_ items: ArraySlice<ProofGroup.Kind>, _ k: Int) -> [[ProofGroup.Kind]] {
            guard k > 0 else { return [[]] }
            guard let first = items.first, items.count >= k else { return [] }
            return choose(items.dropFirst(), k - 1).map { [first] + $0 } + choose(items.dropFirst(), k)
        }
        return choose(ArraySlice(kinds), groupsNeeded)
    }

    func solvable(unopenable: Set<MemoryID> = []) -> Bool {
        let costs = costs(unopenable: unopenable)
        let reachable = file.solution.requiredProof.filter { $0.anyOf.contains { costs[$0] != nil } }
        return reachable.count >= groupsNeeded
    }

    /// Fewest moves that satisfy the needed number of groups (each group by its cheapest proof).
    var cheapestSolution: Int? {
        let costs = costs()
        var groupCost: [ProofGroup.Kind: [SuspectID: Int]] = [:]
        for group in file.solution.requiredProof {
            if let best = group.anyOf.compactMap({ costs[$0] }).min(by: { $0.values.reduce(0, +) < $1.values.reduce(0, +) }) {
                groupCost[group.id] = best
            }
        }
        return combinations(Array(groupCost.keys)).map { combo in
            combo.reduce(0) { $0 + groupCost[$1]!.values.reduce(0, +) }
        }.min()
    }

    /// The chain depth the easiest solution is forced through, and how many needed groups sit at it.
    var requiredChain: (depth: Int, groups: Int)? {
        let depth = depths()
        var groupDepth: [ProofGroup.Kind: Int] = [:]
        for group in file.solution.requiredProof {
            if let d = group.anyOf.compactMap({ depth[$0] }).min() { groupDepth[group.id] = d }
        }
        return combinations(Array(groupDepth.keys)).map { combo -> (Int, Int) in
            let d = combo.map { groupDepth[$0]! }.max() ?? 0
            return (d, combo.filter { groupDepth[$0] == d }.count)
        }.min { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
    }

    var redHerrings: Int {
        file.suspects.filter { suspect in
            suspect.id != file.solution.culprit
                && suspect.memories.contains { if case .lie = $0.policy { true } else { false } }
        }.count
    }

    var guardedMemories: [MemoryID] {
        extras.suspects.flatMap(\.memories).filter { $0.guarded != nil }.map { MemoryID(rawValue: $0.id) }
    }

    /// Guarded memories without which the case cannot be solved.
    var requiredGuarded: [MemoryID] { guardedMemories.filter { !solvable(unopenable: [$0]) } }

    /// Whereabouts the player can collect without breaking anyone: items, and claims as first heard.
    var freeSources: [(String, [CaseExtras.Place])] {
        var sources: [(String, [CaseExtras.Place])] = extras.evidence.filter { !$0.whereabouts.isEmpty }
            .map { ("evidence \($0.id)", $0.whereabouts) }
        sources += extras.suspects.flatMap(\.memories).filter { !$0.coverPlaces.isEmpty }
            .map { ($0.id, $0.coverPlaces) }
        return sources
    }

    /// Pairs of free sources that put one person in two rooms at once (the Evening Clock's
    /// conflicts that need no admission).
    var freeConflicts: [String] {
        let sources = freeSources
        var found: [String] = []
        for i in sources.indices {
            for j in sources.indices where j > i {
                let clash = sources[i].1.contains { a in
                    sources[j].1.contains { b in a.who == b.who && a.room != b.room && a.span.overlaps(b.span) }
                }
                if clash { found.append("\(sources[i].0) / \(sources[j].0)") }
            }
        }
        return found
    }

    /// Every place the truth puts someone: facts, genuine items, and each memory's truth.
    var truthPlaces: [(String, CaseExtras.Place)] {
        var places: [(String, CaseExtras.Place)] = []
        for fact in extras.facts {
            guard let room = fact.room, let minute = fact.minute else { continue }
            places += fact.who.map { ("fact \(fact.id)", .init(who: $0, room: room, from: minute, to: minute)) }
        }
        for item in extras.evidence where !item.isDecoy { places += item.whereabouts.map { ("evidence \(item.id)", $0) } }
        for memory in extras.suspects.flatMap(\.memories) { places += memory.truthPlaces.map { (memory.id, $0) } }
        return places
    }
}

// MARK: - Tests

@MainActor
struct CaseCatalogTests {
    /// Campaign order, as PLAN-GAME section 3 names the cases.
    static let campaign = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart"]

    @Test func catalogIsTheCampaignInOrder() throws {
        let ids = Catalog.ids()
        let present = Self.campaign.filter(ids.contains)
        #expect(Set(ids) == Set(present), "a bundled case is not in the campaign: \(ids)")
        #expect(present == Array(Self.campaign.prefix(present.count)), "the campaign has a gap: \(present)")
        for (index, id) in present.enumerated() {
            let entry = try Catalog.load(id)
            #expect(entry.extras.meta.order == index + 1, "\(id) has order \(entry.extras.meta.order)")
            #expect(entry.walkthrough.caseID == id)
            #expect(entry.extras.meta.isTutorial == (index == 0))
        }
    }

    @Test(arguments: Catalog.ids())
    func validatesWithEveryItemDiscoverable(_ id: String) throws {
        let entry = try Catalog.load(id)
        let errors = CaseValidator().validate(entry.file, discoverable: entry.discoverable)
        #expect(errors.isEmpty, "\(id): \(errors)")
        #expect(entry.file.evidence.allSatisfy { !$0.availableAtStart }, "\(id): items are found in the scene, not given")
    }

    @Test(arguments: Catalog.ids())
    func matchesItsDifficultyRow(_ id: String) throws {
        let entry = try Catalog.load(id)
        let meta = entry.extras.meta
        let row = try #require(DifficultyRow.rows[meta.order], "no row for order \(meta.order)")
        let metrics = CaseMetrics(file: entry.file, extras: entry.extras)
        func check<T: Equatable>(_ knob: String, _ got: T, _ want: T) {
            guard !entry.isPending("row:\(knob)") else { return }
            #expect(got == want, "\(id): \(knob) is \(got), row says \(want)")
        }
        check("difficulty", meta.difficulty, meta.order)
        check("suspects", entry.file.suspects.count, row.suspects)
        check("rooms", meta.audio.rooms.count, row.rooms)
        check("genuine", entry.genuine.count, row.genuine)
        check("decoys", entry.decoys.count, row.decoys)
        check("redHerrings", metrics.redHerrings, row.redHerrings)
        let chain = try #require(metrics.requiredChain, "\(id) cannot be solved")
        check("chainDepth", chain.depth, row.chainDepth)
        if let deep = row.deepGroups { check("deepGroups", chain.groups, deep) }
        check("questions", entry.file.questionsPerSuspect, row.questions)
        check("groupsNeeded", entry.file.solution.groupsNeededToSolve, row.groupsNeeded)
        check("tell", meta.tellAllowed, row.tell)
        check("tutorial", meta.isTutorial, row.tutorial)
        check("par", meta.parQuestions, row.par)
        check("guarded", metrics.guardedMemories.count, row.guarded)
        check("guardedRequired", metrics.requiredGuarded.count, row.guardedRequired)
        check("concealed", entry.walkthrough.staging.concealed.count, row.concealed)
        check("freeConflicts", metrics.freeConflicts.count, row.freeConflicts)
    }

    @Test(arguments: Catalog.ids())
    func parSitsBetweenTheCheapestSolutionAndTheCap(_ id: String) throws {
        let entry = try Catalog.load(id)
        let cheapest = try #require(CaseMetrics(file: entry.file, extras: entry.extras).cheapestSolution)
        let par = entry.extras.meta.parQuestions
        #expect(Double(par) >= 1.25 * Double(cheapest), "\(id): par \(par), cheapest \(cheapest)")
        #expect(par <= entry.file.questionsPerSuspect * entry.file.suspects.count)
    }

    @Test(arguments: Catalog.ids())
    func everyItemEarnsItsPlace(_ id: String) throws {
        let entry = try Catalog.load(id)
        var used = Set<Proof>()
        for memory in entry.file.suspects.flatMap(\.memories) { used.formUnion(memory.breakingProofs) }
        for group in entry.file.solution.requiredProof { used.formUnion(group.anyOf) }
        for item in entry.file.evidence {
            if entry.decoys.contains(item.id) {
                #expect(!used.contains(.evidence(item.id)), "\(id): decoy \(item.id.rawValue) is a proof")
            } else if !entry.isPending("unused:\(item.id.rawValue)") {
                #expect(used.contains(.evidence(item.id)), "\(id): \(item.id.rawValue) is never a proof")
            }
        }
        #expect(Set(entry.walkthrough.staging.evidenceRooms.keys) == Set(entry.file.evidence.map(\.id.rawValue)))
        let rooms = Set(entry.extras.meta.audio.rooms.keys)
        #expect(entry.walkthrough.staging.evidenceRooms.values.allSatisfy(rooms.contains))
    }

    @Test(arguments: Catalog.ids())
    func everyInnocentHasSomethingToHide(_ id: String) throws {
        let file = try Catalog.load(id).file
        for suspect in file.suspects where suspect.id != file.solution.culprit {
            let hides = suspect.memories.contains { $0.isDisclosable }
            #expect(hides, "\(id): \(suspect.id.rawValue) hides nothing")
        }
    }

    @Test(arguments: Catalog.ids())
    func newFieldsAreComplete(_ id: String) throws {
        let entry = try Catalog.load(id)
        let extras = entry.extras
        let suspects = Set(entry.file.suspects.map(\.id.rawValue))
        let rooms = Set(extras.meta.audio.rooms.keys)
        #expect(Set(extras.meta.audio.voices.keys) == suspects)
        #expect(Set(extras.meta.audio.voices.values).count == suspects.count, "\(id): two suspects share a voice")
        #expect(extras.meta.audio.rooms.values.allSatisfy { CaseAudioTags.rooms.contains($0) })
        #expect(extras.meta.audio.voices.values.allSatisfy { CaseAudioTags.voices.contains($0) })
        #expect(extras.meta.tagline.count <= 60)
        #expect(extras.meta.clockStart < extras.meta.clockEnd)
        let span = extras.meta.clockEnd - extras.meta.clockStart
        for suspect in extras.suspects {
            #expect(["opensToWarmth", "yieldsToPressure", "steady"].contains(suspect.persona.temperament))
        }
        var places = extras.evidence.flatMap(\.whereabouts)
        for memory in extras.suspects.flatMap(\.memories) {
            places += memory.coverPlaces + memory.truthPlaces
            if let guarded = memory.guarded { #expect((1...4).contains(guarded.opensAt), "\(id): \(memory.id)") }
        }
        for place in places {
            #expect(suspects.contains(place.who) && rooms.contains(place.room), "\(id): bad whereabouts \(place)")
            #expect(0 <= place.from && place.from <= place.to && place.to <= span, "\(id): \(place) is off the clock")
        }
        for item in extras.evidence where item.isDecoy { #expect(item.whereabouts.isEmpty) }
        for text in [extras.solution.confession, extras.solution.nonConfession] {
            #expect(!text.isEmpty)
            #expect(text.split(whereSeparator: \.isWhitespace).count <= 60, "\(id): confession over 60 words")
            for word in CaseVocabulary.bannedWords { #expect(!CaseVocabulary.mentions(text, word), "\(id): '\(word)'") }
        }
    }

    @Test(arguments: Catalog.ids())
    func truthNeverPutsOnePersonInTwoRooms(_ id: String) throws {
        let entry = try Catalog.load(id)
        let places = CaseMetrics(file: entry.file, extras: entry.extras).truthPlaces
        for i in places.indices {
            for j in places.indices where j > i {
                let (a, b) = (places[i].1, places[j].1)
                #expect(!(a.who == b.who && a.room != b.room && a.span.overlaps(b.span)),
                        "\(id): \(places[i].0) and \(places[j].0) put \(a.who) in two rooms")
            }
        }
    }

    @Test(arguments: Catalog.ids())
    func instructionsHoldNoSecrets(_ id: String) throws {
        let file = try Catalog.load(id).file
        SuspectPromptBuilderTests.assertNoSecrets(in: file)
        for suspect in file.suspects {
            let length = SuspectPromptBuilder(suspect: suspect, caseFile: file).instructions().count
            #expect(length < 2000, "\(id): \(suspect.id.rawValue) instructions are \(length) characters")
        }
    }

    @Test(arguments: Catalog.ids())
    func walkthroughReachesItsExpectedResult(_ id: String) async throws {
        let entry = try Catalog.load(id)
        let player = WalkthroughPlayer(entry)
        let result = try await player.play()
        let expected = entry.walkthrough.expected
        #expect(result.outcome == expected.outcome, "\(id): \(result.outcome)")
        #expect(result.groups == expected.groups.sorted(), "\(id): \(result.groups)")
        #expect(result.stars == expected.stars, "\(id): \(result.stars) stars with \(result.questions) questions")
        for (suspect, used) in result.perSuspect {
            #expect(used <= entry.file.questionsPerSuspect, "\(id): \(used) questions with \(suspect.rawValue)")
        }
    }
}

enum CaseAudioTags {
    static let rooms: Set<String> = ["hall", "study", "service", "machinery", "stage", "glass", "vault", "carriage", "outdoors"]
    static let voices: Set<String> = ["cello", "clarinet", "vibraphone", "oboe", "horn", "harp", "viola", "bassoon"]
}

// MARK: - Walkthrough driver

/// Plays a walkthrough through the real engine and the scripted interrogators, as the shell would.
@MainActor
final class WalkthroughPlayer {
    struct Result {
        var outcome: Outcome
        var groups: [String]
        var stars: Int
        var questions: Int
        var perSuspect: [SuspectID: Int]
    }

    private let entry: CatalogEntry
    private var state: GameState
    private var interrogators: [SuspectID: any Interrogating] = [:]
    private var lastReplies: [(messageID: UUID, claims: [ClaimID])] = []

    init(_ entry: CatalogEntry) {
        self.entry = entry
        state = GameState(caseFile: entry.file)
        let provider = ScriptedAIProvider(reason: .forced, wordDelay: .zero)
        for suspect in entry.file.suspects {
            let mind = SuspectMind(suspect: suspect, caseFile: entry.file)
            interrogators[suspect.id] = provider.makeInterrogator(for: suspect, mind: mind, in: entry.file)
        }
    }

    func play() async throws -> Result {
        let file = entry.file
        for (index, move) in entry.walkthrough.moves.enumerated() {
            let label = "\(file.id) move \(index + 1) (\(move.move))"
            switch move.move {
            case "take":
                let id = EvidenceID(rawValue: try #require(move.evidence))
                #expect(file.evidence.contains { $0.id == id }, "\(label): unknown item")
                _ = state.collect(id)
            case "ask":
                let suspect = SuspectID(rawValue: try #require(move.suspect))
                let reply = try await send(.question(try #require(move.text)), to: suspect)
                for claim in move.expect ?? [] {
                    #expect(reply.claims.contains(ClaimID(rawValue: claim)), "\(label): \(claim) not served; got \(reply.claims.map(\.rawValue))")
                }
            case "present", "confront":
                let suspect = SuspectID(rawValue: try #require(move.suspect))
                let proof = try #require(move.proof)
                switch proof {
                case .evidence(let id): #expect(state.hasCollected(id), "\(label): \(id.rawValue) not taken")
                case .claim(let id): #expect(pinnedEntry(holding: id) != nil, "\(label): \(id.rawValue) not pinned")
                }
                let reply = try await send(.present(proof, title: "Exhibit", comment: nil), to: suspect)
                #expect(Set(reply.brokeMemories.map(\.rawValue)) == Set(move.breaks ?? []),
                        "\(label): broke \(reply.brokeMemories.map(\.rawValue))")
            case "pin":
                let claim = ClaimID(rawValue: try #require(move.claim))
                let reply = try #require(lastReplies.last { $0.claims.contains(claim) }, "\(label): \(claim.rawValue) never served")
                let pinned = state.pin(messageID: reply.messageID)
                #expect(pinned != nil, "\(label): not pinnable")
            case "accuse":
                return try accuse(move, label: label)
            default:
                Issue.record("\(label): unknown move")
            }
        }
        Issue.record("\(file.id): walkthrough has no accusation")
        throw CancellationError()
    }

    private func send(_ move: PlayerMove, to suspect: SuspectID) async throws -> SuspectReply {
        #expect(state.canAsk(suspect), "\(entry.file.id): out of questions for \(suspect.rawValue)")
        let interrogator = try #require(interrogators[suspect])
        _ = state.recordPlayerMove(move, to: suspect)
        var final: SuspectReply?
        for try await event in interrogator.ask(move) {
            if case .final(let reply) = event { final = reply }
        }
        let reply = try #require(final)
        state.recordReply(reply, from: suspect)
        let messageID = try #require(state.transcripts[suspect]?.last?.id)
        lastReplies.append((messageID, reply.claims))
        return reply
    }

    private func pinnedEntry(holding claim: ClaimID) -> NotebookEntry? {
        state.notebook.last { entry in
            if case .statement(let statement) = entry.content { statement.claims.contains(claim) } else { false }
        }
    }

    private func accuse(_ move: Walkthrough.Move, label: String) throws -> Result {
        let file = entry.file
        var cited: [NotebookEntry] = []
        for proof in try #require(move.cite) {
            switch proof {
            case .evidence(let id):
                let found = state.notebook.first { $0.content == .evidence(id) }
                cited.append(try #require(found, "\(label): cites \(id.rawValue), never taken"))
            case .claim(let id):
                cited.append(try #require(pinnedEntry(holding: id), "\(label): cites \(id.rawValue), never pinned"))
            }
        }
        let accusation = Accusation(culprit: SuspectID(rawValue: try #require(move.culprit)), cited: cited, theory: "")
        let rules = VerdictRules(caseFile: file).evaluate(accusation)
        var perSuspect: [SuspectID: Int] = [:]
        for suspect in file.suspects {
            perSuspect[suspect.id] = file.questionsPerSuspect - (state.questionsLeft[suspect.id] ?? 0)
        }
        let questions = perSuspect.values.reduce(0, +)
        let allFound = entry.genuine.allSatisfy { state.hasCollected($0.id) }
        // PLAN-GAME 1.3, for a run that never reopens and takes no answer hints.
        let stars: Int = switch rules.outcome {
        case .wrongCulprit: 0
        case .rightCulpritWeakCase: 1
        case .solved:
            rules.satisfied.count == file.solution.requiredProof.count
                && questions <= entry.extras.meta.parQuestions && allFound ? 3 : 2
        }
        return Result(outcome: rules.outcome, groups: rules.satisfied.map(\.rawValue).sorted(), stars: stars,
                      questions: questions, perSuspect: perSuspect)
    }
}
