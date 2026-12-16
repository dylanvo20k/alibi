// Features/IntentsWidgets/App/CaseBoardBuilder.swift
// Game state -> the widget's case board. Uses only what the player has seen: questions asked,
// replies in which a story broke, and the notebook. Never a claim's kind or the solution.
import Foundation

enum CaseBoardBuilder {
    static func snapshot(caseFile: CaseFile?, state: GameState?, phase: GameStore.Phase,
                         now: Date = .now) -> CaseBoardSnapshot {
        guard let caseFile, let state else { return .empty(now: now) }
        let cards = caseFile.suspects.map { suspect in
            card(for: suspect, transcript: state.transcripts[suspect.id] ?? [],
                 questionsLeft: state.questionsLeft[suspect.id] ?? caseFile.questionsPerSuspect,
                 total: caseFile.questionsPerSuspect)
        }
        var evidence = 0, statements = 0, contradictions = 0
        for entry in state.notebook {
            switch entry.content {
            case .evidence: evidence += 1
            case .statement: statements += 1
            case .contradiction: contradictions += 1
            }
        }
        return CaseBoardSnapshot(caseID: caseFile.id, caseTitle: caseFile.title,
                                 stage: stage(phase: phase, verdict: state.verdict), suspects: cards,
                                 evidenceFound: evidence, evidenceTotal: caseFile.evidence.count,
                                 statementsPinned: statements, contradictionsFound: contradictions,
                                 updatedAt: now)
    }

    static func stage(phase: GameStore.Phase, verdict: Verdict?) -> CaseBoardSnapshot.Stage {
        if let verdict {
            switch verdict.rules.outcome {
            case .solved: return .solved
            case .rightCulpritWeakCase: return .weakCase
            case .wrongCulprit: return .wrongCulprit
            }
        }
        switch phase {
        case .home: return .noCase
        case .briefing: return .briefing
        case .investigation, .verdict: return .investigating
        }
    }

    static func card(for suspect: Suspect, transcript: [ChatMessage], questionsLeft: Int,
                     total: Int) -> CaseBoardSnapshot.SuspectCard {
        let broke = transcript.contains { !($0.reply?.brokeMemories.isEmpty ?? true) }
        let spoken = transcript.contains { $0.author == .player }
        let standing: CaseBoardSnapshot.Standing = broke ? .storyBroken : (spoken ? .questioned : .unquestioned)
        return CaseBoardSnapshot.SuspectCard(
            id: suspect.id.rawValue, name: suspect.name, shortName: shortName(suspect.name), role: suspect.role,
            questionsAsked: max(0, total - questionsLeft), questionsTotal: total, standing: standing,
            face: face(for: suspect.id))
    }

    /// "Dr. Imogen Vance" -> "Imogen". Honorifics are skipped; a single word is kept as is.
    static func shortName(_ name: String) -> String {
        let honorifics: Set<String> = ["dr", "mr", "mrs", "ms", "miss", "mx", "prof", "sir", "lady", "lord"]
        let words = name.split(separator: " ").map(String.init)
        let first = words.first { !honorifics.contains($0.lowercased().trimmingCharacters(in: .punctuationCharacters)) }
        return first ?? name
    }

    /// The figure's colours and hair from the diorama, so the widget face matches the 3D suspect.
    static func face(for suspect: SuspectID) -> FaceStyle {
        guard let spec = FigureSpec.spec(for: suspect) else { return .fallback(for: suspect.rawValue) }
        let hair: FaceStyle.Hair = switch spec.hair {
        case .silverBun: .silverBun
        case .flatCap: .flatCap
        case .slick: .slick
        }
        let accessory: FaceStyle.Accessory = switch spec.accessory {
        case .collarAndGlasses: .glasses
        case .beltAndKeys: .keys
        case .shirtAndBowTie: .bowTie
        }
        return FaceStyle(skin: Palette.hex(spec.skin.color), coat: Palette.hex(spec.coat.color),
                         hair: hair, accessory: accessory)
    }
}
