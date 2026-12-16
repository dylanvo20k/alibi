// Features/Nemesis/Model/CallbackPlanner.swift
// Decides who speaks about the detective's past, and gives each speaker the stored facts they may use.
// Every fact is rendered from the profile; the speaker's line (model-written or scripted) may only use these.
import Foundation

/// One remembered fact a callback may draw on.
struct CallbackFact: Codable, Sendable, Hashable, Identifiable {
    var id: String
    var text: String
}

/// Where a callback is shown.
enum CallbackSlot: String, Codable, Sendable, Hashable {
    /// The rival's note on the title card, before a case.
    case dossier
    /// A returning suspect remembers the detective, on the briefing.
    case arrival
    /// The rival's comment on a verdict.
    case rival
    /// The fixer's word after a case.
    case fixer
}

/// A request for one spoken line, grounded on `facts`.
struct CallbackRequest: Sendable, Hashable, Identifiable {
    /// Stable for the same facts, so a written line can be cached.
    var id: String
    var slot: CallbackSlot
    var speaker: CallbackSpeaker
    /// Used when the line is about a suspect who returns.
    var subject: SuspectID?
    var facts: [CallbackFact]
    /// The line used when the model is unavailable or its line fails the guard.
    var fallback: String
    /// The only character names the line may contain.
    var allowedNames: [String]
}

/// What happened to a suspect after the case, from their treatment alone.
struct SuspectFate: Sendable, Hashable, Identifiable {
    var id: SuspectID
    var name: String
    var treatment: Treatment
    var text: String
}

enum CallbackPlanner {
    // MARK: Dossier (title card)

    /// The rival's note before the next case. Nil before the first case is closed.
    static func dossier(for profile: DetectiveProfile) -> CallbackRequest? {
        guard let last = profile.last else { return nil }
        let total = profile.records.count
        var facts = [
            CallbackFact(id: "record", text: "The detective has closed \(total) \(total == 1 ? "case" : "cases"): \(profile.solvedCount) solved, \(profile.wrongCount) with the wrong person named."),
            CallbackFact(id: "last", text: "Last case, \(quoted(last.caseTitle)): \(outcomeSentence(last))"),
            CallbackFact(id: "standing", text: "Marsh's opinion of the detective: \(profile.standing.label.lowercased())."),
        ]
        if profile.solvedStreak >= 2 {
            facts.append(CallbackFact(id: "streak", text: "The detective has solved \(profile.solvedStreak) cases in a row."))
        }
        let fallback: String = switch last.outcome {
        case .solved where profile.solvedStreak >= 2:
            "That's \(profile.solvedStreak) in a row. Don't get comfortable, detective. The county is watching, and so am I."
        case .solved:
            "You got \(last.culpritName) last time. Fine. Let's see if it was skill or luck."
        case .rightCulpritWeakCase:
            "Right name, no case. \(last.culpritName) is still laughing about it. Bring proof this time."
        case .wrongCulprit:
            "Last time you put \(last.accusedName) in front of a judge for nothing. Try to do better tonight."
        }
        return CallbackRequest(
            id: "dossier-\(last.id.uuidString)-\(total)",
            slot: .dossier,
            speaker: NemesisCast.rival,
            subject: nil,
            facts: facts,
            fallback: fallback,
            allowedNames: [NemesisCast.rival.name, last.accusedName, last.culpritName]
        )
    }

    // MARK: Arrivals (briefing)

    /// One line from each suspect in `caseFile` who has met the detective before, most recent meeting first.
    static func arrivals(for caseFile: CaseFile, profile: DetectiveProfile) -> [CallbackRequest] {
        caseFile.suspects.compactMap { suspect in
            let history = profile.history(of: suspect.id)
            guard let last = history.last,
                  let record = profile.records.last(where: { $0.treatment(of: suspect.id) != nil })
            else { return nil }
            var facts = [
                CallbackFact(id: "met", text: "You have faced this detective \(history.count) \(history.count == 1 ? "time" : "times") before."),
                CallbackFact(id: "last", text: "Last time, at \(quoted(record.caseTitle)): \(arrivalSentence(last, record: record))"),
            ]
            let accusedCount = history.filter { $0.treatment == .wronglyAccused }.count
            if accusedCount > 0 {
                facts.append(CallbackFact(id: "grudge", text: "The detective has wrongly accused you \(accusedCount) \(accusedCount == 1 ? "time" : "times")."))
            }
            var allowed = [suspect.name]
            if last.treatment == .escaped { allowed.append(record.accusedName) }
            return CallbackRequest(
                id: "arrival-\(caseFile.id)-\(suspect.id.rawValue)-\(record.id.uuidString)",
                slot: .arrival,
                speaker: CallbackSpeaker(name: suspect.name, role: suspect.role, voice: suspect.persona.voice),
                subject: suspect.id,
                facts: facts,
                fallback: arrivalFallback(last, record: record, wronglyAccused: accusedCount),
                allowedNames: allowed
            )
        }
    }

