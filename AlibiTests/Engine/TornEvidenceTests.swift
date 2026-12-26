// AlibiTests/Engine/TornEvidenceTests.swift
// Torn evidence (docs/DECISIONS.md D33): the case file, the state, the save, the rules that follow from a
// piece not being a notebook entry, the validator's rules, and the planner's stopgap.
import Foundation
import Testing
@testable import Alibi

// MARK: - Case file

@Suite("Torn evidence: case file")
struct TornCaseFileTests {
    /// JSON with every `null` dropped: the generator writes absent optionals as null, the encoder omits them.
    static func withoutNulls(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.filter { !($0.value is NSNull) }.mapValues(withoutNulls)
        }
        if let array = value as? [Any] { return array.map(withoutNulls) }
        return value
    }

    static func caseData(_ id: String) throws -> Data {
        let url = try #require(Bundle.main.url(forResource: id, withExtension: "json", subdirectory: "Cases")
            ?? Bundle.main.url(forResource: id, withExtension: "json"), "no case file for \(id)")
        return try Data(contentsOf: url)
    }

    /// The field is additive: every bundled file decodes, and encodes back to what it was.
    @Test(arguments: CaseRepository().availableCaseIDs())
    func bundledFilesDecodeAndEncodeUnchanged(_ id: String) throws {
        let data = try Self.caseData(id)
        let file = try CaseRepository.decode(data)
        let encoded = try JSONEncoder().encode(file)
        let before = Self.withoutNulls(try JSONSerialization.jsonObject(with: data)) as? NSDictionary
        let after = try JSONSerialization.jsonObject(with: encoded) as? NSDictionary
        #expect(before != nil && before == after, "\(id) changed in a decode and encode")
        if file.evidence.allSatisfy({ $0.pieces == nil }) {
            #expect(!String(decoding: encoded, as: UTF8.self).contains("\"pieces\""), "\(id): no torn item, no pieces key")
        }
    }

    @Test func onlyTheLudgateNegativeHasTornEvidence() throws {
        for id in CaseRepository().availableCaseIDs() {
            let file = try CaseRepository().loadCase(id: id)
            let torn = file.evidence.filter(\.isTorn).map(\.id.rawValue)
            #expect(torn == (id == "ludgate-negative" ? ["depot-print"] : []), "\(id): \(torn)")
        }
    }

    @Test func piecesSurviveACodingRoundTrip() throws {
        let c = TornCase.make()
        let decoded = try JSONDecoder().decode(CaseFile.self, from: JSONEncoder().encode(c))
        let note = try #require(decoded.evidence.first { $0.id == TornCase.note })
        #expect(note.isTorn)
        #expect(note.pieces == c.evidence.first { $0.id == TornCase.note }?.pieces)
        #expect(note.pieces?.map(\.id) == TornCase.pieces)
        #expect(decoded.evidence.filter { $0.id != TornCase.note }.allSatisfy { $0.pieces == nil && !$0.isTorn })
    }

    /// The bundled torn item: three pieces with their own text, none of which names anyone, and a whole that
    /// names no one either.
    @Test func theLudgatePrintIsThreeScrapsThatNameNoOne() throws {
        let file = try CaseRepository().loadCase(id: "ludgate-negative")
        let print = try #require(file.evidence.first { $0.id.rawValue == "depot-print" })
        let pieces = try #require(print.pieces)
        #expect(pieces.map(\.id.rawValue) == ["print-piece-a", "print-piece-b", "print-piece-c"])
        #expect(!print.isDecoy && !print.availableAtStart)
        #expect(Set(pieces.map(\.title)).count == 3 && Set(pieces.map(\.detail)).count == 3)
        let names = file.suspects.reduce(into: Set<String>()) { $0.formUnion(CaseVocabulary.nameTerms($1.name)) }
        for text in pieces.map(\.detail) + pieces.map(\.title) + [print.title, print.detail] {
            #expect(!names.contains { CaseVocabulary.mentions(text, $0) }, "names a suspect: \(text)")
        }
    }
}

// MARK: - State

@Suite("Torn evidence: game state")
struct TornGameStateTests {
    typealias T = TornCase
    typealias M = MiniCase

