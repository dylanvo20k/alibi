// AlibiTests/Core/CoreFixtures.swift
// Shared helpers for the campaign and store tests. Owned by CORE.
import Foundation
import Testing
@testable import Alibi

/// A feature that writes down every event it hears and keeps a small tally as its save blob.
@MainActor
final class RecordingFeature: GameFeature {
    static let saveKey = "test.recording"

    struct Tally: Codable, Equatable {
        var replies = 0
        var takes = 0
        var pins = 0
        var hints = 0
    }

    private(set) var events: [String] = []
    private(set) var tally = Tally()
    private(set) var restoredWith: [Data?] = []

    func handle(_ event: GameEvent, store: GameStore) {
        events.append(Self.name(of: event))
        switch event {
        case .didReply: tally.replies += 1
        case .evidenceTaken: tally.takes += 1
        case .statementPinned: tally.pins += 1
        case .hintTaken: tally.hints += 1
        default: break
        }
    }

    func encode() -> Data? { try? JSONEncoder().encode(tally) }

    func restore(from data: Data?) {
        restoredWith.append(data)
        tally = data.flatMap { try? JSONDecoder().decode(Tally.self, from: $0) } ?? Tally()
    }

    func count(_ name: String) -> Int { events.filter { $0 == name }.count }
    func reset() { events = [] }

    static func name(of event: GameEvent) -> String {
        switch event {
        case .caseStarted: "caseStarted"
        case .caseResumed: "caseResumed"
        case .willAsk: "willAsk"
        case .didReply: "didReply"
        case .evidenceTaken: "evidenceTaken"
        case .containerOpened: "containerOpened"
        case .statementPinned: "statementPinned"
        case .hintTaken: "hintTaken"
        case .accusationSubmitted: "accusationSubmitted"
        case .verdictReached: "verdictReached"
        case .caseClosed: "caseClosed"
        case .phaseChanged: "phaseChanged"
        case .suspended: "suspended"
        case .resumed: "resumed"
        case .memoryWarning: "memoryWarning"
        }
    }
}

enum CoreFixtures {
    static let halley = "halley-lens"

    /// A fresh directory under the test's temporary folder.
    static func directory() -> URL {
        let url = URL.temporaryDirectory.appending(path: "alibi-core-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @MainActor
    static func store(saves: any SaveStoring = MemorySaveStore(), wordDelay: Duration = .zero,
                      settings: SettingsStore? = nil) -> GameStore {
        GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: wordDelay), repository: CaseRepository(),
                  saves: saves, settings: settings, revealBeatDuration: .zero)
    }

    static func caseFile(_ id: String) throws -> CaseFile {
        try CaseRepository().loadCase(id: id)
    }
}

// MARK: - Walkthroughs through the store

/// The bundled walkthrough format (`Resources/Walkthroughs`), only the fields the store driver needs.
struct StoreWalkthrough: Decodable {
    struct Move: Decodable {
        var move: String
        var evidence: String?
        var suspect: String?
        var text: String?
        var tone: Approach?
        var proof: Proof?
        var breaks: [String]?
        var claim: String?
        var culprit: String?
        var cite: [Proof]?
    }
    struct Expected: Decodable { var outcome: Outcome; var stars: Int }
    var caseID: String
    var moves: [Move]
    var expected: Expected

    static func load(_ id: String) throws -> StoreWalkthrough {
        let name = "\(id)-walkthrough"
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Walkthroughs")
            ?? Bundle.main.url(forResource: name, withExtension: "json"), "no walkthrough for \(id)")
        return try JSONDecoder().decode(StoreWalkthrough.self, from: Data(contentsOf: url))
    }
}

