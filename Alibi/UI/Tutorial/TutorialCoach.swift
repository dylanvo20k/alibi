// UI/Tutorial/TutorialCoach.swift
// The tutorial built into case 1 (PLAN-GAME 1.6): which coach step is current, what it says and what it
// points at. Pure. Texts are built from the case (its evidence titles and topic labels), never from one case's
// names, so any case marked `meta.isTutorial` gets a working tutorial.
import Foundation

enum TutorialStep: String, CaseIterable, Codable, Sendable {
    case lookAround, take, findRest, meetSuspect, ask, tell, present, pin, accuse
}

/// What the player has done so far in this case. Every field only grows (latched), so a step never comes
/// back once it is done.
struct TutorialFacts: Codable, Hashable, Sendable {
    var examined = false
    var taken = 0
    var selectedSuspect = false
    var replies = 0
    /// A suspect was shown nervous (the tell) at least once.
    var sawNervous = false
    /// The reply count when the tell step first showed. It shows once, until the next reply.
    var tellShownAt: Int?
    var brokeStory = false
    var pins = 0
    var accusationOpened = false

    /// Keeps the larger of each field.
    mutating func merge(_ other: TutorialFacts) {
        examined = examined || other.examined
        taken = max(taken, other.taken)
        selectedSuspect = selectedSuspect || other.selectedSuspect
        replies = max(replies, other.replies)
        sawNervous = sawNervous || other.sawNervous
        tellShownAt = tellShownAt ?? other.tellShownAt
        brokeStory = brokeStory || other.brokeStory
        pins = max(pins, other.pins)
        accusationOpened = accusationOpened || other.accusationOpened
    }
}

/// A question the `ask` step offers to put in the field.
struct CoachSuggestion: Hashable, Sendable, Identifiable {
    var text: String
    var id: String { text }
}

enum TutorialCoach {
    /// The player is not held at `findRest`: it ends after this many items, not all of them.
    static let findRestTarget = 3

    /// The current step, or nil when the tutorial has nothing to say.
    static func step(facts: TutorialFacts, caseFile: CaseFile?, enabled: Bool) -> TutorialStep? {
        guard enabled, let caseFile, caseFile.meta.isTutorial else { return nil }
        if facts.accusationOpened { return nil }
        // The tell interrupts once, while someone looks uneasy and before any story has broken.
        if facts.sawNervous, !facts.brokeStory, facts.replies > 0,
           facts.tellShownAt == nil || facts.tellShownAt == facts.replies { return .tell }
        if !facts.examined && facts.taken == 0 { return .lookAround }
        if facts.taken == 0 { return .take }
        let target = min(findRestTarget, caseFile.evidence.count)
        if facts.taken < target { return .findRest }
        if !facts.selectedSuspect { return .meetSuspect }
        if facts.replies == 0 { return .ask }
        if !facts.brokeStory { return .present }
        if facts.pins == 0 { return .pin }
        return .accuse
    }

    /// The coach line for a step.
    static func line(for step: TutorialStep, caseFile: CaseFile, facts: TutorialFacts) -> String {
        switch step {
        case .lookAround:
            guard let first = caseFile.evidence.first else { return "Tap anything that glints to look closer." }
            return "Tap \(article(first.title)) to look closer."
        case .take:
            return "Take it. It goes in your notebook."
        case .findRest:
            let left = max(caseFile.evidence.count - facts.taken, 0)
            return left == 1 ? "One more thing is waiting to be found."
                             : "\(spelled(left).capitalizedFirst) more things are waiting to be found."
        case .meetSuspect:
            return "Tap someone to talk."
        case .ask:
            return "Ask where they were."
        case .tell:
            return "Someone looks uneasy. Something in your notebook worries them."
        case .present:
            return "Show them something from your notebook that doesn't fit their story."
        case .pin:
            return "Keep that statement. Long-press it."
        case .accuse:
            return "Ready? Name who did it and cite your proof."
        }
    }

    /// Two questions for the `ask` step, built from the case's topic labels.
    static func suggestions(for step: TutorialStep, caseFile: CaseFile) -> [CoachSuggestion] {
        guard step == .ask else { return [] }
        var result = [CoachSuggestion(text: "Where were you this evening?")]
        let where_ = caseFile.topics.first?.id
        if let topic = caseFile.topics.first(where: { $0.id != where_ && !$0.label.isEmpty }) {
            result.append(CoachSuggestion(text: "What can you tell me about \(article(topic.label))?"))
        }
        return result
    }

    /// What the step points at in the diorama.
    static func target(for step: TutorialStep, caseFile: CaseFile, facts: TutorialFacts,
                       hasTaken: (EvidenceID) -> Bool) -> SceneTarget? {
        switch step {
        case .lookAround, .take:
            return caseFile.evidence.first.map { .evidence($0.id) }
        case .findRest:
            return caseFile.evidence.first { !hasTaken($0.id) }.map { .evidence($0.id) }
        case .meetSuspect:
            return caseFile.suspects.first.map { .suspect($0.id) }
        case .ask, .tell, .present, .pin, .accuse:
            return nil
        }
    }

    /// "the display case" from "Display case"; keeps titles that already start with an article or a capital name.
    static func article(_ title: String) -> String {
        let lowered = title.prefix(1).lowercased() + title.dropFirst()
        if ["the ", "a ", "an "].contains(where: { lowered.hasPrefix($0) }) { return lowered }
        // A proper name ("Halvard's ledger", "The 8:30 toast" handled above) keeps its capital.
        let firstWord = title.split(separator: " ").first.map(String.init) ?? ""
        if firstWord.contains("'") || firstWord.contains("\u{2019}") { return title }
        return "the " + lowered
    }

    static func spelled(_ number: Int) -> String {
        let words = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
        return number < words.count ? words[number] : "\(number)"
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