    @Test func aFreshGameHasFoundNoPieces() {
        let c = T.make()
        let state = GameState(caseFile: c)
        #expect(state.foundPieces.isEmpty)
        #expect(state.isTorn(T.note))
        #expect(state.pieces(of: T.note) == T.pieces)
        #expect(state.missingPieces(of: T.note) == T.pieces)
        #expect(T.pieces.allSatisfy { state.item(of: $0) == T.note && !state.hasFound($0) })
        #expect(!state.hasCollected(T.note))
        // The other items are in hand as before; the torn one is not, whatever the file says.
        #expect(state.notebook.count == 3)
        var given = c
        given.evidence[0].availableAtStart = true
        #expect(!GameState(caseFile: given).hasCollected(T.note), "a torn item is never in hand at the start")
    }

    @Test func aCaseWithNoTornItemBehavesAsBefore() {
        var state = GameState(caseFile: M.make())
        let note = EvidenceID(rawValue: "note")
        #expect(!state.isTorn(note))
        #expect(state.pieces(of: note).isEmpty && state.missingPieces(of: note).isEmpty)
        #expect(state.item(of: T.top) == nil)
        #expect(state.collect(piece: T.top) == nil)
        #expect(state.foundPieces.isEmpty)
        #expect(state.hasCollected(note))
        #expect(state.collectWhole(note) == nil, "already in hand")
    }

    @Test func aPieceIsFoundOnceAndIsNotAnEntry() {
        var state = GameState(caseFile: T.make())
        let before = state.notebook
        let found = state.collect(piece: T.middle)
        #expect(found == PieceFind(piece: T.middle, item: T.note, whole: nil))
        #expect(state.foundPieces == [T.middle])
        #expect(state.hasFound(T.middle))
        #expect(state.missingPieces(of: T.note) == [T.top, T.bottom])
        #expect(state.notebook == before, "a found piece is not a notebook entry")
        #expect(!state.hasCollected(T.note))

        // Twice does nothing.
        #expect(state.collect(piece: T.middle) == nil)
        #expect(state.foundPieces == [T.middle])
        #expect(state.notebook == before)
        // Nor does a piece of nothing.
        #expect(state.collect(piece: PieceID(rawValue: "ticket")) == nil)
        #expect(state.collect(piece: PieceID(rawValue: "note")) == nil)
        #expect(state.foundPieces == [T.middle])
    }

    @Test func theLastPieceCollectsTheWholeItem() throws {
        var state = GameState(caseFile: T.make())
        let before = state.notebook
        #expect(state.collect(piece: T.bottom)?.whole == nil)
        #expect(state.collect(piece: T.top)?.whole == nil)
        #expect(state.notebook == before)
        let found = state.collect(piece: T.middle)
        let last = try #require(found)
        let whole = try #require(last.whole)
        #expect(last.piece == T.middle && last.item == T.note)
        #expect(whole.content == .evidence(T.note))
        // Exactly as `collect(_:)` adds any item: one new entry, at the end, and the item counts as collected.
        #expect(state.notebook == before + [whole])
        #expect(state.hasCollected(T.note))
        #expect(state.foundPieces == [T.bottom, T.top, T.middle], "in the order found")
        #expect(state.missingPieces(of: T.note).isEmpty)
        #expect(state.proof(for: whole) == [.evidence(T.note)])
        // Nothing more to take.
        #expect(state.collect(piece: T.middle) == nil)
        #expect(state.collect(T.note) == nil)
        #expect(T.entries(of: T.note, in: state).count == 1)
    }

    @Test(arguments: [[0, 1, 2], [2, 1, 0], [1, 2, 0], [1, 0, 2]])
    func anyOrderOfPiecesMakesTheItemWhole(_ order: [Int]) {
        var state = GameState(caseFile: T.make())
        let finds = order.map { state.collect(piece: T.pieces[$0]) }
        #expect(finds.map { $0?.whole != nil } == [false, false, true])
        #expect(T.entries(of: T.note, in: state).count == 1)
    }

    @Test func theWholeItemCannotBeTakenDirectly() {
        var state = GameState(caseFile: T.make())
        let before = state.notebook
        #expect(state.collect(T.note) == nil, "a torn item is taken piece by piece")
        #expect(state.notebook == before && state.foundPieces.isEmpty)
        _ = state.collect(piece: T.top)
        _ = state.collect(piece: T.middle)
        #expect(state.collect(T.note) == nil, "even with one piece to go")
        #expect(!state.hasCollected(T.note))
        // A piece's own ID is not an item either.
        #expect(state.collect(EvidenceID(rawValue: T.top.rawValue)) == nil)
        #expect(state.collect(EvidenceID(rawValue: T.bottom.rawValue)) == nil)
        #expect(state.notebook == before)
        // An ordinary item of the same case is taken as ever.
        var plain = T.make()
        plain.evidence[1].availableAtStart = false
        var other = GameState(caseFile: plain)
        #expect(other.collect(plain.evidence[1].id)?.content == .evidence(plain.evidence[1].id))
        #expect(other.collect(plain.evidence[1].id) == nil)
    }

