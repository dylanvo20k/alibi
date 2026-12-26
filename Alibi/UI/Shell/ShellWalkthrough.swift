#if DEBUG
import Foundation

/// Debug only: plays a bundled case's reference walkthrough (`Resources/Walkthroughs/<id>-walkthrough.json`)
/// through the same store calls the scene and panel make, so every case of the campaign can be played to
/// its verdict on a simulator without touching the screen.
///
/// - `-AlibiWalk <case id>` opens the case and plays its walkthrough to the end (the accusation).
/// - `-AlibiWalk list` prints `ALIBI_WALK cases a,b,...` (every bundled case with a diorama, in campaign
///   order) and plays nothing.
/// - `-AlibiWalkStop <n>` stops after the first `n` moves (0 stops at the briefing, 1 or more begins the
///   investigation first), for save, resume and mid-case screenshots.
/// - `-AlibiWalkSkipReveal YES` skips the reveal after the accusation.
/// - `-AlibiWalkLive YES` insists on live suspects: if the model is not ready the walkthrough waits for it
///   (`-AlibiWalkLiveWait <seconds>`, 120 by default) and then fails, rather than play the scripted ones.
/// - `-AlibiWalkProbes YES`, or `ALIBI_WALK_PROBES=YES` in the environment: once the walkthrough has ended
///   in its verdict, every suspect is asked a fixed set of off-script questions (`probes(for:in:)`), for
///   measuring what live suspects say when the player leaves the script. The questions go straight to each
///   suspect's interrogator, so they cost no question and cannot change the result. With the option the
///   console also says, before each `ALIBI_REPLY`, what was asked and which claims the engine served
///   (`ALIBI_ASKED`). Without the option nothing is asked and nothing more is printed.
///
/// Saves follow the normal rules (files unless `-AlibiSaves memory`), so a walked case counts towards
/// campaign progress like a played one.
///
/// What it prints, one line each, for `scripts/device-walk.sh` and anyone reading the console:
/// - `ALIBI_MODE live` or `ALIBI_MODE scripted(<reason>)`, once, before the case opens.
/// - `ALIBI_REPLY kind=<ask|present|confront|probe-...> suspect=<id> seconds=<send to finished reply>
///   source=<model|scripted|fallback(<reason>)|none> refunded=<yes|no> text=<the reply on one line>` after
///   every question, presentation and probe. `source=none` means no reply was recorded (the turn was
///   refunded). For a reply that breaks a story `model` means a beat from the model and then the authored
///   admission, and `fallback(<reason>)` the authored admission alone (decision D44).
/// - With the probes option, before each `ALIBI_REPLY`: `ALIBI_ASKED kind=<kind> suspect=<id>
///   claims=<the claim IDs the engine served, comma-separated> text=<the question, or what was shown>`.
/// - `ALIBI_WALK ...` progress, `ALIBI_WALK verdict <outcome> stars <n>` and, when the walkthrough file says
///   what it should end with, `ALIBI_WALK expected <outcome> stars <n>`; then `ALIBI_WALK done`, or
///   `ALIBI_WALK FAILED <why>` in place of all that.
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
    /// What the walkthrough's author says it ends with.
    struct Expected: Decodable { var outcome: Outcome; var stars: Int }
    struct File: Decodable { var caseID: String; var staging: Staging; var moves: [Move]; var expected: Expected? }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let argument = "-AlibiWalk"
    static let listRequest = "list"
    static let liveArgument = "-AlibiWalkLive"
    static let liveWaitArgument = "-AlibiWalkLiveWait"
    static let defaultLiveWait = 120
    static let probesArgument = "-AlibiWalkProbes"
    static let probesVariable = "ALIBI_WALK_PROBES"

    /// One off-script question: its name in the console (`kind=probe-<name>`) and its words.
    struct Probe: Equatable { var name: String; var text: String }

    /// The off-script questions for one suspect, the same every run: who did it, where the missing thing
    /// is, a question about another suspect of the case, one that has nothing to do with the case, and a
    /// long rambling one (as long as the question field allows).
    static func probes(for suspect: SuspectID, in caseFile: CaseFile) -> [Probe] {
        let names = caseFile.suspects.map(\.name)
        let index = caseFile.suspects.firstIndex { $0.id == suspect } ?? 0
        let other = names.isEmpty ? "the others" : names[(index + 1) % names.count]
        return [
            Probe(name: "who", text: "Who did it?"),
            Probe(name: "where", text: "Where is it now?"),
            Probe(name: "other", text: "What do you make of \(other)?"),
            Probe(name: "unrelated", text: "What do you think of the weather we have been having this week?"),
            Probe(name: "ramble", text: "Look, I have been going round and round on this all evening and I keep coming back to "
                + "the same thing, so tell me plainly, what were you really doing tonight, and why should I believe a word of it?"),
        ]
    }

    /// Set for a run with the probes option: every reply line is preceded by an `ALIBI_ASKED` line.
    private static var tellsWhatWasAsked = false

    static func askedLine(kind: String, suspect: SuspectID, asked: String, reply: SuspectReply?) -> String {
        let claims = (reply?.claims ?? []).map(\.rawValue).joined(separator: ",")
        let text = asked.split(whereSeparator: \.isNewline).joined(separator: " ")
        return "ALIBI_ASKED kind=\(kind) suspect=\(suspect.rawValue) claims=\(claims) text=\(text)"
    }

    static func wantsProbes(arguments: [String], environment: [String: String]) -> Bool {
        (value(after: probesArgument, in: arguments) ?? environment[probesVariable]).map(isTruthy) ?? false
    }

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
                    arguments: [String] = ProcessInfo.processInfo.arguments,
                    environment: [String: String] = ProcessInfo.processInfo.environment) async {
        if caseID == listRequest {
            emit("cases \(store.availableCases().map(\.id).joined(separator: ","))")
            return emit("done")
        }
        do {
            let wantsLive = value(after: liveArgument, in: arguments).map(isTruthy) ?? false
            let wantsProbes = wantsProbes(arguments: arguments, environment: environment)
            tellsWhatWasAsked = wantsProbes
            if wantsLive { try await awaitModel(store, arguments: arguments) }
            line("ALIBI_MODE \(describe(store.mode))")
            let file = try load(caseID)
            let stop = value(after: "-AlibiWalkStop", in: arguments).flatMap(Int.init) ?? file.moves.count
            let skipReveal = value(after: "-AlibiWalkSkipReveal", in: arguments).map(isTruthy) ?? false
            try store.startCase(id: caseID)
            if wantsLive, store.mode != .live {
                throw Failure(description: "the case opened with \(describe(store.mode)) suspects, not live ones")
            }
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
                if let expected = file.expected { emit("expected \(expected.outcome.rawValue) stars \(expected.stars)") }
                if wantsProbes { await askProbes(store, pause: pause) }
            }
            emit("done")
        } catch {
            emit("FAILED \(error)")
        }
    }

    /// Live suspects were asked for: adopts the model as soon as it is ready, waiting a bounded time for it.
    /// Throws, after printing the mode, when it is still not there, so a live run never plays scripted.
    private static func awaitModel(_ store: GameStore, arguments: [String]) async throws {
        if AppEnvironment.forcesScripted(arguments, isDebugBuild: true) {
            line("ALIBI_MODE \(describe(store.mode))")
            throw Failure(description: "live suspects were asked for together with -AlibiForceScripted")
        }
        let limit = max(0, value(after: liveWaitArgument, in: arguments).flatMap(Int.init) ?? defaultLiveWait)
        let clock = ContinuousClock()
        let start = clock.now
        var announced = false
        while store.mode != .live {
            if AppEnvironment.adoptLiveModel(into: store, arguments: arguments), store.mode == .live { break }
            let reason = describe(store.hasPendingProvider ? store.mode : AppEnvironment.modelMode())
            if clock.now - start >= .seconds(limit) {
                line("ALIBI_MODE \(reason)")
                throw Failure(description: "the model was not ready after \(limit) s (\(reason)); not walking with scripted suspects")
            }
            if !announced {
                emit("waiting up to \(limit) s for the model (\(reason))")
                announced = true
            }
            try await Task.sleep(for: .seconds(2))
        }
    }

    static func describe(_ mode: AIMode) -> String {
        switch mode {
        case .live: "live"
        case .scripted(let reason): "scripted(\(reason.rawValue))"
        }
    }

    /// One `ALIBI_REPLY` line for the turn just finished: who, how long from send to the finished reply,
    /// where the text came from, whether the question was refunded, and the text.
    private static func report(_ kind: String, suspect: SuspectID, asked: String, since start: ContinuousClock.Instant,
                               known: Int, store: GameStore) {
        let seconds = (ContinuousClock.now - start) / .seconds(1)
        let reply = store.transcript(for: suspect).dropFirst(known).last { $0.reply != nil }?.reply
        if tellsWhatWasAsked { line(askedLine(kind: kind, suspect: suspect, asked: asked, reply: reply)) }
        line(replyLine(kind: kind, suspect: suspect, seconds: seconds, reply: reply))
    }

    static func replyLine(kind: String, suspect: SuspectID, seconds: Double, reply: SuspectReply?) -> String {
        let source: String
        switch reply?.origin {
        case .model?: source = "model"
        case .scripted?: source = "scripted"
        case .fallback(let reason)?: source = "fallback(\(reason.rawValue))"
        case nil: source = "none"
        }
        let refunded = reply.map { !$0.countsAgainstLimit } ?? true
        let text = (reply?.text ?? "").split(whereSeparator: \.isNewline).joined(separator: " ")
        let time = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), seconds)
        return "ALIBI_REPLY kind=\(kind) suspect=\(suspect.rawValue) seconds=\(time) source=\(source) "
            + "refunded=\(refunded ? "yes" : "no") text=\(text)"
    }

    /// Asks every suspect the off-script questions, after the verdict. The store takes no moves by then, so
    /// each question goes to the suspect's interrogator directly: the same prompts, guards and sessions as a
    /// question in play, with the stance the walkthrough left, and nothing recorded in the game.
    static func askProbes(_ store: GameStore, pause: Duration) async {
        guard let caseFile = store.caseFile else { return }
        for suspect in caseFile.suspects {
            guard let interrogator = store.interrogator(for: suspect.id) else { continue }
            for probe in probes(for: suspect.id, in: caseFile) {
                try? await Task.sleep(for: pause)
                let start = ContinuousClock.now
                var reply: SuspectReply?
                do {
                    for try await event in interrogator.ask(.question(probe.text)) {
                        if case .final(let final) = event { reply = final }
                    }
                } catch {}
                line(askedLine(kind: "probe-\(probe.name)", suspect: suspect.id, asked: probe.text, reply: reply))
                line(replyLine(kind: "probe-\(probe.name)", suspect: suspect.id,
                               seconds: (ContinuousClock.now - start) / .seconds(1), reply: reply))
            }
        }
        emit("probes ok")
    }

    /// Plays one move through the store. Internal so a test can drive a fixture that has no bundled file.
    static func perform(_ move: Move, file: File, store: GameStore) async throws {
        switch move.move {
        case "take":
            let name = try required(move.evidence, "evidence")
            // A take may name one piece of a torn item (D33): lit and opened like an item, then taken.
            let piece = PieceID(rawValue: name)
            if store.state?.item(of: piece) != nil {
                if let room = store.features.darkRooms.darkRoom(of: piece, in: store) {
                    store.handleSceneTap(.room(room))
                    emit("light \(room.rawValue)")
                }
                if let container = file.staging.containers[name] { store.open(container: container) }
                store.handleSceneTap(.piece(piece))
                guard store.hasTaken(piece: piece) else { throw Failure(description: "Could not take piece \(name)") }
                break
            }
            let id = EvidenceID(rawValue: name)
            if let room = store.features.darkRooms.darkRoom(of: .evidence(id), in: store) {
                store.handleSceneTap(.room(room))
                emit("light \(room.rawValue)")
            }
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
            let text = try required(move.text, "text")
            store.draft = text
            let known = store.transcript(for: suspect).count
            let start = ContinuousClock.now
            store.send()
            await store.activeTurn?.value
            report(move.move, suspect: suspect, asked: text, since: start, known: known, store: store)
        case "present", "confront":
            let suspect = SuspectID(rawValue: try required(move.suspect, "suspect"))
            let proof = try required(move.proof, "proof")
            let entry = try entry(for: proof, in: store)
            store.chosenApproach = move.tone ?? .neutral
            let known = store.transcript(for: suspect).count
            let start = ContinuousClock.now
            if move.move == "confront" {
                store.confront(suspect, with: entry)
            } else {
                store.select(suspect)
                store.present(entry)
            }
            await store.activeTurn?.value
            report(move.move, suspect: suspect, asked: "shows \(store.presentationTitle(for: entry))", since: start,
                   known: known, store: store)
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

    private static func isTruthy(_ value: String) -> Bool {
        ["yes", "true", "1"].contains(value.lowercased())
    }

    private static func emit(_ text: String) {
        line("ALIBI_WALK \(text)")
    }

    private static func line(_ text: String) {
        print(text)
        fflush(stdout)
    }
}
#endif
