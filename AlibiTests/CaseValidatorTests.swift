import Foundation
import Testing
@testable import Alibi

/// Shared fixtures for the engine tests (workstream A).
enum EngineFixtures {
    /// The shipped case: from the app bundle when hosted, else from the source tree.
    /// The shipped case with every evidence item treated as in hand from the start. In the
    /// 3D game evidence is found in the scene; engine tests model "everything found".
    static func halley(filePath: String = #filePath) throws -> CaseFile {
        var c = try shippedHalley(filePath: filePath)
        for i in c.evidence.indices { c.evidence[i].availableAtStart = true }
        return c
    }

    /// The case exactly as shipped (no evidence available at start).
    static func shippedHalley(filePath: String = #filePath) throws -> CaseFile {
        if let file = try? CaseRepository().loadCase(id: "halley-lens") { return file }
        let url = URL(fileURLWithPath: filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Alibi/Resources/Cases/halley-lens.json")
        return try CaseRepository.decode(Data(contentsOf: url))
    }

    static func suspect(_ caseFile: CaseFile, _ id: String) -> Suspect {
        caseFile.suspects.first { $0.id.rawValue == id }!
    }

    static func ev(_ id: String) -> Proof { .evidence(EvidenceID(rawValue: id)) }
    static func cl(_ id: String) -> Proof { .claim(ClaimID(rawValue: id)) }
    static func cid(_ id: String) -> ClaimID { ClaimID(rawValue: id) }

    static func statementEntry(_ suspect: String, _ claims: [String], text: String = "said") -> NotebookEntry {
        NotebookEntry(id: UUID(), content: .statement(
            Statement(id: UUID(), suspect: SuspectID(rawValue: suspect), text: text, claims: claims.map(cid))))
    }

    static func evidenceEntry(_ id: String) -> NotebookEntry {
        NotebookEntry(id: UUID(), content: .evidence(EvidenceID(rawValue: id)))
    }

    static func reply(_ text: String = "Reply.", claims: [String] = [], counts: Bool = true,
                      pinnable: Bool = true) -> SuspectReply {
        SuspectReply(text: text, claims: claims.map(cid), brokeMemories: [], origin: .scripted,
                     countsAgainstLimit: counts, isPinnable: pinnable)
    }

    static func mutate(_ caseFile: CaseFile, _ change: (inout CaseFile) -> Void) -> CaseFile {
        var copy = caseFile
        change(&copy)
        return copy
    }

    static func updateMemory(_ caseFile: inout CaseFile, _ memoryID: String, _ change: (inout Memory) -> Void) {
        for s in caseFile.suspects.indices {
            for m in caseFile.suspects[s].memories.indices where caseFile.suspects[s].memories[m].id.rawValue == memoryID {
                change(&caseFile.suspects[s].memories[m])
            }
        }
    }
}

@Suite struct CaseValidatorTests {
    let validator = CaseValidator()

    @Test func shippedCaseIsValid() throws {
        let errors = validator.validate(try EngineFixtures.halley())
        #expect(errors == [])
    }

    @Test func shippedCaseIsValidWhenAllEvidenceIsDiscoverable() throws {
        let c = try EngineFixtures.shippedHalley()
        #expect(c.evidence.allSatisfy { !$0.availableAtStart })
        #expect(validator.validate(c, discoverable: Set(c.evidence.map(\.id))) == [])
    }

    @Test func undiscoverableEvidenceMakesShippedCaseUnsolvable() throws {
        let c = try EngineFixtures.shippedHalley()
        #expect(!validator.validate(c).isEmpty)
        // The sale memo alone leaves Park's key story closed for good.
        #expect(!validator.validate(c, discoverable: [EvidenceID(rawValue: "sale-memo")]).isEmpty)
    }

    @Test func shippedCaseShape() throws {
        let c = try EngineFixtures.halley()
        #expect(c.id == "halley-lens")
        #expect(c.suspects.count == 3)
        #expect(c.evidence.count == 5)
        #expect(c.evidence.allSatisfy { $0.availableAtStart })
        #expect(c.questionsPerSuspect == 10)
        #expect(c.solution.groupsNeededToSolve == 2)
        #expect(c.solution.culprit == SuspectID(rawValue: "vance"))
        for suspect in c.suspects { #expect((6...9).contains(suspect.memories.count)) }
    }

    @Test func claimTextsAreShortFirstPersonSpeech() throws {
        let c = try EngineFixtures.halley()
        for claim in c.allClaims {
            let sentences = claim.text.split(whereSeparator: { ".?!".contains($0) })
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            #expect((1...3).contains(sentences.count), "\(claim.id.rawValue)")
            #expect(claim.text.count <= 300, "\(claim.id.rawValue)")
        }
    }

    @Test func duplicateMemoryIDIsReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.suspects[1].memories.append(c.suspects[0].memories[0])
        }
        #expect(validator.validate(c).contains { $0.contains("Duplicate memory id") })
    }

