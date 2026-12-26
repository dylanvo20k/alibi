// AlibiTests/Engine/TornEvidenceSupport.swift
// Torn evidence (docs/DECISIONS.md D33) for the test-side players, and a small torn fixture.
import Foundation
@testable import Alibi

/// `MiniCase` with its note torn in three. The note is the only way into Ada's guarded key memory, which is
/// the means group, so the case needs the whole note for a three-group finish. Nothing but the note is torn;
/// the other items stay in hand from the start, as in `MiniCase`.
enum TornCase {
    static let note = EvidenceID(rawValue: "note")
    static let top = PieceID(rawValue: "note-top")
    static let middle = PieceID(rawValue: "note-middle")
    static let bottom = PieceID(rawValue: "note-bottom")
    static let pieces = [top, middle, bottom]

    static func piece(_ id: PieceID, _ title: String, _ detail: String) -> EvidencePiece {
        EvidencePiece(id: id, title: title, detail: detail)
    }

    static func make(questions: Int = 6) -> CaseFile {
        var c = MiniCase.make(questions: questions)
        tear(&c, "note", into: [
            piece(top, "Scrap: a greeting", "The top of a sheet. It begins: Dear B."),
            piece(middle, "Scrap: a sum", "The middle of a sheet. A column of figures, added twice."),
            piece(bottom, "Scrap: a signature", "The foot of a sheet. It is signed with one initial."),
        ])
        return c
    }

    /// Makes `evidence` a torn item that is found, not given.
    static func tear(_ c: inout CaseFile, _ evidence: String, into pieces: [EvidencePiece]) {
        guard let index = c.evidence.firstIndex(where: { $0.id.rawValue == evidence }) else { return }
        c.evidence[index].availableAtStart = false
        c.evidence[index].detail = "A note in three scraps, whole again: Dear B, the sum is right. A."
        c.evidence[index].pieces = pieces
    }

    static func entries(of evidence: EvidenceID, in state: GameState) -> [NotebookEntry] {
        state.notebook.filter { $0.content == .evidence(evidence) }
    }
}
