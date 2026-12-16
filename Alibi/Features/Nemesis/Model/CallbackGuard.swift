// Features/Nemesis/Model/CallbackGuard.swift
// Checks a model-written callback against the facts it was given. A line that names someone it may not,
// quotes a number the facts never mention, or is empty or too long is rejected, and the scripted line is used.
import Foundation

/// A finished callback line.
struct CallbackLine: Codable, Sendable, Hashable {
    var text: String
    var isModelWritten: Bool
}

/// Writes callback lines. Implementations never throw: on any failure they return the request's fallback.
protocol CallbackWriting: Sendable {
    func prewarm() async
    func write(_ request: CallbackRequest, knownNames: [String]) async -> CallbackLine
}

/// Always the planner's scripted line. Used when the model is unavailable, and in tests.
struct ScriptedCallbackWriter: CallbackWriting {
    func prewarm() async {}
    func write(_ request: CallbackRequest, knownNames: [String]) async -> CallbackLine {
        CallbackLine(text: request.fallback, isModelWritten: false)
    }
}

enum CallbackGuard {
    static let minimumCharacters = 8
    static let maximumCharacters = 280

    enum Rejection: Error, Equatable, Sendable {
        case empty
        case tooLong
        case foreignName(String)
        case ungroundedNumber(String)
        case breaksCharacter
    }

    /// The cleaned line, or why it was rejected.
    static func check(_ raw: String, request: CallbackRequest, knownNames: [String]) -> Result<String, Rejection> {
        let line = clean(raw)
        guard line.count >= minimumCharacters else { return .failure(.empty) }
        guard line.count <= maximumCharacters else { return .failure(.tooLong) }

        let lowered = line.lowercased()
        for phrase in ["language model", "as an ai", "i cannot", "i can't help", "the facts", "the prompt"]
        where lowered.contains(phrase) {
            return .failure(.breaksCharacter)
        }

        let words = Set(wordTokens(line))
        let allowed = Set(request.allowedNames.flatMap(nameTokens))
        for name in knownNames + NemesisCast.all.map(\.name) {
            for token in nameTokens(name) where !allowed.contains(token) && words.contains(token) {
                return .failure(.foreignName(token))
            }
        }

        let groundedNumbers = Set(request.facts.flatMap { numbers(in: $0.text) } + numbers(in: request.fallback))
        for number in numbers(in: line) where !groundedNumbers.contains(number) {
            return .failure(.ungroundedNumber(number))
        }
        return .success(line)
    }

    static func accept(_ raw: String, request: CallbackRequest, knownNames: [String]) -> String? {
        if case .success(let line) = check(raw, request: request, knownNames: knownNames) { return line }
        return nil
    }

    // MARK: Tokens

    /// Trims whitespace and wrapping quotes; collapses inner whitespace.
    static func clean(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let quotes: Set<Character> = ["\"", "\u{201C}", "\u{201D}", "'"]
        while let first = s.first, let last = s.last, s.count >= 2, quotes.contains(first), quotes.contains(last) {
            s = String(s.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The distinctive parts of a name, lowercased: "Dr. Imogen Vance" gives "imogen" and "vance".
    /// Short forms from the cast are included.
    static func nameTokens(_ name: String) -> [String] {
        let titles: Set<String> = ["dr", "mr", "mrs", "ms", "miss", "sir", "inspector", "detective", "the", "of"]
        var parts = wordTokens(name).filter { $0.count >= 3 && !titles.contains($0) }
        if let short = NemesisCast.shortNames[name] { parts.append(contentsOf: wordTokens(short)) }
        return parts
    }

    static func wordTokens(_ s: String) -> [String] {
        s.lowercased().split { !$0.isLetter }.map(String.init)
    }

    static func numbers(in s: String) -> [String] {
        // "one" is left out: "no one" and "this one" are not counts.
        var found = s.split { !$0.isNumber }.map(String.init)
        let words = ["two": "2", "three": "3", "four": "4", "five": "5", "six": "6",
                     "seven": "7", "eight": "8", "nine": "9", "ten": "10"]
        for word in wordTokens(s) { if let digit = words[word] { found.append(digit) } }
        return found
    }
}
