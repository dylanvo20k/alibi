// Scene/Model/SceneDirector.swift
// Pure mapping from game state to what the diorama shows. No clock, no randomness, no UI.
import Foundation

struct SceneDirector: Sendable {
    /// `layout` is the staged diorama's, when there is one; the director never names a case's rooms.
    /// After its own work it calls each feature director in a fixed order (PLAN-GAME-DELTA, seams).
    static func snapshot(from input: SceneInput, layout: SceneLayout? = nil) -> SceneSnapshot {
        var snapshot = SceneSnapshot()
        snapshot.evidence = evidenceVisuals(input)
        snapshot.pieces = pieceVisuals(input)
        switch input.phase {
        case .title:
            snapshot.focus = .title
            snapshot.lighting = .title
            snapshot.suspects = restingVisuals(input)
        case .cabinet:
            snapshot.focus = .cabinet
            snapshot.lighting = .title
        case .briefing:
            snapshot.focus = layout?.briefingRoom.map { .room($0) } ?? .overview
            snapshot.lighting = .gala
            snapshot.suspects = suspectVisuals(input)
        case .investigation:
            applyInvestigation(input, to: &snapshot)
        case .verdict:
            applyReveal(input, to: &snapshot)
        }
        snapshot.wing = input.activeWing
        snapshot.opened = input.opened
        FaceToFaceDirector.direct(input, layout: layout, into: &snapshot)
        DeviceDirector.direct(input, layout: layout, into: &snapshot)
        TutorialDirector.direct(input, layout: layout, into: &snapshot)
        DarkRoomsDirector.direct(input, layout: layout, into: &snapshot)
        return snapshot
    }

    // MARK: Investigation

    private static func applyInvestigation(_ input: SceneInput, to snapshot: inout SceneSnapshot) {
        var suspects = suspectVisuals(input)
        let (focus, lighting) = baseFocus(input)
        snapshot.focus = focus
        snapshot.lighting = lighting

        if input.accusationOpen {
            snapshot.focus = .lineup
            snapshot.lighting = .lineup
            snapshot.accused = input.accusationCulprit
            for id in suspects.keys { suspects[id]?.isSelected = id == input.accusationCulprit }
        } else if input.isJudging, let accused = input.accusationCulprit {
            snapshot.focus = .lineup
            snapshot.lighting = .judging
            snapshot.accused = accused
            for id in suspects.keys { suspects[id]?.isSelected = id == accused }
        } else if input.isJudging {
            snapshot.lighting = .judging
        }

        snapshot.suspects = suspects
        snapshot.presented = presentedProp(input)
    }

    private static func baseFocus(_ input: SceneInput) -> (CameraFocus, SceneLighting) {
        if let evidence = input.examining { return (.evidence(evidence), .gala) }
        if let suspect = input.selectedSuspect { return (.suspect(suspect), .interrogation(suspect)) }
        if let room = input.focusedRoom { return (.room(room), .gala) }
        return (.overview, .gala)
    }

    private static func presentedProp(_ input: SceneInput) -> PresentedProp? {
        guard let suspect = input.answeringSuspect,
              case .present(let proof, _, _)? = input.pendingMove
        else { return nil }
        let evidence: EvidenceID? = if case .evidence(let id) = proof { id } else { nil }
        let messages = input.state?.transcripts.values.reduce(0) { $0 + $1.count } ?? 0
        return PresentedProp(to: suspect, evidence: evidence, token: token(count: messages, suspect: suspect))
    }

    /// Stable for one presentation, different for the next: every completed exchange adds two messages.
    static func token(count: Int, suspect: SuspectID) -> UUID {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in suspect.rawValue.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        let n = UInt64(truncatingIfNeeded: count)
        func bytes(_ v: UInt64) -> [UInt8] { (0..<8).map { UInt8(truncatingIfNeeded: v >> (8 * $0)) } }
        let all = bytes(n) + bytes(hash)
        return UUID(uuid: (all[0], all[1], all[2], all[3], all[4], all[5], all[6], all[7],
                           all[8], all[9], all[10], all[11], all[12], all[13], all[14], all[15]))
    }

    // MARK: Suspects

    private static func restingVisuals(_ input: SceneInput) -> [SuspectID: SuspectVisual] {
        guard let caseFile = input.caseFile else { return [:] }
        return Dictionary(uniqueKeysWithValues: caseFile.suspects.map { ($0.id, SuspectVisual()) })
    }

    private static func suspectVisuals(_ input: SceneInput) -> [SuspectID: SuspectVisual] {
        guard let caseFile = input.caseFile else { return [:] }
        let held = heldProofs(input.state)
        var result: [SuspectID: SuspectVisual] = [:]
        for suspect in caseFile.suspects {
            let transcript = input.state?.transcripts[suspect.id] ?? []
            var visual = SuspectVisual()
            visual.mood = mood(for: suspect, transcript: transcript, held: held, input: input)
            visual.isSubdued = !brokenMemories(transcript).isEmpty
            visual.isSelected = input.selectedSuspect == suspect.id
            visual.activity = activity(for: suspect.id, input: input)
            if visual.activity == .talking { visual.talkPulse = input.talkPulse }
            result[suspect.id] = visual
        }
        return result
    }

    private static func activity(for suspect: SuspectID, input: SceneInput) -> Activity {
        if input.answeringSuspect == suspect { return input.isStreaming ? .talking : .thinking }
        if input.selectedSuspect == suspect { return .listening }
        return .idle
    }