    @Test func duplicateTopicAndEvidenceIDsAreReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.topics.append(c.topics[0])
            c.evidence.append(c.evidence[0])
        }
        let errors = validator.validate(c)
        #expect(errors.contains { $0.contains("Duplicate topic id") })
        #expect(errors.contains { $0.contains("Duplicate evidence id") })
    }

    @Test func unknownProofIsReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            EngineFixtures.updateMemory(&c, "park-keys") { m in
                m.policy = .withhold(deflection: "No.", admission: "Yes.", unlockedBy: [EngineFixtures.ev("nope")])
            }
            c.solution.requiredProof[0].anyOf.append(EngineFixtures.cl("ghost/truth"))
        }
        let errors = validator.validate(c)
        #expect(errors.contains { $0.contains("unknown evidence 'nope'") })
        #expect(errors.contains { $0.contains("unknown claim 'ghost/truth'") })
    }

    @Test func unknownTopicAndFactAreReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.suspects[0].memories[0].topic = TopicID(rawValue: "weather")
            c.suspects[0].memories[0].about = FactID(rawValue: "f-none")
            c.facts[0].topics = [TopicID(rawValue: "weather")]
        }
        let errors = validator.validate(c)
        #expect(errors.contains { $0.contains("unknown topic 'weather'") })
        #expect(errors.contains { $0.contains("unknown fact 'f-none'") })
    }

    @Test func topicKeywordRules() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.topics[0].keywords = []
            c.topics[1].keywords.append("Toast")
        }
        let errors = validator.validate(c)
        #expect(errors.contains { $0.contains("has no keywords") })
        #expect(errors.contains { $0.contains("'Toast'") })
    }

    @Test func missingFallbackLinesAreReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.suspects[2].fallbackLines.dontKnow = ""
            c.suspects[2].persona.openers = []
        }
        let errors = validator.validate(c)
        #expect(errors.contains { $0.contains("no dontKnow line") })
        #expect(errors.contains { $0.contains("no openers") })
    }

    @Test func unbreakableMemoryIsReported() throws {
        // A memory broken only by evidence that is not available at the start.
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.evidence[2].availableAtStart = false // key-log
        }
        let errors = validator.validate(c)
        #expect(errors.contains { $0.contains("'park-keys' can never be broken") })
        // vance-keys and vance-archive depend on park-keys/admission, so they fall too.
        #expect(errors.contains { $0.contains("'vance-keys' can never be broken") })
    }

    @Test func emptyBreakListIsReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            EngineFixtures.updateMemory(&c, "bell-stairs") { m in
                m.policy = .lie(cover: "No.", admission: "Yes.", brokenBy: [])
            }
        }
        #expect(validator.validate(c).contains { $0.contains("'bell-stairs' can never be broken (no proofs)") })
    }

    @Test func unreachableGroupIsReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.evidence[4].availableAtStart = false // sale-memo
            let motive = c.solution.requiredProof.firstIndex { $0.id == .motive }!
            c.solution.requiredProof[motive].anyOf = [EngineFixtures.ev("sale-memo")]
        }
        #expect(validator.validate(c).contains { $0.contains("'motive' has no reachable proof") })
    }

    @Test func questionCapTooLowIsReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { $0.questionsPerSuspect = 0 }
        let errors = validator.validate(c)
        #expect(errors.contains { $0.contains("questionsPerSuspect must be positive") })
    }

    @Test func costExceedingCapIsReported() throws {
        // Both groups need their own presentation to Vance (the till log, then Park's admission), and
        // Vance has one question.
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.questionsPerSuspect = 1
            c.solution.requiredProof = [
                ProofGroup(id: .opportunity, anyOf: [EngineFixtures.cl("vance-whereabouts/admission")]),
                ProofGroup(id: .means, anyOf: [EngineFixtures.cl("vance-keys/admission")]),
            ]
        }
        #expect(validator.validate(c).contains { $0.contains("cannot be reached within 1 questions") })
    }

    @Test func cheapestSolveFitsOneMovePerSuspect() throws {
        // Reference solve: till log to Vance, key log to Park, cite the sale memo. Off the campaign, so
        // the row and par do not apply.
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.questionsPerSuspect = 1
            c.meta.order = 0
            c.meta.parQuestions = 0
        }
        #expect(validator.validate(c) == [])
    }

    @Test func solutionChecks() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.solution.culprit = SuspectID(rawValue: "nobody")
            c.solution.groupsNeededToSolve = 4
            c.solution.narrative = Array(repeating: "word", count: 81).joined(separator: " ")
        }
        let errors = validator.validate(c)
        #expect(errors.contains { $0.contains("is not a suspect") })
        #expect(errors.contains { $0.contains("groupsNeededToSolve") })
        #expect(errors.contains { $0.contains("81 words") })
    }

    @Test func bannedVocabularyIsReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.briefing += " It was a crime scene."
            EngineFixtures.updateMemory(&c, "park-toast") { $0.policy = .truthful(text: "I would never lie to you.") }
        }
        let errors = validator.validate(c)
        #expect(errors.contains { $0.contains("'crime scene' in briefing") })
        #expect(errors.contains { $0.contains("'lie' in claim park-toast/truth") })
    }

    @Test func vocabularyIsWholeWord() {
        #expect(!CaseVocabulary.mentions("I believe the client is here", "lie"))
        #expect(CaseVocabulary.mentions("Don't lie, please", "lie"))
    }

    @Test func unreachableContradictionClaimIsReported() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.evidence[2].availableAtStart = false
        }
        #expect(validator.validate(c).contains { $0.contains("Contradiction claim 'park-keys/admission' is unreachable") })
    }

    @Test func emptyCaseBasics() throws {
        let c = EngineFixtures.mutate(try EngineFixtures.halley()) { c in
            c.title = ""; c.briefing = ""; c.setting = ""
        }
        let errors = validator.validate(c)
        #expect(errors.contains("Case title is empty."))
        #expect(errors.contains("Case briefing is empty."))
        #expect(errors.contains("Case setting is empty."))
    }

    @Test func idsDecodeFromPlainStrings() throws {
        let json = #"{"id":"m1","topic":"t","about":"f","policy":{"lie":{"cover":"c","admission":"a","brokenBy":[{"evidence":{"_0":"e"}},{"claim":{"_0":"x/truth"}}]}},"coverPlaces":[{"who":"s","room":"r","from":1,"to":2}],"truthPlaces":[]}"#
        let memory = try JSONDecoder().decode(Memory.self, from: Data(json.utf8))
        #expect(memory.id == MemoryID(rawValue: "m1"))
        #expect(memory.coverPlaces.first?.who == SuspectID(rawValue: "s"))
        #expect(memory.guarded == nil)
        #expect(memory.breakingProofs == [EngineFixtures.ev("e"), EngineFixtures.cl("x/truth")])
        let encoded = try JSONEncoder().encode(SuspectID(rawValue: "vance"))
        #expect(String(decoding: encoded, as: UTF8.self) == #""vance""#)
    }

    @Test func repositoryReportsMissingCase() {
        #expect(throws: CaseRepositoryError.notFound("no-such-case")) {
            try CaseRepository().loadCase(id: "no-such-case")
        }
    }

    @Test func repositoryLoadsFromBundleDirectory() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("alibi-\(UUID().uuidString).bundle")
        let cases = root.appendingPathComponent("Cases")
        try FileManager.default.createDirectory(at: cases, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let data = try JSONEncoder().encode(try EngineFixtures.halley())
        try data.write(to: cases.appendingPathComponent("halley-lens.json"))
        try Data("{}".utf8).write(to: root.appendingPathComponent("not-a-case.json"))
        let bundle = try #require(Bundle(url: root))
        let repository = CaseRepository(bundle: bundle)
        #expect(try repository.loadCase(id: "halley-lens").title == "The Halley Lens")
        #expect(repository.availableCaseIDs() == ["halley-lens"])
        #expect(throws: (any Error).self) { try repository.loadCase(id: "not-a-case") }
    }

    @Test func claimIDHelpers() {
        let id = ClaimID(memory: MemoryID(rawValue: "vance-keys"), kind: .admission)
        #expect(id.rawValue == "vance-keys/admission")
        #expect(id.memoryID == MemoryID(rawValue: "vance-keys"))
        #expect(id.kind == .admission)
        #expect(ClaimID(rawValue: "noslash").kind == nil)
    }

    @Test func caseClaimLookup() throws {
        let c = try EngineFixtures.halley()
        #expect(c.claim(withID: EngineFixtures.cid("park-keys/deflection"))?.kind == .deflection)
        #expect(c.claim(withID: EngineFixtures.cid("park-keys/cover")) == nil)
        #expect(c.claim(withID: EngineFixtures.cid("bell-whereabouts/admission"))?.suspect == SuspectID(rawValue: "bell"))
    }
}
