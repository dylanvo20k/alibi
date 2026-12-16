// Features/Pressure/ToneClassifier.swift
// Reads the tone of the detective's words. The live edition asks the on-device model (AI/Live) and falls
// back to this keyword reader, which is also the scripted edition and what tests use. Pure Foundation.
import Foundation

protocol ToneClassifying: Sendable {
    func prewarm() async
    /// Never throws; implementations fall back to `HeuristicToneClassifier`.
    func classify(_ text: String) async -> QuestionTone
}

/// A provider that can read tone with something better than keywords (the live model).
protocol ToneClassifierProviding {
    func makeToneClassifier() -> any ToneClassifying
}

/// An interrogator whose voice follows the suspect's stance. Disclosure is unaffected.
protocol StanceReceiving: Sendable {
    func setStance(_ stance: PressureStance) async
}

struct HeuristicToneClassifier: ToneClassifying {
    func prewarm() async {}

    func classify(_ text: String) async -> QuestionTone { Self.tone(of: text) }

    static func tone(of text: String) -> QuestionTone {
        let s = score(text)
        if s.threat > 0 { return .threatening }
        if s.accusation > 0, s.accusation >= s.friendly { return .accusatory }
        if s.friendly > 0 { return .friendly }
        return .neutral
    }

    struct Score: Hashable, Sendable {
        var friendly = 0
        var accusation = 0
        var threat = 0
    }

    static func score(_ text: String) -> Score {
        let words = text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .split { !($0.isLetter || $0.isNumber || $0 == "'") }
            .map(String.init)
        let padded = " " + words.joined(separator: " ") + " "
        func count(_ phrases: [String]) -> Int {
            phrases.reduce(0) { $0 + (padded.contains(" \($1) ") ? 1 : 0) }
        }
        var s = Score()
        s.friendly = count(friendlyPhrases)
        s.accusation = count(accusingPhrases)
        s.threat = count(threatPhrases)

        // Shouting: two or more exclamation marks, or several words in capitals.
        let bangs = text.filter { $0 == "!" }.count
        let capitals = text.split(separator: " ").filter { word in
            let letters = word.filter(\.isLetter)
            return letters.count >= 3 && letters.allSatisfy(\.isUppercase)
        }.count
        if bangs >= 2 || capitals >= 2 { s.accusation += 1 }
        return s
    }

    static let friendlyPhrases = [
        "please", "thank you", "thanks", "appreciate", "sorry", "if you don't mind", "kindly", "lovely",
        "take your time", "no rush", "help me", "grateful", "would you mind", "i understand",
        "must have been hard", "are you alright", "are you okay", "how are you", "kind of you", "wonderful",
    ]

    static let accusingPhrases = [
        "liar", "lying", "lied", "you're lying", "stop lying", "admit it", "confess", "you took",
        "you stole", "you did it", "you did this", "thief", "guilty", "i don't believe", "don't believe you",
        "nonsense", "convenient", "suspicious", "hiding something", "you're hiding", "cover up", "covering",
        "come on", "rubbish", "don't lie", "do not lie", "really expect", "nice try", "you know something", "story doesn't",
        "doesn't add up", "explain yourself",
    ]

    static let threatPhrases = [
        "or else", "you'll regret", "regret this", "lock you up", "arrest", "arrested", "jail", "prison",
        "last chance", "consequences", "i'll make you", "make you talk", "don't make me", "or i'll",
        "you'd better", "better start talking", "better talk", "get hurt", "ruin you", "destroy you",
        "pay for this", "tell me now", "i'm warning you", "warning you",
    ]
}
