// AlibiTests/Generator/ProseTests.swift
// Layer 3 of SF5: the guard every rewrite passes, the strings offered for rewriting, and the dresser.
import Foundation
import Testing
@testable import Alibi

@Suite struct ProseGuardTests {
    static let generated = GeneratorFixtures.generate(21, GeneratorFixtures.templates[0], difficulty: 1)
    static var file: CaseFile { generated.caseFile }
    static var culprit: Suspect { file.suspects.first { $0.id == file.solution.culprit }! }

    /// The culprit's first-heard whereabouts story, which names rooms and two times.
    static var original: String {
        let memory = culprit.memories.first { $0.topic.rawValue == "whereabouts" }!
        return memory.claim(of: culprit.id, disclosed: false).text
    }

    @Test func acceptsAFaithfulRewrite() {
        let original = "I was in the gift shop from 8:33 until 9:15, counting the postcard stock. Ask anyone."
        let rewrite = "From 8:33 until 9:15 I was in the gift shop counting the postcard stock. Anyone will tell you."
        #expect(ProseGuard.rejection(of: rewrite, replacing: original, in: Self.file) == nil)
    }

    @Test func rejectsChangedTimesAndNumbers() {
        let original = "I collected my camera from the coat check at 8:48."
        #expect(ProseGuard.rejection(of: "I picked up my camera at the coat check at 8:50.", replacing: original, in: Self.file) == .times)
        #expect(ProseGuard.rejection(of: "I picked up my camera at the coat check.", replacing: original, in: Self.file) == .times)
        #expect(ProseGuard.rejection(of: "Ticket 12 shows the coat check returned it at 8:48 to me.",
                                     replacing: "The coat check returned it to me at 8:48.", in: Self.file) == .numbers)
    }

    @Test func rejectsDroppedOrAddedEntities() {
        let other = Self.file.suspects.first { $0.id != Self.culprit.id }!
        let original = "I never touched it tonight, and I was nowhere near the place."
        #expect(ProseGuard.rejection(of: "I never touched it tonight. Ask \(other.name), I was nowhere near.",
                                     replacing: original, in: Self.file) == .entities)
        let named = "\(other.name) was in the room when I left it."
        #expect(ProseGuard.rejection(of: "Someone was still in the room when I left it.", replacing: named, in: Self.file) == .entities)
    }

    @Test func rejectsNewNamesAndFlippedNegation() {
        let original = "I was nowhere near the place and never touched a thing."
        #expect(ProseGuard.rejection(of: "I was nowhere near the place, and Gwendolyn Rook never touched a thing.",
                                     replacing: original, in: Self.file) == .newName)
        #expect(ProseGuard.rejection(of: "I stayed close to the place and touched everything in sight.",
                                     replacing: original, in: Self.file) == .negation)
    }

    @Test func rejectsBannedAndGiveawayWords() {
        let original = "I went downstairs after the toast and stayed with the guests."
        #expect(ProseGuard.rejection(of: "After the toast I went downstairs like a thief and stayed with the guests.",
                                     replacing: original, in: Self.file) == .banned("thief"))
        #expect(ProseGuard.rejection(of: "After the toast I went downstairs, the culprit stayed with the guests.",
                                     replacing: original, in: Self.file) == .banned("culprit"))
    }

    @Test func rejectsShapeProblems() {
        let original = Self.original
        #expect(ProseGuard.rejection(of: "", replacing: original, in: Self.file) == .empty)
        #expect(ProseGuard.rejection(of: "Line one.\nLine two.", replacing: original, in: Self.file) == .multiline)
        #expect(ProseGuard.rejection(of: "Fine.", replacing: original, in: Self.file) == .tooShort)
        let long = Array(repeating: "and then", count: 30).joined(separator: " ")
        #expect(ProseGuard.rejection(of: original + " " + long, replacing: original, in: Self.file) == .tooLong)
    }

    @Test func everyTemplateStringPassesItsOwnGuard() {
        for template in GeneratorFixtures.templates {
            let file = GeneratorFixtures.generate(2, template, difficulty: 2).caseFile
            for slot in CaseProse.slots(in: file) {
                guard let text = CaseProse.text(at: slot, in: file) else { continue }
                #expect(ProseGuard.accepts(text, replacing: text, in: file), "\(template.id) \(slot): \(text)")
            }
        }
    }
}

