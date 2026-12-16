// AI/Scripted/ScriptedMonologue.swift
// The detective's inner voice without the model: hand-written noir lines filled from the brief.
// Must not import FoundationModels.
import Foundation

struct ScriptedMonologue: Monologuing {
    func think(_ brief: MonologueBrief, hintNumber: Int) async -> MonologueThought {
        Self.thought(for: brief, hintNumber: hintNumber)
    }

    static func thought(for brief: MonologueBrief, hintNumber: Int) -> MonologueThought {
        MonologueThought(recap: recap(brief, hintNumber: hintNumber), nudge: nudge(brief.lead),
                         lead: brief.lead, origin: .scripted)
    }

    static func recap(_ brief: MonologueBrief, hintNumber: Int) -> String {
        let openers = [
            "Night was settling in like dust on old glass.",
            "The coffee had gone cold an hour ago. So had the trail, almost.",
            "Third time I'd turned this over. The pieces weren't getting any lighter.",
        ]
        let opener = openers[max(0, hintNumber - 1) % openers.count]
        let evidence = brief.notebook.filter { !$0.contains(" said: ") && !$0.hasPrefix("Noted conflict") }.count
        let statements = brief.notebook.filter { $0.contains(" said: ") }.count
        let conflicts = brief.notebook.filter { $0.hasPrefix("Noted conflict") }.count
        if brief.notebook.isEmpty {
            return "\(opener) My notebook was as empty as a pocket on payday."
        }
        var parts: [String] = []
        if evidence > 0 { parts.append(count(evidence, "piece of evidence", "pieces of evidence")) }
        if statements > 0 { parts.append(count(statements, "statement", "statements")) }
        if conflicts > 0 { parts.append(count(conflicts, "story that didn't fit", "stories that didn't fit")) }
        return "\(opener) The notebook held \(list(parts)). Somewhere in there, something wasn't adding up."
    }

    static func nudge(_ lead: MonologueLead) -> String {
        switch lead {
        case .firstLook:
            "Nobody solves anything standing in the doorway. Look around. Touch the brass. Take what the room gives you."
        case .confront(_, let name, let story, let item):
            "\(name) told me \"\(story)\" Funny thing, the \(item) tells it different. Time to put it on the table in front of \(surname(name))."
        case .compare(let first, let second):
            "\(capitalized(first)) and \(second) can't both be right. Lay them side by side in the notebook and see which one blinks."
        case .pin(_, let name, let topic):
            "\(surname(name)) sang a different tune about \(topic). A tune like that is worth writing down. Pin it before it fades."
        case .probe(_, let name, let topic, let item):
            "The \(item) has something to say about \(topic). Nobody's asked \(surname(name)) about that yet. Maybe I should."
        case .meet(_, let name):
            "\(name) hasn't said a word to me all night. Quiet ones keep the best secrets."
        case .search(let found, let total):
            "\(found) of \(total) pieces of evidence in my pocket. The rest is still out there, waiting in the corners."
        case .decide:
            "The notebook's as full as it's going to get. Read it once more, then name a name and make it stick."
        }
    }

    /// "Dr. Imogen Vance" -> "Vance", for the second mention in a line.
    static func surname(_ name: String) -> String {
        name.split(separator: " ").last.map(String.init) ?? name
    }

    private static func count(_ n: Int, _ one: String, _ many: String) -> String {
        let words = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight"]
        let number = n < words.count ? words[n] : "\(n)"
        return "\(number) \(n == 1 ? one : many)"
    }

    private static func list(_ parts: [String]) -> String {
        switch parts.count {
        case 0: ""
        case 1: parts[0]
        case 2: "\(parts[0]) and \(parts[1])"
        default: parts.dropLast().joined(separator: ", ") + " and " + parts[parts.count - 1]
        }
    }

    private static func capitalized(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}
