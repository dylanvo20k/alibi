import Foundation

/// An authored deduction: two notebook items that, put together, prove something neither proves alone.
/// Each slot accepts any one of its proofs, so a deduction can be reached from evidence or from what a
/// suspect said. Deductions live in a sidecar file beside the case (`<case>.deductions.json`).
struct AuthoredDeduction: Codable, Sendable, Hashable, Identifiable {
    var id: String
    /// Exactly two slots. A pair of notebook items forms the deduction when one item fills each slot.
    var slots: [[Proof]]
    /// Short card title, e.g. "The till alibi fails".
    var title: String
    /// The canonical sentence. The model may rephrase it; times and names must survive.
    var text: String
    /// Proof groups this deduction counts toward when cited in an accusation.
    var supports: [ProofGroup.Kind]
    /// The suspect the deduction is about, if any (used for the card and the phrasing prompt).
    var about: SuspectID?
}

struct DeductionBook: Codable, Sendable, Hashable {
    var caseID: String
    var deductions: [AuthoredDeduction]

    static let empty = DeductionBook(caseID: "", deductions: [])
}

/// A deduction the player has formed. Its ID doubles as the notebook-style citation ID.
struct CraftedDeduction: Codable, Sendable, Hashable, Identifiable {
    enum Origin: String, Codable, Sendable { case model, authored }

    var id: UUID
    var deduction: String              // AuthoredDeduction.id
    var title: String
    var text: String                   // as phrased for the player
    /// The two notebook entries it was made from.
    var inputs: [UUID]
    /// The proofs behind those inputs. Presenting a deduction presents one of these.
    var proofs: [Proof]
    var supports: [ProofGroup.Kind]
    var origin: Origin
}

/// What the engine says about a pair of notebook items.
enum CraftOutcome: Sendable, Hashable {
    /// The pair forms this deduction. `proofs` are the proofs of the two items, in slot order.
    case formed(AuthoredDeduction, proofs: [Proof])
    /// The pair forms a deduction the player already holds.
    case alreadyKnown(AuthoredDeduction)
    /// No deduction; `warm` is true when at least one item belongs to some deduction not yet formed.
    case nothing(warm: Bool)
    /// The pair cannot be combined (same item twice, or an item that carries no proof).
    case invalid
}
