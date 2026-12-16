import Foundation

/// A plain reading of the device hinge, free of SwiftUI so the policy can be tested.
/// `nil` everywhere a hinge reading is optional means "this device or window has no hinge".
struct HingeReading: Equatable, Sendable {
    enum Status: Equatable, Sendable { case closed, partiallyOpen, fullyOpen }
    var status: Status
    /// The hinge angle in degrees, as the system reports it.
    var degrees: Double
}

/// Decides when the investigation becomes the interrogation table: the device stands half open
/// (tent or laptop pose), the suspect sits on the upright half and the notebook lies on the flat half.
///
/// The hinge status is the main signal. The angle only trims the extremes, with a little hysteresis so
/// the layout does not flicker while the player is still moving the hinge.
enum TentPolicy {
    /// Angles at which a partially open hinge enters the table pose.
    static let enterBand: ClosedRange<Double> = 35...155
    /// Once in the table pose, it stays until the angle leaves this wider band.
    static let exitBand: ClosedRange<Double> = 25...165

    /// Whether the hinge describes a tent or laptop pose, given whether it did a moment ago.
    static func isTablePose(_ reading: HingeReading?, wasTable: Bool) -> Bool {
        guard let reading, reading.status == .partiallyOpen else { return false }
        return (wasTable ? exitBand : enterBand).contains(reading.degrees)
    }

    /// Whether the shell should show the interrogation table now.
    /// - Parameters:
    ///   - enabled: the feature flag.
    ///   - tablePose: the result of `isTablePose`.
    ///   - isRegularWidth: the table needs the inner display; the outer display never shows it.
    ///   - isInvestigating: the table only replaces the investigation panel.
    static func showsTable(enabled: Bool, tablePose: Bool, isRegularWidth: Bool, isInvestigating: Bool) -> Bool {
        enabled && tablePose && isRegularWidth && isInvestigating
    }
}

/// What lies on the table in front of the player: the notebook entries that can be presented, in the
/// order a detective would reach for them.
enum TableHand {
    /// Evidence first (in the order it was found), then what the suspect across the table said,
    /// then what the others said, then confirmed contradictions.
    static func deal(_ notebook: [NotebookEntry], facing suspect: SuspectID?) -> [NotebookEntry] {
        func rank(_ entry: NotebookEntry) -> Int {
            switch entry.content {
            case .evidence: 0
            case .statement(let statement): statement.suspect == suspect ? 1 : 2
            case .contradiction: 3
            }
        }
        // Stable: enumerated offsets keep the notebook order inside each rank.
        return notebook.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }
}

/// The caption under the suspect on the upright half: what they are saying right now, or last said.
enum TableCaption {
    enum Line: Equatable, Sendable {
        /// Nobody is seated across the table.
        case empty
        /// The suspect is working on an answer and nothing has streamed yet.
        case thinking
        /// Words, live or finished.
        case speech(String, live: Bool)
        /// No reply yet: an invitation to ask.
        case prompt
    }

    static func line(facing suspect: SuspectID?, transcript: [ChatMessage], answering: SuspectID?,
                     streamingText: String?) -> Line {
        guard let suspect else { return .empty }
        if answering == suspect {
            let text = streamingText ?? ""
            return text.isEmpty ? .thinking : .speech(text, live: true)
        }
        if let last = transcript.last(where: { $0.author == .suspect(suspect) }) {
            return .speech(last.text, live: false)
        }
        return .prompt
    }
}
