#if DEBUG
import Foundation

/// Debug only: plays a bundled case's reference walkthrough (`Resources/Walkthroughs/<id>-walkthrough.json`)
/// through the same store calls the scene and panel make, so every case of the campaign can be played to
/// its verdict on a simulator without touching the screen.
///
/// - `-AlibiWalk <case id>` opens the case and plays its walkthrough to the end (the accusation).
/// - `-AlibiWalkStop <n>` stops after the first `n` moves (0 stops at the briefing, 1 or more begins the
///   investigation first), for save, resume and mid-case screenshots.
/// - `-AlibiWalkSkipReveal YES` skips the reveal after the accusation.
///
/// Saves follow the normal rules (files unless `-AlibiSaves memory`), so a walked case counts towards
/// campaign progress like a played one.
@MainActor
enum ShellWalkthrough {
    struct Move: Decodable {
        var move: String
        var evidence: String?
        var suspect: String?
        var text: String?
        var tone: Approach?
        var proof: Proof?
        var claim: String?
        var culprit: String?
        var cite: [Proof]?
    }

    struct Staging: Decodable { var containers: [String: String] }
    struct File: Decodable { var caseID: String; var staging: Staging; var moves: [Move] }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let argument = "-AlibiWalk"

    static func requestedCase(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        value(after: argument, in: arguments)
    }

    static func load(_ id: String, bundle: Bundle = .main) throws -> File {
        let name = "\(id)-walkthrough"
        guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Walkthroughs")
                ?? bundle.url(forResource: name, withExtension: "json")
        else { throw Failure(description: "No walkthrough for \(id)") }
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
    }

    /// Opens `caseID` and plays its walkthrough, printing `ALIBI_WALK` lines as it goes.
    static func run(_ store: GameStore, caseID: String, pause: Duration = .milliseconds(400),
                    arguments: [String] = ProcessInfo.processInfo.arguments) async {
        do {
            let file = try load(caseID)
            let stop = value(after: "-AlibiWalkStop", in: arguments).flatMap(Int.init) ?? file.moves.count
            let skipReveal = value(after: "-AlibiWalkSkipReveal", in: arguments).map { ["yes", "true", "1"].contains($0.lowercased()) } ?? false
            try store.startCase(id: caseID)
            emit("open \(caseID)")
            guard stop > 0 else { return emit("stopped at the briefing") }
            try await Task.sleep(for: pause)
            store.beginInvestigation()
            for (index, move) in file.moves.prefix(stop).enumerated() {
                try await Task.sleep(for: pause)
                try await perform(move, file: file, store: store)
                emit("move \(index + 1)/\(file.moves.count) \(move.move) ok")
            }
            if stop >= file.moves.count, store.phase == .verdict {
                await store.revealTask?.value
                if skipReveal { store.skipReveal() }
                let outcome = store.state?.verdict?.rules.outcome.rawValue ?? "none"
                emit("verdict \(outcome) stars \(store.lastResult?.stars ?? -1)")
            }
            emit("done")
        } catch {
            emit("FAILED \(error)")
        }
    }

    private static func perform(_ move: Move, file: File, store: GameStore) async throws {
        switch move.move {
        case "take":
            let id = EvidenceID(rawValue: try required(move.evidence, "evidence"))
            if let container = file.staging.containers[id.rawValue] { store.open(container: container) }
            store.handleSceneTap(.evidence(id))
            store.take(id)
            guard store.notebook.contains(where: { $0.content == .evidence(id) }) else {
                throw Failure(description: "Could not take \(id.rawValue)")
            }
            store.dismissExamine()
        case "ask":
            let suspect = SuspectID(rawValue: try required(move.suspect, "suspect"))
            store.select(suspect)
            store.chosenApproach = move.tone ?? .neutral
            store.draft = try required(move.text, "text")
            store.send()
            await store.activeTurn?.value
        case "present", "confront":
            let suspect = SuspectID(rawValue: try required(move.suspect, "suspect"))
            let proof = try required(move.proof, "proof")
            let entry = try entry(for: proof, in: store)
            store.chosenApproach = move.tone ?? .neutral
            if move.move == "confront" {
                store.confront(suspect, with: entry)
            } else {
                store.select(suspect)
                store.present(entry)
            }
            await store.activeTurn?.value
        case "pin":
            let claim = ClaimID(rawValue: try required(move.claim, "claim"))
            let messages = (store.caseFile?.suspects ?? []).flatMap { store.transcript(for: $0.id) }
            guard let message = messages.last(where: { $0.reply?.claims.contains(claim) == true }) else {
                throw Failure(description: "Nothing to pin for \(claim.rawValue)")
            }
            store.pin(messageID: message.id)
        case "accuse":
            let culprit = SuspectID(rawValue: try required(move.culprit, "culprit"))
            let cited = try (move.cite ?? []).map { try entry(for: $0, in: store) }
            store.chosenApproach = nil
            store.accusationOpen = true
            store.handleSceneTap(.suspect(culprit))
            try await Task.sleep(for: .milliseconds(600))
            store.accusationOpen = false
            await store.accuse(Accusation(culprit: culprit, cited: cited, theory: ""))
        default:
            throw Failure(description: "Unknown move \(move.move)")
        }
    }

    private static func entry(for proof: Proof, in store: GameStore) throws -> NotebookEntry {
        let found: NotebookEntry?
        switch proof {
        case .evidence(let id):
            found = store.notebook.first { $0.content == .evidence(id) }
        case .claim(let claim):
            found = store.notebook.last { entry in
                if case .statement(let statement) = entry.content { statement.claims.contains(claim) } else { false }
            }
        }
        guard let found else { throw Failure(description: "\(proof) is not in the notebook") }
        return found
    }

    private static func required<T>(_ value: T?, _ name: String) throws -> T {
        guard let value else { throw Failure(description: "A move is missing its \(name)") }
        return value
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.lastIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    private static func emit(_ line: String) {
        print("ALIBI_WALK \(line)")
        fflush(stdout)
    }
}
#endif
