// Features/LiveActivity/Shared/CaseActivityModel.swift
// What the Lock Screen and Dynamic Island show for a case in progress, and the link back into it.
// Compiled into the app and the widget extension, so it imports only Foundation and uses no game types.
import Foundation

/// Where the case stands, as the Live Activity tells it.
enum CaseActivityStatus: String, Codable, Sendable, Hashable {
    case investigating
    case accusing
    case solved
    case weakCase
    case wrongSuspect

    var isClosed: Bool {
        switch self {
        case .investigating, .accusing: false
        case .solved, .weakCase, .wrongSuspect: true
        }
    }

    var headline: String {
        switch self {
        case .investigating: "Investigating"
        case .accusing: "Naming a suspect"
        case .solved: "Case solved"
        case .weakCase: "Right suspect, thin case"
        case .wrongSuspect: "Wrong suspect"
        }
    }
}

/// The dynamic part of the Live Activity. Kept small: the system caps the payload at 4 KB.
struct CaseActivityState: Codable, Sendable, Hashable {
    var status: CaseActivityStatus
    var suspectsQuestioned: Int
    var suspectCount: Int
    var evidenceFound: Int
    var evidenceTotal: Int
    var questionsLeft: Int
    var questionsTotal: Int
    var contradictions: Int
    var liesBroken: Int
    /// The suspect who spoke last, and the start of what they said.
    var lastSpeaker: String?
    var lastSpeakerID: String?
    var lastLine: String?

    static let lastLineLimit = 90

    /// 0...1, how much of the question budget is spent.
    var questionsSpentFraction: Double {
        guard questionsTotal > 0 else { return 0 }
        return min(1, max(0, Double(questionsTotal - questionsLeft) / Double(questionsTotal)))
    }

    /// Shortens a reply to fit one or two lines, cutting at a word boundary.
    static func clip(_ text: String, limit: Int = lastLineLimit) -> String {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard flat.count > limit else { return flat }
        let head = flat.prefix(limit)
        let cut = head.lastIndex(of: " ").map { head[..<$0] } ?? head
        let trimmed = cut.trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters))
        return trimmed + "\u{2026}"
    }
}

/// `alibi://case/<case id>[/suspect/<suspect id>]`: the Live Activity's tap target.
struct CaseActivityLink: Hashable, Sendable {
    static let scheme = "alibi"

    var caseID: String
    var suspectID: String?

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = "case"
        var path = "/" + Self.escape(caseID)
        if let suspectID { path += "/suspect/" + Self.escape(suspectID) }
        components.percentEncodedPath = path
        return components.url ?? URL(string: "\(Self.scheme)://case")!
    }

    init(caseID: String, suspectID: String? = nil) {
        self.caseID = caseID
        self.suspectID = suspectID
    }

    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, url.host()?.lowercased() == "case" else { return nil }
        let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? ""
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
            .map { String($0).removingPercentEncoding ?? String($0) }
        guard let first = parts.first, !first.isEmpty else { return nil }
        caseID = first
        if parts.count == 3, parts[1] == "suspect", !parts[2].isEmpty {
            suspectID = parts[2]
        } else if parts.count == 1 {
            suspectID = nil
        } else {
            return nil
        }
    }

    private static func escape(_ part: String) -> String {
        part.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? part
    }
}