/// Plays walkthrough moves through the store's public surface, as the shell would.
@MainActor
enum StoreDriver {
    static func play(_ move: StoreWalkthrough.Move, on store: GameStore, label: String) async throws {
        await store.mindsReady?.value
        switch move.move {
        case "take":
            let name = try #require(move.evidence)
            // A take may name one piece of a torn item (D33). Its room is lit and its container opened first,
            // with the taps a player makes: a piece obeys both exactly as an item does (D38).
            let piece = PieceID(rawValue: name)
            if store.state?.item(of: piece) != nil {
                if let room = store.features.darkRooms.darkRoom(of: piece, in: store) {
                    store.handleSceneTap(.room(room))
                    #expect(!store.features.darkRooms.isDark(room, in: store), "\(label): \(room.rawValue) stayed dark")
                }
                if let container = store.sceneLayout?.pieceContainer[piece] { store.open(container: container) }
                store.take(piece: piece)
                #expect(store.hasTaken(piece: piece), "\(label): piece not taken")
                break
            }
            let id = EvidenceID(rawValue: name)
            // A room that starts dark is lit first, with the tap a player makes (decision D26): a free step.
            if let room = store.features.darkRooms.darkRoom(of: .evidence(id), in: store) {
                store.handleSceneTap(.room(room))
                #expect(!store.features.darkRooms.isDark(room, in: store), "\(label): \(room.rawValue) stayed dark")
            }
            store.take(id)
            #expect(store.hasTaken(id), "\(label): not taken")
        case "ask":
            let suspect = SuspectID(rawValue: try #require(move.suspect))
            store.select(suspect)
            store.chosenApproach = move.tone ?? .neutral
            store.draft = try #require(move.text)
            let before = store.transcript(for: suspect).count
            store.send()
            await store.activeTurn?.value
            #expect(store.transcript(for: suspect).count == before + 2, "\(label): no reply")
        case "present", "confront":
            let suspect = SuspectID(rawValue: try #require(move.suspect))
            let proof = try #require(move.proof)
            let entry = try #require(notebookEntry(for: proof, in: store), "\(label): nothing to present")
            store.select(suspect)
            store.chosenApproach = move.tone ?? .neutral
            store.present(entry)
            await store.activeTurn?.value
            let reply = try #require(store.transcript(for: suspect).last?.reply, "\(label): no reply")
            #expect(Set(reply.brokeMemories.map(\.rawValue)) == Set(move.breaks ?? []), "\(label): broke \(reply.brokeMemories)")
        case "pin":
            let claim = ClaimID(rawValue: try #require(move.claim))
            let message = try #require(lastMessage(serving: claim, in: store), "\(label): \(claim.rawValue) never served")
            store.pin(messageID: message.id)
            #expect(pinnedEntry(holding: claim, in: store) != nil, "\(label): not pinned")
        case "accuse":
            var cited: [NotebookEntry] = []
            for proof in try #require(move.cite) {
                cited.append(try #require(notebookEntry(for: proof, in: store), "\(label): cannot cite \(proof)"))
            }
            await store.accuse(Accusation(culprit: SuspectID(rawValue: try #require(move.culprit)), cited: cited,
                                          theory: ""))
        default:
            Issue.record("\(label): unknown move \(move.move)")
        }
    }

    static func notebookEntry(for proof: Proof, in store: GameStore) -> NotebookEntry? {
        switch proof {
        case .evidence(let id): store.notebook.first { $0.content == .evidence(id) }
        case .claim(let id): pinnedEntry(holding: id, in: store)
        }
    }

    static func pinnedEntry(holding claim: ClaimID, in store: GameStore) -> NotebookEntry? {
        store.notebook.last { entry in
            if case .statement(let statement) = entry.content { statement.claims.contains(claim) } else { false }
        }
    }

    static func lastMessage(serving claim: ClaimID, in store: GameStore) -> ChatMessage? {
        store.state?.transcripts.values.flatMap { $0 }
            .filter { $0.reply?.claims.contains(claim) == true }
            .last
    }

    /// The notebook without random IDs or performed wording: what was found, said and broken.
    static func normalisedNotebook(_ store: GameStore) -> [String] {
        store.notebook.map { entry in
            switch entry.content {
            case .evidence(let id): "evidence \(id.rawValue)"
            case .statement(let s): "statement \(s.suspect.rawValue) " + s.claims.map(\.rawValue).sorted().joined(separator: ",")
            case .contradiction: "contradiction"
            }
        }
    }

    /// Every claim each suspect's mind gives for every topic, in its current disclosure state.
    static func recallTable(_ store: GameStore) async -> [String] {
        guard let caseFile = store.caseFile else { return [] }
        await store.mindsReady?.value
        var rows: [String] = []
        for suspect in caseFile.suspects {
            guard let mind = store.minds[suspect.id] else { continue }
            for topic in caseFile.topics {
                let claims = await mind.recall(topic: topic.id).map(\.id.rawValue)
                rows.append("\(suspect.id.rawValue) \(topic.id.rawValue): \(claims.joined(separator: ","))")
            }
        }
        return rows
    }
}
