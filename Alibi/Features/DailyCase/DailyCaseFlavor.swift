// Features/DailyCase/DailyCaseFlavor.swift
// Optional dressing written by the on-device model: a one-sentence teaser and a voice line per suspect.
// The writer only ever sees public facts (no culprit, no lies, no evidence), every line is checked here,
// and the dressed case must pass the engine validator again, or the template text is kept.
import Foundation

/// What a flavor writer may see. Nothing here hints at the solution.
struct DailyFlavorBrief: Sendable, Hashable {
    struct Person: Sendable, Hashable {
        var id: SuspectID
        var name: String
        var role: String
    }
    var event: String
    var objectTitle: String
    var objectDescription: String
    var people: [Person]
    /// Lets the writer vary its wording per day while staying reproducible.
    var seed: UInt64

    init(draft: DailyCaseDraft) {
        event = draft.event.name
        objectTitle = draft.object.title
        objectDescription = draft.object.description
        people = draft.caseFile.suspects.map { Person(id: $0.id, name: $0.name, role: $0.role) }
        seed = draft.day.seed(salt: 99)
    }
}

struct DailyFlavor: Sendable, Hashable {
    var teaser: String?
    var voices: [SuspectID: String] = [:]
}

protocol DailyFlavorWriting: Sendable {
    /// Nil when nothing could be written (unavailable model, refusal, timeout).
    func write(_ brief: DailyFlavorBrief) async -> DailyFlavor?
}

enum DailyFlavorCheck {
    static let maxTeaserWords = 30
    static let maxVoiceWords = 40

    /// True when `text` is a short, clean line that names no one but `speaker` (if any) and no clue.
    static func accepts(_ text: String, maxWords: Int, speaker: SuspectID?, in caseFile: CaseFile) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = TopicMatcher.tokenize(trimmed)
        guard !words.isEmpty, words.count <= maxWords, !trimmed.contains("\n") else { return false }
        if CaseVocabulary.bannedWords.contains(where: { CaseVocabulary.mentions(trimmed, $0) }) { return false }
        // The timeline belongs to the engine.
        if !CaseVocabulary.clockTimes(in: trimmed).isEmpty { return false }
        for suspect in caseFile.suspects where suspect.id != speaker {
            for term in CaseVocabulary.nameTerms(suspect.name) where CaseVocabulary.mentions(trimmed, term) { return false }
        }
        for item in caseFile.evidence where CaseVocabulary.mentions(trimmed, item.title) { return false }
        for word in ["culprit", "guilty", "innocent", "hid", "hidden", "archive", "key", "took", "taken"]
        where CaseVocabulary.mentions(trimmed, word) {
            return false
        }
        return true
    }

    /// The case with every acceptable line applied. Returns the input unchanged if the result fails the
    /// engine validator. `applied` counts the lines that made it in.
    static func apply(_ flavor: DailyFlavor, to caseFile: CaseFile) -> (caseFile: CaseFile, applied: Int) {
        var dressed = caseFile
        var applied = 0
        if let teaser = flavor.teaser?.trimmingCharacters(in: .whitespacesAndNewlines),
           accepts(teaser, maxWords: maxTeaserWords, speaker: nil, in: caseFile) {
            dressed.briefing = teaser + " " + caseFile.briefing
            applied += 1
        }
        for index in dressed.suspects.indices {
            let id = dressed.suspects[index].id
            guard let voice = flavor.voices[id]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  accepts(voice, maxWords: maxVoiceWords, speaker: id, in: caseFile) else { continue }
            dressed.suspects[index].persona.voice = voice
            applied += 1
        }
        guard applied > 0, DailyCaseGenerator().problems(with: dressed).isEmpty else { return (caseFile, 0) }
        return (dressed, applied)
    }

    /// The teaser line, if one was applied to this case's briefing.
    static func teaser(of dressed: CaseFile, template: CaseFile) -> String? {
        guard dressed.briefing != template.briefing, dressed.briefing.hasSuffix(template.briefing) else { return nil }
        return String(dressed.briefing.dropLast(template.briefing.count)).trimmingCharacters(in: .whitespaces)
    }
}