    @Test func twoTornItemsKeepTheirPiecesApart() {
        var c = T.make()
        let stub = EvidenceID(rawValue: "stub")
        let halves = [PieceID(rawValue: "stub-left"), PieceID(rawValue: "stub-right")]
        T.tear(&c, "stub", into: [T.piece(halves[0], "Half a stub", "The left half of a stub. A number."),
                                  T.piece(halves[1], "Half a stub", "The right half of a stub. A date.")])
        var state = GameState(caseFile: c)
        #expect(state.item(of: halves[1]) == stub && state.item(of: T.top) == T.note)
        _ = state.collect(piece: T.top)
        _ = state.collect(piece: halves[0])
        _ = state.collect(piece: T.middle)
        #expect(state.collect(piece: halves[1])?.whole?.content == .evidence(stub))
        #expect(state.hasCollected(stub) && !state.hasCollected(T.note))
        #expect(state.collect(piece: T.bottom)?.whole?.content == .evidence(T.note))
    }

    // MARK: Saves

    @Test func foundPiecesAreKeptInASave() throws {
        var state = GameState(caseFile: T.make())
        _ = state.collect(piece: T.top)
        _ = state.collect(piece: T.bottom)
        var restored = try SaveCoding.decoder().decode(GameState.self, from: SaveCoding.encoder().encode(state))
        #expect(restored.foundPieces == [T.top, T.bottom])
        #expect(restored.isTorn(T.note) && restored.missingPieces(of: T.note) == [T.middle])
        #expect(restored.notebook == state.notebook)
        #expect(restored.collect(T.note) == nil)
        #expect(restored.collect(piece: T.top) == nil)
        #expect(restored.collect(piece: T.middle)?.whole?.content == .evidence(T.note))
    }

    /// A case with no torn item writes the state it always wrote: neither new key appears.
    @Test func aSaveOfACaseWithNoTornItemIsUnchanged() throws {
        var state = GameState(caseFile: M.make())
        _ = state.collect(piece: T.top)
        let json = try #require(try JSONSerialization.jsonObject(with: SaveCoding.encoder().encode(state)) as? [String: Any])
        #expect(Set(json.keys) == ["notebook", "transcripts", "questionsLeft", "hints", "modifiers", "questionCap"])
        // With a torn item the map is kept from the start, and the found pieces from the first find.
        var torn = GameState(caseFile: T.make())
        var keys = Set(try #require(try JSONSerialization.jsonObject(with: SaveCoding.encoder().encode(torn)) as? [String: Any]).keys)
        #expect(keys.contains("torn") && !keys.contains("pieces"))
        _ = torn.collect(piece: T.top)
        keys = Set(try #require(try JSONSerialization.jsonObject(with: SaveCoding.encoder().encode(torn)) as? [String: Any]).keys)
        #expect(keys.contains("torn") && keys.contains("pieces"))
    }

    /// A save made before torn evidence existed has neither key; it loads, with no pieces found.
    @Test func aSaveFromBeforeTornEvidenceLoadsWithNoPiecesFound() throws {
        let file = try CoreFixtures.caseFile(CoreFixtures.halley)
        var state = GameState(caseFile: file)
        _ = state.collect(file.evidence[0].id)
        let game = SavedGame(caseID: file.id, caseRevision: file.meta.revision, phase: .investigation, state: state,
                             minds: [:], record: PlayRecord(), featureData: [:],
                             savedAt: Date(timeIntervalSince1970: 1_000_000))
        var json = try #require(try JSONSerialization.jsonObject(with: SaveCoding.encoder().encode(game)) as? [String: Any])
        var old = try #require(json["state"] as? [String: Any])
        #expect(old["pieces"] == nil && old["torn"] == nil, "an untorn case's save has the old shape already")
        old["pieces"] = nil
        old["torn"] = nil
        json["state"] = old
        let data = try JSONSerialization.data(withJSONObject: json)
        let loaded = try #require(SaveCoding.game(from: data, caseID: file.id, revision: file.meta.revision))
        #expect(loaded.state.foundPieces.isEmpty)
        #expect(loaded.state.notebook == state.notebook)
        #expect(loaded.state.hasCollected(file.evidence[0].id))

        let saves = MemorySaveStore()
        saves.setRawGame(data, caseID: file.id)
        #expect(saves.loadGame(caseID: file.id, revision: file.meta.revision)?.state.foundPieces == [])

        // The same holds for any state written without the two keys.
        var torn = GameState(caseFile: T.make())
        _ = torn.collect(piece: T.top)
        var stripped = try #require(try JSONSerialization.jsonObject(with: SaveCoding.encoder().encode(torn)) as? [String: Any])
        stripped["pieces"] = nil
        stripped["torn"] = nil
        let bare = try SaveCoding.decoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: stripped))
        #expect(bare.foundPieces.isEmpty)
        #expect(bare.notebook == torn.notebook)
    }

