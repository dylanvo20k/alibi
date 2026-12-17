// UI/Store/MindArchive.swift
// Saving and restoring a suspect's disclosure state (PLAN-GAME 1.4). Owned by CORE.
//
// The store never reaches into a mind to save it; it goes through these two functions. Until the engine
// offers `SuspectMind.snapshot()` and a restoring initializer (ENG), both work from the transcript, which
// `GameState` already saves and which is provider-independent:
// - disclosure and the presented text are replayed exactly, through the same proofs `present(_:)` reads;
// - what was served is re-served by topic, so `recall` returns the same claims afterwards.
// When the engine API lands, `snapshot` returns `await mind.snapshot()` and `restore` builds the mind from
// the snapshot, and nothing else in the store changes.
import Foundation

enum MindArchive {
    /// The suspect's disclosure state as recorded by the game so far. Pure.
    static func snapshot(of suspect: Suspect, in caseFile: CaseFile, transcript: [ChatMessage]) -> MindSnapshot {
        var snapshot = MindSnapshot()
        var disclosed = Set<MemoryID>()
        let own = Set(suspect.memories.map(\.id))
        var pending: Proof?
        for message in transcript {
            switch message.author {
            case .player:
                pending = message.presented
            case .suspect:
                if let proof = pending {
                    if let text = presentedText(for: proof, in: caseFile) { snapshot.presentedText.append(text) }
                    for memory in suspect.memories
                    where memory.isDisclosable && !disclosed.contains(memory.id) && memory.breakingProofs.contains(proof) {
                        disclosed.insert(memory.id)
                        snapshot.disclosed.append(memory.id)
                        serve(memory.id, into: &snapshot)
                    }
                }
                for claim in message.reply?.claims ?? [] {
                    if let memory = claim.memoryID, own.contains(memory) { serve(memory, into: &snapshot) }
                }
                pending = nil
            }
        }
        return snapshot
    }

    /// A mind in the state the transcript left it in. Async because minds are actors.
    static func restore(suspect: Suspect, caseFile: CaseFile, transcript: [ChatMessage]) async -> SuspectMind {
        let mind = SuspectMind(suspect: suspect, caseFile: caseFile)
        let topics = Dictionary(suspect.memories.map { ($0.id, $0.topic) }, uniquingKeysWith: { first, _ in first })
        var servedTopics = Set<TopicID>()
        var pending: Proof?
        for message in transcript {
            switch message.author {
            case .player:
                pending = message.presented
            case .suspect:
                await mind.beginTurn()
                if let proof = pending { _ = await mind.present(proof) }
                for claim in message.reply?.claims ?? [] {
                    guard let memory = claim.memoryID, let topic = topics[memory], !servedTopics.contains(topic)
                    else { continue }
                    servedTopics.insert(topic)
                    _ = await mind.recall(topic: topic)
                }
                _ = await mind.endTurn()
                pending = nil
            }
        }
        return mind
    }

    /// The text a presentation adds to the suspect's context, as `SuspectMind.present(_:)` records it.
    static func presentedText(for proof: Proof, in caseFile: CaseFile) -> String? {
        switch proof {
        case .evidence(let id):
            return caseFile.evidence.first { $0.id == id }.map { $0.title + ". " + $0.detail }
        case .claim(let id):
            for owner in caseFile.suspects {
                for memory in owner.memories {
                    if let claim = memory.allClaims(of: owner.id).first(where: { $0.id == id }) {
                        return "\(owner.name): \(claim.text)"
                    }
                }
            }
            return nil
        }
    }

    private static func serve(_ memory: MemoryID, into snapshot: inout MindSnapshot) {
        if !snapshot.servedOrder.contains(memory) { snapshot.servedOrder.append(memory) }
    }
}
