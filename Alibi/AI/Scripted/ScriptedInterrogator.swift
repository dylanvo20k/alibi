// AI/Scripted/ScriptedInterrogator.swift
// Replies are built only from engine claims and authored lines, so they are byte-for-byte
// deterministic for a given move sequence. Must not import FoundationModels.
import Foundation

actor ScriptedInterrogator: Interrogating {
    private let suspect: Suspect
    private let mind: SuspectMind
    private let wordDelay: Duration
    private var openerIndex = 0
    /// Pressure and rapport: changes only the wrapping around the claims (Features/Pressure).
    private var stance: PressureStance = .steady
    private var flavorIndex = 0

    init(suspect: Suspect, mind: SuspectMind, wordDelay: Duration) {
        self.suspect = suspect
        self.mind = mind
        self.wordDelay = wordDelay
    }

    func prewarm() async {}

    func setStance(_ stance: PressureStance) {
        self.stance = stance
    }

    nonisolated func ask(_ move: PlayerMove) -> AsyncThrowingStream<InterrogationEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let reply = await self.reply(to: move)
                    try await ScriptedStreamer.stream(reply, wordDelay: self.wordDelay, into: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Runs the move against the mind exactly once and returns the full reply.
    private func reply(to move: PlayerMove) async -> SuspectReply {
        switch move {
        case .question(let text):
            await mind.beginTurn()
            let claims = await mind.recall(matching: text)
            let served = await mind.endTurn()
            guard !claims.isEmpty else {
                let line = PressureVoice.scriptedEmpty(stance: stance, line: suspect.fallbackLines.dontKnow,
                                                       index: nextFlavor())
                return SuspectReply(text: line, claims: [], brokeMemories: [],
                                    origin: .scripted, countsAgainstLimit: true, isPinnable: false)
            }
            let body = claims.map(\.text).joined(separator: " ")
            let opener = PressureVoice.usesOpener(stance) ? nextOpener() : nil
            let text = PressureVoice.scriptedAnswer(stance: stance, opener: opener, body: body, index: nextFlavor())
            return SuspectReply(text: text, claims: served.isEmpty ? claims.map(\.id) : served,
                                brokeMemories: [], origin: .scripted, countsAgainstLimit: true, isPinnable: true)

        case .present(let proof, _, _):
            await mind.beginTurn()
            let result = await mind.present(proof)
            let served = await mind.endTurn()
            switch result {
            case .broke(let admissions) where !admissions.isEmpty:
                var memories: [MemoryID] = []
                for claim in admissions where !memories.contains(claim.memory) {
                    memories.append(claim.memory)
                }
                return SuspectReply(text: admissions.map(\.text).joined(separator: " "),
                                    claims: served.isEmpty ? admissions.map(\.id) : served,
                                    brokeMemories: memories, origin: .scripted,
                                    countsAgainstLimit: true, isPinnable: true)
            case .broke, .noEffect:
                return SuspectReply(text: suspect.fallbackLines.noEffect, claims: [], brokeMemories: [],
                                    origin: .scripted, countsAgainstLimit: true, isPinnable: false)
            }
        }
    }

    private func nextFlavor() -> Int {
        guard stance != .steady else { return 0 }
        defer { flavorIndex += 1 }
        return flavorIndex
    }

    private func nextOpener() -> String? {
        let openers = suspect.persona.openers
        guard !openers.isEmpty else { return nil }
        defer { openerIndex += 1 }
        return openers[openerIndex % openers.count]
    }
}

extension ScriptedInterrogator: StanceReceiving {}

/// Pure text helpers, separated for testing.
enum ScriptedReplyComposer {
    static func join(opener: String?, body: String) -> String {
        let body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var opener = opener?.trimmingCharacters(in: .whitespacesAndNewlines), !opener.isEmpty else {
            return body
        }
        guard !body.isEmpty else { return opener }
        for ellipsis in ["...", "\u{2026}"] where opener.hasSuffix(ellipsis) {
            opener = String(opener.dropLast(ellipsis.count)).trimmingCharacters(in: .whitespaces)
            if !opener.hasSuffix(",") { opener += "," }
        }
        guard opener.hasSuffix(",") else { return opener + " " + body }
        // Lowercase only common sentence starters, never names or "I".
        let firstWord = body.prefix { $0.isLetter || $0 == "'" || $0 == "\u{2019}" }.lowercased()
        guard lowercasableStarters.contains(firstWord) else { return opener + " " + body }
        return opener + " " + body.prefix(1).lowercased() + body.dropFirst()
    }

    private static let lowercasableStarters: Set<String> = [
        "a", "after", "all", "an", "and", "around", "as", "at", "before", "but", "by", "during",
        "every", "everyone", "for", "from", "he", "he's", "her", "his", "if", "in", "it", "it's",
        "just", "my", "no", "nobody", "not", "nothing", "of", "on", "once", "one", "our", "she",
        "she's", "right", "since", "so", "some", "someone", "that", "that's", "the", "then", "there", "there's",
        "they", "this", "to", "we", "we're", "what", "when", "while", "yes", "you",
    ]

    /// Words split on single spaces; each partial is the cumulative prefix, so the last partial
    /// equals the final text byte for byte.
    static func partials(of text: String) -> [String] {
        let words = text.split(separator: " ", omittingEmptySubsequences: false)
        var result: [String] = []
        result.reserveCapacity(words.count)
        var current = ""
        for (index, word) in words.enumerated() {
            if index > 0 { current += " " }
            current += word
            result.append(current)
        }
        return result
    }
}

enum ScriptedStreamer {
    static func stream(_ reply: SuspectReply, wordDelay: Duration,
                       into continuation: AsyncThrowingStream<InterrogationEvent, Error>.Continuation) async throws {
        for (index, partial) in ScriptedReplyComposer.partials(of: reply.text).enumerated() {
            if index > 0 {
                if wordDelay > .zero {
                    try await Task.sleep(for: wordDelay)
                } else {
                    try Task.checkCancellation()
                }
            }
            continuation.yield(.partial(partial))
        }
        try Task.checkCancellation()
        continuation.yield(.final(reply))
    }
}