    // MARK: Epilogue (after the verdict)

    /// The rival's comment and the fixer's word on a closed case. `profile` already contains `record`.
    static func epilogue(for record: CaseRecord, profile: DetectiveProfile) -> [CallbackRequest] {
        let previous = profile.records.last(where: { $0.id != record.id && $0.closedAt <= record.closedAt })
        var rivalFacts = [
            CallbackFact(id: "outcome", text: outcomeSentence(record)),
            CallbackFact(id: "lies", text: "The detective broke \(record.liesBroken) of the \(record.liesTotal) lies told in the case."),
            CallbackFact(id: "clues", text: "The detective found \(record.cluesFound) of \(record.cluesTotal) clues."),
        ]
        if let previous {
            rivalFacts.append(CallbackFact(id: "previous", text: "The case before, \(quoted(previous.caseTitle)): \(outcomeSentence(previous))"))
        }
        if profile.solvedStreak >= 2 {
            rivalFacts.append(CallbackFact(id: "streak", text: "That makes \(profile.solvedStreak) solved cases in a row."))
        }
        let rival = CallbackRequest(
            id: "rival-\(record.id.uuidString)",
            slot: .rival,
            speaker: NemesisCast.rival,
            subject: nil,
            facts: rivalFacts,
            fallback: rivalFallback(record, streak: profile.solvedStreak),
            allowedNames: [NemesisCast.rival.name, record.accusedName, record.culpritName]
        )

        let fates = self.fates(for: record)
        let focus = notable(in: record)
        var fixerFacts = fates.map { CallbackFact(id: "fate-\($0.id.rawValue)", text: $0.text) }
        fixerFacts.append(CallbackFact(id: "job", text: "Crane has been paid to tidy up after this case."))
        let fixer = CallbackRequest(
            id: "fixer-\(record.id.uuidString)",
            slot: .fixer,
            speaker: NemesisCast.fixer,
            subject: focus?.id,
            facts: fixerFacts,
            fallback: fixerFallback(focus),
            allowedNames: [NemesisCast.fixer.name] + record.suspects.map(\.name)
        )
        return [rival, fixer]
    }

    /// One line per suspect on what became of them, from their treatment.
    static func fates(for record: CaseRecord) -> [SuspectFate] {
        record.suspects.map { s in
            let text: String = switch s.treatment {
            case .caught: "\(s.name) was taken away by the county police."
            case .wronglyAccused: "\(s.name) was accused in front of everyone, and was innocent."
            case .escaped: "\(s.name) did it, and walked out the front door."
            case .cracked: "\(s.name) was caught in a lie, and it is on the record now."
            case .grilled: "\(s.name) was questioned hard, and has not forgotten it."
            case .ignored: "\(s.name) was never asked a single question."
            case .heard: "\(s.name) was questioned politely and went home."
            }
            return SuspectFate(id: s.id, name: s.name, treatment: s.treatment, text: text)
        }
    }

    /// The suspect the fixer cares most about: the wronged, then the one who got away, then the rest.
    static func notable(in record: CaseRecord) -> SuspectTreatment? {
        let order: [Treatment] = [.wronglyAccused, .escaped, .caught, .cracked, .grilled, .ignored, .heard]
        return record.suspects.min { a, b in
            (order.firstIndex(of: a.treatment) ?? order.count) < (order.firstIndex(of: b.treatment) ?? order.count)
        }
    }

    // MARK: Sentences