    /// PLAN-3D 1.6. Reads only what the player can see: replies, origins, what was presented and
    /// what is in the notebook. Never a claim's kind.
    static func mood(for suspect: Suspect, transcript: [ChatMessage], held: Set<Proof>,
                     input: SceneInput) -> Mood {
        let inFlight = input.answeringSuspect == suspect.id
        let lastIndex = transcript.lastIndex { if case .suspect = $0.author { true } else { false } }
        let lastReply = lastIndex.flatMap { transcript[$0].reply }

        if let lastReply, !lastReply.brokeMemories.isEmpty, !inFlight { return .caught }

        if input.tellsEnabled, isWorried(suspect, transcript: transcript, held: held, input: input) {
            return .nervous
        }

        if !inFlight, let lastIndex, let reply = lastReply {
            let player = transcript[..<lastIndex].last { $0.author == .player }
            let dodged: Bool = switch reply.origin {
            case .fallback: true
            default: false
            }
            if dodged || reply.text == suspect.fallbackLines.deflect || reply.claims.isEmpty
                || (player?.presented != nil && reply.brokeMemories.isEmpty) {
                return .evasive
            }
        }
        return .calm
    }

    private static func isWorried(_ suspect: Suspect, transcript: [ChatMessage], held: Set<Proof>,
                                  input: SceneInput) -> Bool {
        guard !held.isEmpty else { return false }
        let broken = brokenMemories(transcript)
        var shown = Set(transcript.compactMap(\.presented))
        if input.answeringSuspect == suspect.id, case .present(let proof, _, _)? = input.pendingMove {
            shown.insert(proof)
        }
        return suspect.memories.contains { memory in
            guard !broken.contains(memory.id) else { return false }
            return breakers(of: memory).contains { held.contains($0) && !shown.contains($0) }
        }
    }

    static func breakers(of memory: Memory) -> [Proof] {
        switch memory.policy {
        case .truthful: []
        case .lie(_, _, let brokenBy): brokenBy
        case .withhold(_, _, let unlockedBy): unlockedBy
        }
    }

    private static func brokenMemories(_ transcript: [ChatMessage]) -> Set<MemoryID> {
        Set(transcript.flatMap { $0.reply?.brokeMemories ?? [] })
    }

    /// Every proof the notebook could present.
    private static func heldProofs(_ state: GameState?) -> Set<Proof> {
        guard let state else { return [] }
        return Set(state.notebook.flatMap { state.proof(for: $0) })
    }

    // MARK: Evidence

    private static func evidenceVisuals(_ input: SceneInput) -> [EvidenceID: EvidenceVisual] {
        guard let caseFile = input.caseFile else { return [:] }
        var result: [EvidenceID: EvidenceVisual] = [:]
        for item in caseFile.evidence {
            if input.phase == .investigation, input.examining == item.id {
                result[item.id] = .examining
            } else if input.state?.hasCollected(item.id) == true {
                result[item.id] = .collected
            } else {
                result[item.id] = .undiscovered
            }
        }
        return result
    }

    /// The pieces of torn items (D33): each glints where it lies until it is taken. Empty for a case with
    /// none. The torn item itself has no prop; it is in `evidence` like any item, collected once whole.
    private static func pieceVisuals(_ input: SceneInput) -> [PieceID: EvidenceVisual] {
        guard let caseFile = input.caseFile else { return [:] }
        var result: [PieceID: EvidenceVisual] = [:]
        for item in caseFile.evidence {
            for piece in item.pieces ?? [] {
                result[piece.id] = input.state?.hasFound(piece.id) == true ? .collected : .undiscovered
            }
        }
        return result
    }

    // MARK: Reveal

    /// After a wrong culprit the reveal holds at its first beat until the player reopens the case or asks
    /// for the solution (PLAN-GAME 1.3, D4): the hiding place, the prize and the culprit stay unseen.
    private static func applyReveal(_ input: SceneInput, to snapshot: inout SceneSnapshot) {
        let beat: RevealBeat = input.revealStopsAfterAccused ? .accused : (input.revealBeat ?? .restored)
        let outcome = input.state?.verdict?.rules.outcome ?? .wrongCulprit
        snapshot.focus = .reveal(beat)
        snapshot.lighting = .reveal(outcome)
        snapshot.accused = input.accusationCulprit
        snapshot.prize = switch beat {
        case .accused, .hidingPlace: .hidden
        case .prizeFound: .risingFromHide
        case .restored: .onDisplay
        }

        var suspects = restingVisuals(input)
        if let accused = input.accusationCulprit, suspects[accused] != nil {
            var visual = SuspectVisual()
            switch beat {
            case .accused, .hidingPlace, .prizeFound:
                visual.mood = outcome == .solved ? .caught : .evasive
                visual.isSelected = beat == .accused
            case .restored:
                visual.mood = outcome == .wrongCulprit ? .evasive : .caught
                visual.isSubdued = outcome != .wrongCulprit
            }
            suspects[accused] = visual
        }
        if beat == .restored, let culprit = input.caseFile?.solution.culprit {
            snapshot.culprit = culprit
            var visual = suspects[culprit] ?? SuspectVisual()
            visual.mood = .caught
            visual.isSelected = true
            suspects[culprit] = visual
        }
        snapshot.suspects = suspects
    }
}
