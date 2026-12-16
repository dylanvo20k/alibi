// Features/IntentsWidgets/App/RoutePlanner.swift
// Turns an incoming link (Siri, widget, Spotlight) into the store calls that get the player there.
// Pure, so the rules are tested without a store.
import Foundation

enum RouteStep: Equatable, Sendable {
    case startCase(String)
    case beginInvestigation
    case select(SuspectID)
    case fillDraft(String)
    case examine(EvidenceID)
    case showPeople
}

struct RouteContext: Sendable {
    var phase: GameStore.Phase
    /// The case in play, if any.
    var openCaseID: String?
    var isClosed: Bool
    /// Suspect and evidence ids of the case that will be in play after the route (open or default).
    var suspects: Set<String>
    var evidence: Set<String>
    var defaultCaseID: String
}

enum RoutePlanner {
    static func plan(_ link: AlibiLink, in context: RouteContext) -> [RouteStep] {
        switch link {
        case .board:
            // The home screen already is the board before a case opens; a closed case keeps its verdict.
            return context.phase == .investigation && !context.isClosed ? [.showPeople] : []
        case .ask(let suspect, let question):
            if context.isClosed { return [] }
            var steps = enterInvestigation(context)
            guard context.suspects.contains(suspect) else { return steps + [.showPeople] }
            steps.append(.select(SuspectID(rawValue: suspect)))
            if let question, !question.isEmpty { steps.append(.fillDraft(question)) }
            return steps
        case .evidence(let id):
            if context.isClosed || !context.evidence.contains(id) { return [] }
            return enterInvestigation(context) + [.examine(EvidenceID(rawValue: id))]
        }
    }

    private static func enterInvestigation(_ context: RouteContext) -> [RouteStep] {
        switch context.phase {
        case .home: [.startCase(context.openCaseID ?? context.defaultCaseID), .beginInvestigation]
        case .briefing: [.beginInvestigation]
        case .investigation, .verdict: []
        }
    }
}