@Suite struct CaseProseTests {
    @Test func slotsAreCappedOrderedAndRoundTrip() {
        let file = GeneratorFixtures.generate(4, GeneratorFixtures.templates[2], difficulty: 2).caseFile
        let slots = CaseProse.slots(in: file)
        #expect(slots.count == CaseProse.maxSlots)
        #expect(slots.first == .briefing)
        for slot in slots {
            guard let text = CaseProse.text(at: slot, in: file) else { Issue.record("\(slot) reads nothing"); continue }
            var copy = file
            CaseProse.set("X " + text, at: slot, in: &copy)
            #expect(CaseProse.text(at: slot, in: copy) == "X " + text)
        }
    }

    @Test func factsNeverCarryThePlot() {
        for template in GeneratorFixtures.templates {
            let file = GeneratorFixtures.generate(8, template, difficulty: 3).caseFile
            let culprit = file.suspects.first { $0.id == file.solution.culprit }!
            for slot in CaseProse.slots(in: file) {
                let facts = CaseProse.facts(for: slot, in: file).joined(separator: " ")
                #expect(!facts.contains(file.solution.culprit.rawValue + "-"), "\(slot): names a memory")
                #expect(!facts.contains(file.solution.narrative) && !facts.contains(file.solution.motive))
                if case .claim(let s, _, _) = slot, file.suspects[s].id != culprit.id {
                    #expect(!facts.contains(culprit.name), "\(slot): another suspect's facts name the culprit")
                }
                for fact in file.facts { #expect(!facts.contains(fact.text)) }
            }
        }
    }
}

/// A writer that rewrites with a fixed function and counts calls.
private final class FakeWriter: CaseWriting, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls = 0
    let transform: @Sendable (String, ProseKind) -> String
    init(_ transform: @escaping @Sendable (String, ProseKind) -> String) { self.transform = transform }
    var calls: Int { lock.withLock { _calls } }
    func rewrite(_ original: String, kind: ProseKind, facts: [String], voice: String?) async -> String {
        lock.withLock { _calls += 1 }
        return transform(original, kind)
    }
}

@Suite struct DresserTests {
    static let file = GeneratorFixtures.generate(6, GeneratorFixtures.templates[0], difficulty: 1).caseFile

    @Test func acceptedRewritesLandAndRejectedOnesKeepTheTemplate() async {
        // Accepted: a harmless lead-in. Rejected: briefings lose their times.
        let writer = FakeWriter { text, kind in kind == .briefing ? "A short and timeless briefing for everyone here." : "Well, " + text }
        let result = await ColdCaseDresser(writer: writer).dress(Self.file) { _ in true }
        #expect(result.done == result.total)
        #expect(result.caseFile.briefing == Self.file.briefing)
        #expect(result.accepted > 0)
        #expect(result.caseFile.suspects[0].persona.voice.hasPrefix("Well, "))
        #expect(CaseValidator().validate(result.caseFile, discoverable: Set(result.caseFile.evidence.map(\.id))).isEmpty)
        #expect(writer.calls == CaseProse.slots(in: Self.file).count)
    }

    @Test func aRewriteThatBreaksTheValidatorIsDropped() async {
        // "murder" passes nothing: ProseGuard refuses it before the validator would.
        let writer = FakeWriter { text, _ in text + " murder" }
        let result = await ColdCaseDresser(writer: writer).dress(Self.file) { _ in true }
        #expect(result.accepted == 0)
        #expect(result.caseFile.briefing == Self.file.briefing)
    }

    @Test func stoppingEarlyLeavesAValidCaseAndResumes() async {
        let writer = FakeWriter { text, _ in "Well, " + text }
        let partial = await ColdCaseDresser(writer: writer).dress(Self.file) { progress in progress.done < 5 }
        #expect(partial.done == 5)
        #expect(CaseValidator().validate(partial.caseFile, discoverable: Set(partial.caseFile.evidence.map(\.id))).isEmpty)
        let rest = await ColdCaseDresser(writer: writer).dress(partial.caseFile, from: partial.done, accepted: partial.accepted) { _ in true }
        #expect(rest.done == rest.total)
        #expect(writer.calls == rest.total)
    }

    @Test func cleanStripsWrappingQuotes() {
        #expect(ColdCaseDresser.clean("  \"Hello there.\" ") == "Hello there.")
        #expect(ColdCaseDresser.clean("“Hello.”") == "Hello.")
        #expect(ColdCaseDresser.clean("It's fine.") == "It's fine.")
    }

    @Test func theTemplateWriterChangesNothing() async {
        let text = await TemplateCaseWriter().rewrite("Unchanged.", kind: .claim, facts: [], voice: nil)
        #expect(text == "Unchanged.")
    }
}