    @Test func aSavedGameWithPiecesGoesThroughTheStores() throws {
        let c = T.make()
        var state = GameState(caseFile: c)
        _ = state.collect(piece: T.middle)
        let game = SavedGame(caseID: c.id, caseRevision: c.meta.revision, phase: .investigation, state: state,
                             minds: [:], record: PlayRecord(), featureData: [:], savedAt: .now)
        let saves = MemorySaveStore()
        try saves.saveGame(game)
        let loaded = try #require(saves.loadGame(caseID: c.id, revision: c.meta.revision))
        #expect(loaded.state.foundPieces == [T.middle])
        #expect(loaded.state.missingPieces(of: T.note) == [T.top, T.bottom])
    }
}

// MARK: - Rules that follow

@Suite("Torn evidence: rules that follow")
struct TornRulesTests {
    typealias T = TornCase
    typealias M = MiniCase

    func verdict(_ rules: RulesResult) -> Verdict {
        Verdict(rules: rules, motive: .partial, means: .partial, opportunity: .partial, summary: "",
                irrelevantItems: [], solutionNarrative: "", origin: .scripted)
    }

    /// There is nothing to pass: with pieces found the notebook holds no entry for them or for their item,
    /// so nothing can be presented, compared or cited. The three kinds of entry are all there are.
    @Test func aPieceIsNothingToPresentCompareOrCite() {
        var state = GameState(caseFile: T.make())
        _ = state.collect(piece: T.top)
        _ = state.collect(piece: T.middle)
        let named = Set(T.pieces.map(\.rawValue) + [T.note.rawValue])
        for entry in state.notebook {
            switch entry.content {
            case .evidence(let id): #expect(!named.contains(id.rawValue))
            case .statement, .contradiction: Issue.record("a fresh game holds evidence only")
            }
            #expect(!state.proof(for: entry).contains(.evidence(T.note)))
        }
        #expect(!state.notebook.flatMap(state.proof(for:)).contains { proof in
            if case .evidence(let id) = proof { named.contains(id.rawValue) } else { false }
        })
    }

    /// Shown to the suspect it would open, a piece's ID opens nothing; the whole item does.
    @Test func aPieceShownToASuspectChangesNothing() async {
        let c = T.make()
        let ada = M.mind(c, M.ada)
        _ = await ada.register(.warm)
        _ = await ada.register(.warm)
        for piece in T.pieces {
            let result = await ada.present(.evidence(EvidenceID(rawValue: piece.rawValue)))
            #expect(result == .noEffect)
        }
        let openedByAPiece = await ada.isDisclosed(M.memory("ada-key"))
        #expect(!openedByAPiece)
        guard case .broke(let claims) = await ada.present(.evidence(T.note)) else {
            Issue.record("the whole note opens Ada's key memory"); return
        }
        #expect(claims.map(\.id) == [M.claim("ada-key/admission")])
    }

    /// Cited by hand, a piece proves no group: only the whole item's entry does.
    @Test func aPieceCitedProvesNothing() throws {
        var c = T.make()
        c.solution.requiredProof.append(ProofGroup(id: .means, anyOf: [.evidence(T.note)]))
        c.solution.requiredProof.removeAll { $0.id == .means && $0.anyOf != [.evidence(T.note)] }
        let rules = VerdictRules(caseFile: c)
        let forged = T.pieces.map { NotebookEntry(id: UUID(), content: .evidence(EvidenceID(rawValue: $0.rawValue))) }
        #expect(rules.evaluate(Accusation(culprit: M.bo, cited: forged, theory: "")).satisfied.isEmpty)
        #expect(forged.allSatisfy { rules.groups(satisfiedBy: $0).isEmpty })

        var state = GameState(caseFile: c)
        let taken = state.collectWhole(T.note)
        let whole = try #require(taken)
        #expect(rules.evaluate(Accusation(culprit: M.bo, cited: [whole], theory: "")).satisfied == [.means])
    }

    /// A proof may name the whole item, never a piece.
    @Test func aProofCannotNameAPiece() {
        var c = T.make()
        c.solution.requiredProof[0].anyOf.append(.evidence(EvidenceID(rawValue: T.top.rawValue)))
        EngineFixtures.updateMemory(&c, "ada-key") { memory in
            memory.policy = .withhold(deflection: "No.", admission: "Yes.",
                                      unlockedBy: [.evidence(EvidenceID(rawValue: T.bottom.rawValue))])
        }
        let errors = CaseValidator().validate(c, discoverable: [T.note])
        #expect(errors.contains("Proof group 'opportunity' references unknown evidence 'note-top'."))
        #expect(errors.contains("Memory 'ada-key' references unknown evidence 'note-bottom'."))
    }

    /// The evidence total counts the item once, and it is found only when it is whole.
    @Test func theEvidenceTotalCountsATornItemOnce() throws {
        let c = T.make()
        #expect(Scoring.genuineEvidence(in: c).count == 3)
        var state = GameState(caseFile: c)
        _ = state.collect(piece: T.top)
        _ = state.collect(piece: T.middle)
        state.close(with: verdict(RulesResult(outcome: .solved, satisfied: [.opportunity, .motive, .means])))
        var result = try #require(Scoring.result(for: c, state: state, record: PlayRecord()))
        #expect(result.evidenceTotal == 3 && result.evidenceFound == 2, "two of three pieces is not the item")
        #expect(result.stars == 2)

        var whole = GameState(caseFile: c)
        T.pieces.forEach { _ = whole.collect(piece: $0) }
        whole.close(with: verdict(RulesResult(outcome: .solved, satisfied: [.opportunity, .motive, .means])))
        result = try #require(Scoring.result(for: c, state: whole, record: PlayRecord()))
        #expect(result.evidenceTotal == 3 && result.evidenceFound == 3)
        #expect(result.stars == 3)
    }

    /// The Evening Clock reads a torn item's whereabouts only once the item is whole.
    @Test func theClockReadsATornItemOnlyWhenWhole() {
        var c = M.make()
        T.tear(&c, "ticket", into: [T.piece(T.top, "Half a ticket", "The left half of a ticket. A seat."),
                                    T.piece(T.bottom, "Half a ticket", "The right half of a ticket. A time.")])
        var state = GameState(caseFile: c)
        _ = state.collect(piece: T.top)
        #expect(Timeline.spans(notebook: state.notebook, caseFile: c).isEmpty)
        _ = state.collect(piece: T.bottom)
        #expect(Timeline.spans(notebook: state.notebook, caseFile: c).map(\.place) == [M.at(M.bo, "hall", 12)])
    }
}

