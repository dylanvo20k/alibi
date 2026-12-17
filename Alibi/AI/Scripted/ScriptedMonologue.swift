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
        case .lookAgain:
            "This place hasn't given up everything it's holding. Something's still sitting in a corner, waiting for me."
        case .unasked:
            "Somebody in this house hasn't been asked the right question yet. The answers are only as good as the asking."
        case .doesNotSquare:
            "Something in my pocket doesn't square with a story going around tonight. One of them has to give."
        case .worthKeeping:
            "Somebody said something worth keeping, and I let it float off into the smoke. It belongs in the notebook."
        case .enoughToClose:
            "The pieces might already be on the table. Maybe it's time I stopped collecting and started deciding."
        case .stuck:
            "Nobody here is going to tell me anything new tonight. The notebook's what I've got. Read it, then make the call."
        case .searchRoom(let room):
            if let room { "The \(room) isn't done with me. I'd go over it again, slower this time." }
            else { "The rooms aren't done with me. I'd go over them again, slower this time." }
        case .talkTo(_, let name):
            "\(name) knows more than they've let on. Time I pulled up a chair across from \(surname(name))."
        case .pressOn(_, let name, let topic):
            "\(surname(name))'s story about \(topic) has a crack in it, and something in my notebook fits that crack."
        case .pinFrom(_, let name, let topic):
            "What \(surname(name)) told me about \(topic) is worth more than I gave it credit for. Pin it before it fades."
        case .reviewAndDecide(let items):
            "\(MonologuePlanner.capitalizedFirst(MonologuePlanner.theList(items))). Lay them side by side and they tell one story. Time to read it."
        case .take(let item, let room):
            if let room { "The \(item) is in the \(room). It belongs in my pocket, not on the furniture." }
            else { "The \(item) is out there somewhere. It belongs in my pocket, not on the furniture." }
        case .ask(_, let name, let topic):
            "Ask \(name) about \(topic). Plain question, plain words, and watch the hands."
        case .confront(_, let name, let story, let item):
            if let story {
                "\(name) told me \"\(story)\" Funny thing, the \(item) tells it different. Time to put it on the table in front of \(surname(name))."
            } else {
                "The \(item) and \(name) need to meet. Put it on the table in front of \(surname(name)) and see what gives."
            }
        case .pin(_, let name, let topic):
            "\(surname(name)) sang a different tune about \(topic). Pin that statement to the notebook, word for word."
        case .warmUp(_, let name, let approach):
            switch approach {
            case .warm: "\(name) won't open up to a hard voice. Go gentler with \(surname(name)), and let the trust come."
            case .pressing: "\(name) only talks when the walls close in. Lean on \(surname(name)) harder."
            case .neutral: "\(name) answers plain questions best. Keep asking \(surname(name)), steady and level."
            }
        case .accuse(_, let name, let cite):
            "It's \(name). Name \(surname(name)), and lay down \(MonologuePlanner.theList(cite)). That's the whole of it."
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

    private static func list(_ parts: [String]) -> String { MonologuePlanner.list(parts) }
}
