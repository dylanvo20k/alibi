// Features/IntentsWidgets/Board/AlibiLink.swift
// The app's deep links: widget taps, Spotlight results and Siri all arrive as one of these.
// alibi://board                         open the case board
// alibi://ask?suspect=park&q=Where...   question a suspect, with the question typed in
// alibi://evidence/till-log             examine a piece of evidence
import Foundation

enum AlibiLink: Equatable, Sendable {
    case board
    case ask(suspect: String, question: String?)
    case evidence(String)

    static let scheme = "alibi"
    static let questionLimit = 200

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .board:
            components.host = "board"
        case .ask(let suspect, let question):
            components.host = "ask"
            var items = [URLQueryItem(name: "suspect", value: suspect)]
            if let question, !question.isEmpty { items.append(URLQueryItem(name: "q", value: question)) }
            components.queryItems = items
        case .evidence(let id):
            components.host = "evidence"
            components.path = "/" + id
        }
        return components.url ?? URL(string: "alibi://board")!
    }

    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        let items = components.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        switch components.host?.lowercased() {
        case "board", nil:
            self = .board
        case "ask":
            guard let suspect = value("suspect"), Self.isIdentifier(suspect) else { return nil }
            let question = value("q").map { String($0.prefix(Self.questionLimit)) }
            self = .ask(suspect: suspect.lowercased(), question: question?.isEmpty == true ? nil : question)
        case "evidence":
            let id = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard Self.isIdentifier(id) else { return nil }
            self = .evidence(id.lowercased())
        default:
            return nil
        }
    }

    /// Case ids are short lowercase slugs; anything else is rejected rather than passed on.
    static func isIdentifier(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 64
            && text.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }
    }
}