    static func outcomeSentence(_ record: CaseRecord) -> String {
        switch record.outcome {
        case .solved:
            "the detective accused \(record.culpritName) and proved it."
        case .rightCulpritWeakCase:
            "the detective accused \(record.culpritName), the right person, but could not prove it."
        case .wrongCulprit:
            "the detective accused \(record.accusedName), but \(record.culpritName) did it."
        }
    }

    private static func arrivalSentence(_ t: SuspectTreatment, record: CaseRecord) -> String {
        switch t.treatment {
        case .caught: "the detective proved you did it."
        case .wronglyAccused: "the detective accused you, and you were innocent."
        case .escaped: "you did it, and the detective blamed \(record.accusedName) instead."
        case .cracked: "the detective broke \(t.liesBroken) of your stories."
        case .grilled: "the detective pressed you with \(t.questions) questions and \(t.presentations) pieces of evidence."
        case .ignored: "the detective never asked you a single question."
        case .heard: "the detective asked you \(t.questions) questions and was civil."
        }
    }

    private static func arrivalFallback(_ t: SuspectTreatment, record: CaseRecord, wronglyAccused: Int) -> String {
        // An old false accusation outweighs whatever happened since.
        if wronglyAccused > 0, t.treatment != .wronglyAccused {
            return "You called me a thief once, in front of everyone, and you were wrong. I keep count, detective."
        }
        // Two lines per treatment, picked by the suspect's ID so a cast does not all say the same thing.
        let variants: [String] = switch t.treatment {
        case .caught: ["You again. You made your case against me last time. I suppose you will try to make another.",
                       "Detective. I would say it is good to see you, but you know better."]
        case .wronglyAccused: ["Last time you accused me in front of everyone, and I was innocent. I have not forgotten.",
                               "Come to accuse me again? You were wrong last time. Be careful tonight."]
        case .escaped: ["Detective. You were so sure it was \(record.accusedName). How is that working out?",
                        "Detective. Still thinking about \(record.accusedName)? I would not, if I were you."]
        case .cracked: ["You caught me out last time. This time I have nothing to hide. Mostly.",
                        "Back again? You broke my story last time. I have had a while to think about that."]
        case .grilled: ["\(t.questions) questions last time. Shall we try for a record tonight?",
                        "You pressed me hard last time, detective. I am still a little sore about it."]
        case .ignored: ["You never said a word to me last time. Perhaps tonight you will ask.",
                        "Oh, you know my name this time? Last time you walked straight past me."]
        case .heard: ["We meet again. You were polite last time. I remember that.",
                      "Detective. You were civil last time. Let us keep it that way."]
        }
        let pick = t.id.rawValue.unicodeScalars.reduce(0) { $0 + Int($1.value) } % variants.count
        return variants[pick]
    }

    private static func rivalFallback(_ record: CaseRecord, streak: Int) -> String {
        switch record.outcome {
        case .solved where streak >= 2:
            "That's \(streak) in a row. I am starting to take you seriously, detective. Don't let it go to your head."
        case .solved:
            "\(record.culpritName), with the proof to back it. I'd have got there first, but well done."
        case .rightCulpritWeakCase:
            "You had \(record.culpritName) and let the case fall apart. The county will have to finish your work."
        case .wrongCulprit:
            "\(record.accusedName)? Really? \(record.culpritName) did it, and you handed them the door."
        }
    }

    private static func fixerFallback(_ focus: SuspectTreatment?) -> String {
        guard let focus else { return "Quiet night, friend. Nothing for me to tidy." }
        return switch focus.treatment {
        case .wronglyAccused: "\(focus.name) will want an apology, friend. I'll see what a favour can buy. You'll owe me."
        case .escaped: "\(focus.name) sends regards. They're very grateful, friend. So am I."
        case .caught: "\(focus.name) asked me to make a few calls. I'm afraid this one's beyond even me."
        case .cracked: "\(focus.name)'s little lie is on the record now. Records can be misplaced, for a price."
        case .grilled: "\(focus.name) didn't enjoy your questions, friend. I'll smooth it over."
        case .ignored, .heard: "Quiet night for \(focus.name). I do like a quiet night."
        }
    }

    private static func quoted(_ s: String) -> String { "\u{201C}\(s)\u{201D}" }
}
