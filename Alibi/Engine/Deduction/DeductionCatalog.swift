import Foundation

/// Loads `<caseID>.deductions.json` from the bundle (`Deductions/` first, then the root, since XcodeGen
/// groups flatten resources). A case without a sidecar simply has no deductions.
struct DeductionCatalog: Sendable {
    private let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    static func resourceName(for caseID: String) -> String { "\(caseID).deductions" }

    func book(for caseID: String) -> DeductionBook {
        let name = Self.resourceName(for: caseID)
        guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Deductions")
            ?? bundle.url(forResource: name, withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let book = try? Self.decode(data),
            book.caseID == caseID
        else { return DeductionBook(caseID: caseID, deductions: []) }
        return book
    }

    static func decode(_ data: Data) throws -> DeductionBook {
        try JSONDecoder().decode(DeductionBook.self, from: data)
    }
}

/// Request for the optional phrasing step. Everything the phraser may say comes from here.
struct DeductionPhraseRequest: Sendable, Hashable {
    var authored: AuthoredDeduction
    /// Plain-text renderings of the two notebook items, for context.
    var inputs: [String]
    var aboutName: String?
}

/// Rewords an authored deduction for the player. Implementations never throw; on any problem they
/// return `nil` and the authored text is used.
protocol DeductionPhrasing: Sendable {
    func phrase(_ request: DeductionPhraseRequest) async -> String?
}

/// The default: the authored sentence, unchanged.
struct AuthoredDeductionPhraser: DeductionPhrasing {
    func phrase(_ request: DeductionPhraseRequest) async -> String? { nil }
}

/// Accepts a model rewording only if it keeps every time and proper name of the authored sentence,
/// introduces no new times, and stays short. Engine-owned, so the model cannot change the facts.
enum DeductionPhraseGuard {
    static let maxCharacters = 220

    static func accept(_ candidate: String, for authored: String) -> String? {
        var text = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("\""), text.hasSuffix("\""), text.count > 2 {
            text = String(text.dropFirst().dropLast())
        }
        guard !text.isEmpty, text.count <= maxCharacters, !text.contains("\n") else { return nil }
        let required = times(in: authored)
        let found = times(in: text)
        guard required.isSubset(of: found), found.isSubset(of: required) else { return nil }
        for name in names(in: authored) where !text.contains(name) { return nil }
        return text
    }

    /// Clock times like "8:20" or "9:05".
    static func times(in text: String) -> Set<String> {
        let pattern = /\b\d{1,2}:\d{2}\b/
        return Set(text.matches(of: pattern).map { String($0.output) })
    }

    /// Capitalised words that are not sentence-initial: "Vance", "Theo", "Bell".
    static func names(in text: String) -> Set<String> {
        let words = text.split(whereSeparator: { !$0.isLetter && $0 != "." && $0 != "'" })
        var result = Set<String>()
        var sentenceStart = true
        for raw in words {
            let word = raw.trimmingCharacters(in: CharacterSet(charactersIn: ".'"))
            defer { sentenceStart = raw.hasSuffix(".") && !honorifics.contains(word) }
            guard let first = word.first, first.isUppercase, !sentenceStart,
                  !honorifics.contains(word), word.count > 1 else { continue }
            result.insert(word)
        }
        return result
    }

    private static let honorifics: Set<String> = ["Dr", "Mr", "Mrs", "Ms"]
}
