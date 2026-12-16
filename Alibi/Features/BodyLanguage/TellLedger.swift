// Features/BodyLanguage/TellLedger.swift
// The tells the player has noted, and what follows from them. Pure.
import Foundation

/// A tell the player caught and wrote down. Keyed by the reply it was seen on.
struct NotedTell: Codable, Hashable, Sendable, Identifiable {
    var id: UUID                 // the reply's message ID
    var suspect: SuspectID
    var kind: MicroTellKind
    var topics: [TopicID]
    /// Engine-internal until the verdict: whether the tell sat on a cover story or a dodge.
    var isGenuine: Bool
}

/// The answer window in which a tell may be noted.
struct TellWindow: Hashable, Sendable {
    var suspect: SuspectID
    var messageID: UUID
    var reading: TellReading
    var topics: [TopicID]

    /// How long the camera holds on the figure after the reply lands.
    var hold: Double {
        guard reading.kind != nil else { return Self.stillHold }
        return reading.delay + MicroExpression.duration + Self.afterTell
    }

    static let stillHold = 2.2
    static let afterTell = 1.4
    /// A tap this much before the tell starts still counts (reaction to the first frames).
    static let earlyGrace = 0.12

    enum TapResult: Hashable, Sendable {
        case noted(MicroTellKind)
        case tooEarly
        case nothingSeen
        case alreadyNoted
    }

    /// What a tap `elapsed` seconds after the reply landed means.
    func judgeTap(elapsed: Double, ledger: TellLedger) -> TapResult {
        if ledger.contains(messageID) { return .alreadyNoted }
        guard let kind = reading.kind else { return .nothingSeen }
        if elapsed < reading.delay - Self.earlyGrace { return .tooEarly }
        return .noted(kind)
    }
}

struct TellLedger: Codable, Hashable, Sendable {
    private(set) var tells: [NotedTell] = []

    /// Two open tells on one suspect make them visibly nervous.
    static let rattledThreshold = 2

    func contains(_ messageID: UUID) -> Bool { tells.contains { $0.id == messageID } }

    /// Adds a tell once per reply. Returns false when that reply was already noted.
    @discardableResult
    mutating func note(_ tell: NotedTell) -> Bool {
        guard !contains(tell.id) else { return false }
        tells.append(tell)
        return true
    }

    /// The tells that belong to the game in `transcripts` (a restart leaves stale ones behind).
    func current(in transcripts: [SuspectID: [ChatMessage]]) -> [NotedTell] {
        let ids = Set(transcripts.values.joined().map(\.id))
        return tells.filter { ids.contains($0.id) }
    }

    /// A later reply from the same suspect broke a story on one of the tell's topics. Player-visible: the
    /// caught beat and the admission happened on screen.
    static func isConfirmed(_ tell: NotedTell, transcript: [ChatMessage], caseFile: CaseFile) -> Bool {
        guard let index = transcript.firstIndex(where: { $0.id == tell.id }) else { return false }
        let topics = Set(tell.topics)
        let memories = caseFile.suspects.first { $0.id == tell.suspect }?.memories ?? []
        for message in transcript[index...] {
            for broken in message.reply?.brokeMemories ?? [] {
                if let memory = memories.first(where: { $0.id == broken }), topics.contains(memory.topic) { return true }
            }
        }
        return false
    }

    /// Noted tells on a suspect that no broken story has explained yet.
    func openTells(for suspect: SuspectID, transcripts: [SuspectID: [ChatMessage]], caseFile: CaseFile) -> [NotedTell] {
        let transcript = transcripts[suspect] ?? []
        return current(in: transcripts).filter {
            $0.suspect == suspect && !Self.isConfirmed($0, transcript: transcript, caseFile: caseFile)
        }
    }

    /// Suspects the player has rattled: enough open tells noted on them.
    func rattled(transcripts: [SuspectID: [ChatMessage]], caseFile: CaseFile) -> Set<SuspectID> {
        Set(caseFile.suspects.map(\.id).filter {
            openTells(for: $0, transcripts: transcripts, caseFile: caseFile).count >= Self.rattledThreshold
        })
    }

    /// Feeds the nervous mood: a rattled suspect who would otherwise look calm looks nervous. Moods the
    /// director chose for a reason (evasive, caught, nervous) are left alone.
    static func adjust(_ snapshot: SceneSnapshot, rattled: Set<SuspectID>) -> SceneSnapshot {
        guard !rattled.isEmpty else { return snapshot }
        var out = snapshot
        for id in rattled where out.suspects[id]?.mood == .calm {
            out.suspects[id]?.mood = .nervous
        }
        return out
    }
}