// MARK: - Validator

@Suite("Torn evidence: validator")
struct TornValidatorTests {
    typealias T = TornCase
    typealias M = MiniCase
    let validator = CaseValidator()

    /// Errors for the torn mini case after `change`, with the note discoverable.
    func errors(_ change: (inout CaseFile) -> Void) -> [String] {
        var c = T.make()
        change(&c)
        return validator.validate(c, discoverable: [T.note])
    }

    func noteIndex(_ c: CaseFile) -> Int { c.evidence.firstIndex { $0.id == T.note }! }

    @Test func aTornCaseIsValidOnceItsItemCanBeFound() {
        let c = T.make()
        #expect(validator.validate(c, discoverable: [T.note]) == [])
        #expect(validator.audit(c, discoverable: [T.note]) == [])
        // Not discoverable and not in hand: the note, and what it opens, cannot be reached.
        #expect(validator.validate(c).contains("Memory 'ada-key' can never be broken from the starting evidence."))
    }

    /// Finding stays free: reachability and the measured difficulty are those of the same case untorn.
    @Test func findingPiecesIsFreeForTheMeasure() throws {
        let torn = try #require(validator.measure(T.make(), discoverable: [T.note]))
        let plain = try #require(validator.measure(M.make(), discoverable: []))
        #expect(torn == plain)
        #expect(torn.genuine == 3 && torn.decoys == 1, "the torn item is one item")
        #expect(torn.cheapest == 3)
    }

