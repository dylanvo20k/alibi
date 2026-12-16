import Foundation

/// One of the two detectives racing on the same case.
enum Detective: Int, CaseIterable, Codable, Sendable, Hashable, Identifiable {
    case one, two

    var id: Int { rawValue }
    var other: Detective { self == .one ? .two : .one }
    var title: String { self == .one ? "Detective 1" : "Detective 2" }
    var shortTitle: String { self == .one ? "D1" : "D2" }
}

/// How the two detectives share the device.
enum HotseatStyle: String, Codable, Sendable {
    /// Both play at once, one per half of the unfolded display.
    case simultaneous
    /// One phone, passed between turns behind a curtain.
    case turns
}

/// Where the race stands.
enum HotseatStanding: Codable, Sendable, Hashable {
    case racing
    case won(Detective)
    case draw
}

/// The rules of a two-detective race, independent of any view or store. Pure value type.
///
/// - First accusation graded `.solved` wins at once.
/// - Any other accusation puts that detective out; their verdict stays sealed until the match ends.
/// - When both are out, the better outcome wins (right culprit with a weak case beats a wrong culprit);
///   equal outcomes are a draw.
/// - In turns, a turn is `movesPerTurn` answered moves (questions or presentations). Searching the scene
///   is free. A detective who keeps asking past the limit borrows from their next turn, so there is no
///   advantage in ignoring the pass.
struct HotseatMatch: Codable, Sendable, Equatable {
    static let defaultMovesPerTurn = 2

    private(set) var style: HotseatStyle
    let movesPerTurn: Int
    /// Whose turn it is (turns only; in simultaneous play it is the last detective handed the phone).
    private(set) var active: Detective = .one
    /// Moves made in the current turn, including any carried debt.
    private(set) var movesThisTurn = 0
    /// True while the curtain is up between turns.
    private(set) var awaitingHandoff: Bool
    /// Moves made over the whole match, per detective.
    private(set) var totalMoves: [Detective: Int] = [.one: 0, .two: 0]
    /// Moves made beyond a turn's allowance, charged to the detective's next turn.
    private(set) var debt: [Detective: Int] = [.one: 0, .two: 0]
    private(set) var outcomes: [Detective: Outcome] = [:]
    private(set) var standing: HotseatStanding = .racing
    /// Turns started, counting the first. For the turn chip.
    private(set) var turnNumber = 1

    init(style: HotseatStyle, movesPerTurn: Int = HotseatMatch.defaultMovesPerTurn) {
        self.style = style
        self.movesPerTurn = max(1, movesPerTurn)
        awaitingHandoff = style == .turns
    }

    var isOver: Bool { standing != .racing }

    var winner: Detective? {
        if case .won(let detective) = standing { return detective }
        return nil
    }

    func hasAccused(_ detective: Detective) -> Bool { outcomes[detective] != nil }

    /// Out of the race: accused without solving it.
    func isOut(_ detective: Detective) -> Bool {
        guard let outcome = outcomes[detective] else { return false }
        return outcome != .solved
    }

    /// Whether this detective may act right now.
    func canAct(_ detective: Detective) -> Bool {
        guard !isOver, !hasAccused(detective) else { return false }
        switch style {
        case .simultaneous: return true
        case .turns: return active == detective && !awaitingHandoff
        }
    }

    var movesLeftThisTurn: Int { max(0, movesPerTurn - movesThisTurn) }

    /// The turn's allowance is used up: the chip asks to pass the phone.
    var turnSpent: Bool { style == .turns && !isPlayingAlone && movesThisTurn >= movesPerTurn }

    /// The rival is out, so turns no longer pass.
    var isPlayingAlone: Bool { !isOver && hasAccused(active.other) }

    // MARK: Changes

    /// Switching to turns raises the curtain so the next player does not see the other's notebook.
    mutating func setStyle(_ new: HotseatStyle) {
        guard new != style else { return }
        style = new
        switch new {
        case .simultaneous:
            awaitingHandoff = false
        case .turns:
            if !isOver {
                if hasAccused(active), !hasAccused(active.other) { active = active.other }
                awaitingHandoff = true
                movesThisTurn = debt[active] ?? 0
                debt[active] = 0
            }
        }
    }

    /// Records answered moves. In turns, moves by the active detective count against the turn.
    mutating func recordMoves(_ count: Int, by detective: Detective) {
        guard count > 0 else { return }
        totalMoves[detective, default: 0] += count
        guard style == .turns, detective == active else { return }
        movesThisTurn += count
    }

    /// Ends the current turn and raises the curtain for the other detective, unless they are out.
    mutating func endTurn() {
        guard style == .turns, !isOver else { return }
        if isPlayingAlone {
            movesThisTurn = 0
            return
        }
        debt[active] = max(0, movesThisTurn - movesPerTurn)
        let next = active.other
        turnNumber += 1
        active = next
        movesThisTurn = debt[next] ?? 0
        debt[next] = 0
        awaitingHandoff = true
    }

    /// The next detective has taken the phone.
    mutating func beginTurn() {
        awaitingHandoff = false
    }

    /// Records a graded accusation. Returns the standing after it.
    @discardableResult
    mutating func recordAccusation(_ outcome: Outcome, by detective: Detective) -> HotseatStanding {
        guard !isOver, !hasAccused(detective) else { return standing }
        outcomes[detective] = outcome
        if outcome == .solved {
            standing = .won(detective)
            awaitingHandoff = false
            active = detective
            return standing
        }
        if let rival = outcomes[detective.other] {
            standing = Self.compare(outcome, by: detective, with: rival)
            awaitingHandoff = false
            return standing
        }
        // Out; the rival plays on alone.
        if style == .turns {
            debt[detective] = 0
            active = detective.other
            movesThisTurn = debt[active] ?? 0
            debt[active] = 0
            turnNumber += 1
            awaitingHandoff = true
        }
        return standing
    }

    /// The only way to finish with neither detective solving: both are out.
    static func rank(_ outcome: Outcome) -> Int {
        switch outcome {
        case .solved: 2
        case .rightCulpritWeakCase: 1
        case .wrongCulprit: 0
        }
    }

    private static func compare(_ a: Outcome, by detective: Detective, with b: Outcome) -> HotseatStanding {
        let ra = rank(a), rb = rank(b)
        if ra == rb { return .draw }
        return ra > rb ? .won(detective) : .won(detective.other)
    }
}
