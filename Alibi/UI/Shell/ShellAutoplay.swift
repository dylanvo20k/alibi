#if DEBUG
import Foundation

/// Debug only: plays the reference solution through the same calls the scene and panel make (taps, Take,
/// present, pin, accuse), stopping after a given step. `-AlibiAutoplay <step>` makes any point of a game
/// reachable for screenshots without touching the screen; tests run it to the end to prove a game can be
/// won by taps alone.
@MainActor
enum ShellAutoplay {
    enum Step: Int, CaseIterable, Comparable {
        case home, briefing, overview, examine, take, searchAll, question, breakVance, breakPark, breakBell,
             notebook, lineup, reveal, verdict

        static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }

    static let argument = "-AlibiAutoplay"

    /// The step named after `-AlibiAutoplay` (a number or a step name), if any.
    static func requestedStep(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Step? {
        guard let index = arguments.lastIndex(of: argument), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1]
        if let number = Int(value) { return Step(rawValue: min(number, Step.verdict.rawValue)) }
        return Step.allCases.first { "\($0)" == value }
    }

    struct Failure: Error, CustomStringConvertible { var description: String }

    /// Plays up to and including `last`. `pause` is waited after each step so a viewer can follow.
    static func run(_ store: GameStore, through last: Step, pause: Duration = .zero) async throws {
        for step in Step.allCases where step <= last {
            try await perform(step, store)
            if (step < last) && (pause > .zero) { try await Task.sleep(for: pause) }
        }
    }

    private static func perform(_ step: Step, _ store: GameStore) async throws {
        let vance = SuspectID(rawValue: "vance"), park = SuspectID(rawValue: "park"), bell = SuspectID(rawValue: "bell")
        let till = EvidenceID(rawValue: "till-log"), keys = EvidenceID(rawValue: "key-log")
        let ticket = EvidenceID(rawValue: "coat-ticket"), memo = EvidenceID(rawValue: "sale-memo")
        switch step {
        case .home:
            if !store.phase.isOutsideCase { store.restart() }
        case .briefing:
            guard let id = store.availableCases().first(where: { $0.id == "halley-lens" })?.id else {
                throw Failure(description: "The shipped case is missing")
            }
            try store.startCase(id: id)
        case .overview:
            store.beginInvestigation()
        case .examine:
            light(for: EvidenceID(rawValue: "display-case"), store)
            store.handleSceneTap(.evidence(EvidenceID(rawValue: "display-case")))
        case .take:
            store.take(EvidenceID(rawValue: "display-case"))
        case .searchAll:
            for item in store.caseFile?.evidence ?? [] where !store.hasTaken(item.id) {
                light(for: item.id, store)
                store.handleSceneTap(.evidence(item.id))
                store.take(item.id)
            }
            store.handleSceneTap(.background)
            store.handleSceneTap(.background)
        case .question:
            store.handleSceneTap(.suspect(vance))
            store.draft = "Where were you after the toast?"
            store.send()
            await store.activeTurn?.value
        case .breakVance:
            try await presentAndPin(till, to: vance, store)
        case .breakPark:
            try await presentAndPin(keys, to: park, store)
        case .breakBell:
            try await presentAndPin(ticket, to: bell, store)
        case .notebook:
            store.boardTab = .notebook
        case .lineup:
            store.accusationOpen = true
            store.handleSceneTap(.suspect(vance))
        case .reveal:
            let statements = store.statementEntries
            func statement(of suspect: SuspectID) throws -> NotebookEntry {
                guard let entry = statements.first(where: {
                    if case .statement(let s) = $0.content { s.suspect == suspect } else { false }
                }) else { throw Failure(description: "No pinned statement from \(suspect.rawValue)") }
                return entry
            }
            guard let memoEntry = store.notebook.first(where: { $0.content == .evidence(memo) }) else {
                throw Failure(description: "The sale memo was not taken")
            }
            let cited = [try statement(of: vance), try statement(of: park), memoEntry]
            let culprit = store.accusationCulprit ?? vance
            store.accusationOpen = false
            await store.accuse(Accusation(culprit: culprit, cited: cited, theory: "She borrowed the key and hid the lens."))
        case .verdict:
            await store.revealTask?.value
            store.skipReveal()
        }
    }

    /// A dark room is lit before anything is taken from it (D26): the tap a player would make.
    private static func light(for evidence: EvidenceID, _ store: GameStore) {
        if let room = store.features.darkRooms.darkRoom(of: .evidence(evidence), in: store) {
            store.handleSceneTap(.room(room))
        }
    }

    private static func presentAndPin(_ evidence: EvidenceID, to suspect: SuspectID, _ store: GameStore) async throws {
        store.handleSceneTap(.suspect(suspect))
        guard let entry = store.notebook.first(where: { $0.content == .evidence(evidence) }) else {
            throw Failure(description: "\(evidence.rawValue) is not in the notebook")
        }
        store.present(entry)
        await store.activeTurn?.value
        guard let reply = store.transcript(for: suspect).last, reply.reply?.brokeMemories.isEmpty == false else {
            throw Failure(description: "Presenting \(evidence.rawValue) did not break \(suspect.rawValue)")
        }
        store.pin(messageID: reply.id)
    }
}
#endif