    @Test func twoToFourPieces() {
        let one = errors { c in c.evidence[self.noteIndex(c)].pieces = [T.piece(T.top, "Scrap", "One scrap.")] }
        #expect(one.contains("Torn item 'note' has 1 pieces; it must have 2 to 4."))
        let none = errors { c in c.evidence[self.noteIndex(c)].pieces = [] }
        #expect(none.contains("Torn item 'note' has 0 pieces; it must have 2 to 4."))
        let five = errors { c in
            c.evidence[self.noteIndex(c)].pieces = (1...5).map { T.piece(PieceID(rawValue: "p\($0)"), "Scrap \($0)", "Scrap number \($0).") }
        }
        #expect(five.contains("Torn item 'note' has 5 pieces; it must have 2 to 4."))
        for count in 2...4 {
            let fine = errors { c in
                c.evidence[self.noteIndex(c)].pieces = (1...count).map { T.piece(PieceID(rawValue: "p\($0)"), "Scrap \($0)", "Scrap number \($0).") }
            }
            #expect(fine == [], "\(count) pieces")
        }
    }

    @Test func pieceIDsAreUniqueAndAreNotEvidenceIDs() {
        let repeated = errors { c in
            c.evidence[self.noteIndex(c)].pieces?[1].id = T.top
        }
        #expect(repeated.contains("Duplicate piece id 'note-top'."))
        let acrossItems = errors { c in
            T.tear(&c, "stub", into: [T.piece(T.top, "Half", "The left half of a stub."),
                                      T.piece(PieceID(rawValue: "stub-right"), "Half", "The right half of a stub.")])
        }
        #expect(acrossItems.contains("Duplicate piece id 'note-top'."))
        let borrowed = errors { c in
            c.evidence[self.noteIndex(c)].pieces?[0].id = PieceID(rawValue: "ticket")
            c.evidence[self.noteIndex(c)].pieces?[1].id = PieceID(rawValue: "note")
        }
        #expect(borrowed.contains("Piece id 'ticket' is also an evidence id."))
        #expect(borrowed.contains("Piece id 'note' is also an evidence id."))
    }

    @Test func aDecoyIsNeverTorn() {
        let errors = errors { c in
            T.tear(&c, "vase", into: [T.piece(PieceID(rawValue: "vase-a"), "Shard", "Half a vase."),
                                      T.piece(PieceID(rawValue: "vase-b"), "Shard", "The other half of a vase.")])
        }
        #expect(errors.contains("Decoy 'vase' is torn; a decoy is never torn."))
    }

    @Test func atMostTwoTornItems() {
        func halves(_ name: String) -> [EvidencePiece] {
            [T.piece(PieceID(rawValue: "\(name)-a"), "Half", "The left half of a \(name)."),
             T.piece(PieceID(rawValue: "\(name)-b"), "Half", "The right half of a \(name).")]
        }
        let two = errors { c in T.tear(&c, "stub", into: halves("stub")) }
        #expect(!two.contains { $0.contains("items are torn") })
        let three = errors { c in
            T.tear(&c, "stub", into: halves("stub"))
            T.tear(&c, "ticket", into: halves("ticket"))
        }
        #expect(three.contains("3 items are torn; at most 2."))
    }

    @Test func everyPieceHasItsOwnFragment() {
        let empty = errors { c in
            c.evidence[self.noteIndex(c)].pieces?[0].detail = "  "
            c.evidence[self.noteIndex(c)].pieces?[1].title = ""
        }
        #expect(empty.contains("Piece 'note-top' has no fragment text."))
        #expect(empty.contains("Piece 'note-middle' has no title."))
        let repeated = errors { c in
            c.evidence[self.noteIndex(c)].pieces?[2].detail = "the TOP of a sheet; it begins: dear B"
        }
        #expect(repeated.contains("Piece 'note-bottom' repeats another piece's fragment text."))
    }

    @Test func noFragmentGivesAwayTheWhole() {
        let errors = errors { c in
            let whole = c.evidence[self.noteIndex(c)].detail
            c.evidence[self.noteIndex(c)].pieces?[1].detail = "A scrap. On the back someone has copied it out: \(whole.uppercased())"
        }
        #expect(errors == ["Piece 'note-middle' contains the whole detail of 'note'."])
    }

