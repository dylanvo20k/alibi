// AI/Scripted/VisitorAside.swift
// SF2 Face to Face: the visitor's one short line after the host's story gives way. The line may restate only
// the claim being used. This file holds the seam, the authored template and the acceptance rules shared by
// the scripted and live editions. Must not import FoundationModels.
import Foundation

/// Speaks the visitor's aside. Emits cumulative `.partial` text and one `.final` whose reply is never
/// pinnable, serves no claims and costs no question. Throws only on cancellation.
protocol AsideSpeaking: Sendable {
    func aside(_ request: AsideRequest) -> AsyncThrowingStream<InterrogationEvent, Error>
}

/// What an aside is about: who speaks, to whom, the one claim they may restate, and the speaker's stance.
struct AsideRequest: Sendable {
    var visitor: Suspect
    var host: Suspect
    var claim: Claim
    var stance: PressureStance = .steady
}

enum AsideComposer {
    /// An aside longer than this is rejected (the line is a beat, not a speech).
    static let maxWords = 32
    static let maxCharacters = 220

    /// The authored line: a short lead in the visitor's stance, then the claim's own words.
    static func fallback(for request: AsideRequest) -> String {
        let lead = lead(for: request.stance, seed: request.claim.id.rawValue)
        return lead + " " + restatement(of: request.claim.text)
    }

    static func lead(for stance: PressureStance, seed: String) -> String {
        let options: [String] = switch stance {
        case .steady: ["As I told the detective:", "I'll say it again:"]
        case .chatty: ["I'm only telling it the way I saw it:", "I'm sorry, but it's what I saw:"]
        case .guarded: ["I said it once and I'll say it again:", "Don't look at me like that. I said it:"]
        case .cornered: ["Fine. I'll say it again:", "I'm not taking it back:"]
        }
        let index = seed.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % options.count
        return options[index]
    }

    /// The claim, cut to its first sentence when it is long. Abbreviations such as "Mr." do not end a sentence.
    static func restatement(of text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let sentences = self.sentences(in: trimmed)
        let words = trimmed.split(whereSeparator: \.isWhitespace).count
        if sentences.count <= 1 || words <= 16 { return trimmed }
        return sentences[0]
    }

    static let abbreviations: Set<String> = ["mr", "mrs", "ms", "dr", "st", "prof", "no", "mt"]

    static func sentences(in text: String) -> [String] {
        var result: [String] = []
        var current = ""
        let characters = Array(text)
        for (i, ch) in characters.enumerated() {
            current.append(ch)
            guard ".!?".contains(ch) else { continue }
            let atEnd = i + 1 == characters.count
            let nextIsSpace = !atEnd && characters[i + 1].isWhitespace
            guard atEnd || nextIsSpace else { continue }
            if ch == "." {
                let lastWord = current.dropLast().split(whereSeparator: { $0.isWhitespace }).last.map(String.init) ?? ""
                if abbreviations.contains(lastWord.lowercased()) { continue }
            }
            result.append(current.trimmingCharacters(in: .whitespaces))
            current = ""
        }
        let tail = current.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { result.append(tail) }
        return result
    }

    /// Terms an aside may mention: the claim and the two characters' names and roles. Nothing else.
    static func allowedTerms(for request: AsideRequest) -> Set<String> {
        var allowed: Set<String> = [request.claim.text, request.visitor.name, request.visitor.role,
                                    request.host.name, request.host.role]
        allowed.formUnion(CaseVocabulary.nameTerms(request.visitor.name))
        allowed.formUnion(CaseVocabulary.nameTerms(request.host.name))
        return allowed
    }

    /// True when `text` is short and mentions no time or case entity outside the claim and the two names.
    static func accepts(_ text: String, for request: AsideRequest, caseEntities: Set<String>) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxCharacters,
              trimmed.split(whereSeparator: \.isWhitespace).count <= maxWords
        else { return false }
        return ClaimGuard().violations(in: trimmed, allowed: allowedTerms(for: request),
                                       caseEntities: caseEntities) == nil
    }

    static func reply(_ text: String, for request: AsideRequest, origin: ReplyOrigin) -> SuspectReply {
        SuspectReply(text: text, claims: [], brokeMemories: [], origin: origin,
                     countsAgainstLimit: false, isPinnable: false)
    }
}

/// The scripted edition: the authored line, streamed word by word.
struct ScriptedAside: AsideSpeaking {
    var wordDelay: Duration = .milliseconds(45)

    func aside(_ request: AsideRequest) -> AsyncThrowingStream<InterrogationEvent, Error> {
        let reply = AsideComposer.reply(AsideComposer.fallback(for: request), for: request, origin: .scripted)
        let delay = wordDelay
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await ScriptedStreamer.stream(reply, wordDelay: delay, into: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
