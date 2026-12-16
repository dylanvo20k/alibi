// Features/LiveActivity/CaseActivityProgress.swift
// Pure: turns the engine's game state into what the Live Activity shows, and decides when to start,
// update or end the activity. The engine stays the only source of truth; this only reads it.
import Foundation

extension CaseActivityState {
    /// The activity's view of a case. `accusing` is true while the accusation sheet is open;
    /// `lastSpeaker` is the suspect whose reply arrived most recently, if known.
    static func make(caseFile: CaseFile, state: GameState, accusing: Bool = false,
                     lastSpeaker: SuspectID? = nil) -> CaseActivityState {
        let suspects = caseFile.suspects
        var questioned = 0
        var broken = Set<MemoryID>()
        for suspect in suspects {
            let messages = state.transcripts[suspect.id] ?? []
            var replied = false
            for message in messages {
                guard case .suspect = message.author, let reply = message.reply else { continue }
                replied = true
                broken.formUnion(reply.brokeMemories)
            }
            if replied { questioned += 1 }
        }

        var evidence = 0, contradictions = 0
        for entry in state.notebook {
            switch entry.content {
            case .evidence: evidence += 1
            case .contradiction: contradictions += 1
            case .statement: break
            }
        }

        let budget = max(0, caseFile.questionsPerSuspect)
        let left = suspects.reduce(0) { $0 + min(budget, max(0, state.questionsLeft[$1.id] ?? 0)) }

        let status: CaseActivityStatus
        if let verdict = state.verdict {
            status = switch verdict.rules.outcome {
            case .solved: .solved
            case .rightCulpritWeakCase: .weakCase
            case .wrongCulprit: .wrongSuspect
            }
        } else {
            status = accusing ? .accusing : .investigating
        }

        var speakerName: String?, speakerID: String?, line: String?
        if let lastSpeaker, let suspect = suspects.first(where: { $0.id == lastSpeaker }),
           let message = (state.transcripts[lastSpeaker] ?? []).last(where: { $0.reply != nil }) {
            speakerName = suspect.name
            speakerID = suspect.id.rawValue
            line = clip(message.text)
        }

        return CaseActivityState(
            status: status,
            suspectsQuestioned: questioned,
            suspectCount: suspects.count,
            evidenceFound: evidence,
            evidenceTotal: caseFile.evidence.count,
            questionsLeft: left,
            questionsTotal: budget * suspects.count,
            contradictions: contradictions,
            liesBroken: broken.count,
            lastSpeaker: speakerName,
            lastSpeakerID: speakerID,
            lastLine: line
        )
    }

    /// The suspect whose transcript gained a reply since `before`. With several, the `hint`
    /// (the suspect being answered or selected) wins, then the first in case order.
    static func newSpeaker(before: [SuspectID: Int], after: [SuspectID: Int], order: [SuspectID],
                           hint: SuspectID? = nil) -> SuspectID? {
        let grew = order.filter { (after[$0] ?? 0) > (before[$0] ?? 0) }
        if let hint, grew.contains(hint) { return hint }
        return grew.first
    }
}

/// Decides what the Live Activity should do as the game changes.
enum CaseActivityPlanner {
    /// The activity that is showing.
    struct Running: Equatable, Sendable {
        var caseID: String
        var state: CaseActivityState
    }

    /// What the game says should be showing. `nil` when no case is open.
    struct Desired: Equatable, Sendable {
        var caseID: String
        var caseTitle: String
        var state: CaseActivityState
        /// A new activity may start (the player has begun investigating). Updates and endings
        /// of a running activity do not need this.
        var mayStart: Bool
    }

    enum Action: Equatable, Sendable {
        case start(caseID: String, caseTitle: String, state: CaseActivityState)
        case update(CaseActivityState)
        /// `final` is shown until dismissal; `immediately` removes it at once.
        case end(final: CaseActivityState?, immediately: Bool)
    }

    /// How long a closed case stays on the Lock Screen.
    static let closedCaseLinger: TimeInterval = 15 * 60

    static func actions(running: Running?, desired: Desired?) -> [Action] {
        switch (running, desired) {
        case (nil, nil):
            return []
        case (nil, let desired?):
            guard desired.mayStart, !desired.state.status.isClosed else { return [] }
            return [.start(caseID: desired.caseID, caseTitle: desired.caseTitle, state: desired.state)]
        case (_?, nil):
            return [.end(final: nil, immediately: true)]
        case (let running?, let desired?):
            if running.caseID != desired.caseID {
                return [.end(final: nil, immediately: true)] + actions(running: nil, desired: desired)
            }
            if desired.state.status.isClosed { return [.end(final: desired.state, immediately: false)] }
            return running.state == desired.state ? [] : [.update(desired.state)]
        }
    }
}

/// What a tap on the Live Activity should do in the game.
enum CaseActivityRoute: Equatable, Sendable {
    /// The case is open: go to the investigation, and to this suspect if given.
    case resume(suspect: SuspectID?)
    /// The case is not open (the app was relaunched): open its briefing.
    case open(caseID: String)
    /// Unknown case or nothing to do.
    case ignore

    /// `openCaseID` and `phase` describe the running game; `knownCaseIDs` are the cases on disk.
    static func resolve(_ link: CaseActivityLink, openCaseID: String?, isClosed: Bool,
                        knownCaseIDs: [String]) -> CaseActivityRoute {
        if openCaseID == link.caseID {
            return isClosed ? .ignore : .resume(suspect: link.suspectID.map(SuspectID.init(rawValue:)))
        }
        return knownCaseIDs.contains(link.caseID) ? .open(caseID: link.caseID) : .ignore
    }
}