    @Test func aTornItemIsFoundNotGiven() {
        let errors = errors { c in c.evidence[self.noteIndex(c)].availableAtStart = true }
        #expect(errors.contains("Torn item 'note' is available at the start; its pieces are found."))
    }

    @Test func fragmentsFollowTheVocabularyRules() {
        let errors = errors { c in
            c.evidence[self.noteIndex(c)].pieces?[2].detail = "The foot of a sheet, signed by the thief."
        }
        #expect(errors.contains("Banned word 'thief' in piece note-bottom."))
    }
}

// MARK: - Planner (the stopgap)

@MainActor
@Suite("Torn evidence: planner stopgap")
struct TornPlannerTests {
    typealias T = TornCase
    typealias M = MiniCase

    /// Only the means and the opportunity prove this case, so the note is needed.
    static func needsTheNote() -> CaseFile {
        var c = T.make()
        c.solution.requiredProof.removeAll { $0.id == .motive }
        return c
    }

    func staged(_ c: CaseFile, rooms: [String: String], pieceRooms: [String: String]) -> CatalogEntry {
        CatalogEntry(file: c, walkthrough: Walkthrough(
            caseID: c.id,
            staging: .init(evidenceRooms: rooms, concealed: [:], containers: [:],
                           prize: .init(name: "", home: "", hidden: "", container: "", containerID: ""),
                           pieceRooms: pieceRooms),
            pending: [], moves: [], expected: .init(outcome: .solved, groups: [], stars: 0)))
    }

    /// Until the planner plans piece by piece, a torn item is one find in the room of its last piece, and a
    /// player told to search that room takes every piece.
    @Test func aTornItemIsPlannedAsOneFindAndThePlayerTakesEveryPiece() async throws {
        let c = Self.needsTheNote()
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: [T.note: "study"]))
        #expect(plan.first == .search(room: "study"))
        #expect(plan.contains(.present(.evidence(T.note), to: M.ada)))
        let game = EngineHarness(c)
        let entry = staged(c, rooms: ["note": "study"],
                           pieceRooms: ["note-top": "hall", "note-middle": "hall", "note-bottom": "study"])
        let result = try await CatalogPlayer.execute(plan, entry: entry, on: game)
        #expect(result.outcome == .solved)
        #expect(result.questions == SolutionPlanner.cost(of: plan))
        #expect(game.state.foundPieces == T.pieces)
        #expect(T.entries(of: T.note, in: game.state).count == 1)
    }

    /// With some pieces found the item is still to be found; whole, it is in hand and is not searched for.
    @Test func thePlannerReadsTheItemAsHeldOnlyWhenWhole() throws {
        let c = Self.needsTheNote()
        var state = GameState(caseFile: c)
        _ = state.collect(piece: T.top)
        _ = state.collect(piece: T.middle)
        #expect(!PlannerStart(caseFile: c, state: state, minds: [:], findable: []).collected.contains(T.note))
        #expect(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: [:]) == nil,
                "no room for the item, and it is not whole")
        let partial = try #require(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: [T.note: "study"]))
        #expect(partial.first == .search(room: "study"))

        _ = state.collect(piece: T.bottom)
        #expect(PlannerStart(caseFile: c, state: state, minds: [:], findable: []).collected.contains(T.note))
        let whole = try #require(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: [T.note: "study"]))
        #expect(!whole.contains { if case .search = $0 { true } else { false } })
        #expect(SolutionPlanner.cost(of: whole) == SolutionPlanner.cost(of: partial))
    }

    /// A walkthrough takes pieces by their own IDs with the ordinary `take` move.
    @Test func aWalkthroughTakesPiecesByID() async throws {
        let c = Self.needsTheNote()
        let moves = try JSONDecoder().decode([Walkthrough.Move].self, from: Data("""
        [{"move": "take", "evidence": "note-bottom"}, {"move": "take", "evidence": "note-top"},
         {"move": "take", "evidence": "note-middle"}]
        """.utf8))
        var entry = staged(c, rooms: ["note": "study"], pieceRooms: [:])
        entry.walkthrough.moves = moves
        let game = EngineHarness(c)
        var whole: [Bool] = []
        try await CatalogPlayer.play(entry, on: game) { _ in whole.append(game.state.hasCollected(T.note)) }
        #expect(whole == [false, false, true])
        #expect(game.state.foundPieces == [T.bottom, T.top, T.middle])
    }
}
