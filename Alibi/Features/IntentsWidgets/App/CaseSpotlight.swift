// Features/IntentsWidgets/App/CaseSpotlight.swift
// Case files in Spotlight: the case, its suspects, and the clues the player has taken. Each item's
// identifier is an `alibi://` link, so tapping a result routes like a widget tap.
import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

struct SpotlightEntry: Equatable, Sendable {
    var id: String
    var title: String
    var detail: String
    var keywords: [String]
}

enum CaseSpotlight {
    static func domain(for caseID: String) -> String { "case.\(caseID)" }

    /// Only what the player could already read: the briefing, names and roles, and taken evidence.
    static func entries(caseFile: CaseFile, board: CaseBoardSnapshot, collected: [EvidenceID]) -> [SpotlightEntry] {
        let caseKeywords = ["alibi", "case", "detective", caseFile.title]
        var result: [SpotlightEntry] = []
        let progress = board.stage == .noCase ? "" : " · " + [board.headline, board.evidenceLine]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        result.append(SpotlightEntry(id: AlibiLink.board.url.absoluteString,
                                     title: "Case file: \(caseFile.title)",
                                     detail: String(caseFile.briefing.prefix(160)) + progress,
                                     keywords: caseKeywords + ["case file", "board"]))
        for suspect in caseFile.suspects {
            let card = board.suspects.first { $0.id == suspect.id.rawValue }
            let status = card.map { " · \($0.statusText)" } ?? ""
            result.append(SpotlightEntry(id: AlibiLink.ask(suspect: suspect.id.rawValue, question: nil).url.absoluteString,
                                         title: suspect.name,
                                         detail: "\(suspect.role) · \(caseFile.title)\(status)",
                                         keywords: caseKeywords + ["suspect"] + SuspectDirectory.nicknames(for: suspect.name)))
        }
        for id in collected {
            guard let item = caseFile.evidence.first(where: { $0.id == id }) else { continue }
            result.append(SpotlightEntry(id: AlibiLink.evidence(id.rawValue).url.absoluteString,
                                         title: item.title,
                                         detail: "Clue · \(caseFile.title) · \(item.detail)",
                                         keywords: caseKeywords + ["clue", "evidence"]))
        }
        return result
    }

    static func collectedEvidence(in state: GameState?) -> [EvidenceID] {
        state?.notebook.compactMap { entry in
            if case .evidence(let id) = entry.content { return id }
            return nil
        } ?? []
    }

    /// Replaces everything indexed for the case with `entries`.
    static func index(_ entries: [SpotlightEntry], caseID: String) async {
        let domain = domain(for: caseID)
        let items = entries.map { entry in
            let attributes = CSSearchableItemAttributeSet(contentType: .text)
            attributes.title = entry.title
            attributes.contentDescription = entry.detail
            attributes.keywords = entry.keywords
            return CSSearchableItem(uniqueIdentifier: entry.id, domainIdentifier: domain, attributeSet: attributes)
        }
        let index = CSSearchableIndex.default()
        try? await index.deleteSearchableItems(withDomainIdentifiers: [domain])
        try? await index.indexSearchableItems(items)
    }

    /// The link behind a tapped Spotlight result, if it is one of ours.
    static func link(from activity: NSUserActivity) -> AlibiLink? {
        guard activity.activityType == CSSearchableItemActionType,
              let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
              let url = URL(string: id)
        else { return nil }
        return AlibiLink(url: url)
    }
}
