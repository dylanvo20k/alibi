// Features/IntentsWidgets/Board/CaseBoardSnapshot.swift
// The case board as the Home Screen widget sees it: a small, self-contained value the app writes
// whenever play changes. Compiled into both the app and the widget extension, so it depends on
// nothing but Foundation (no case contracts, no engine).
import Foundation

struct CaseBoardSnapshot: Codable, Equatable, Sendable {
    enum Stage: String, Codable, Sendable {
        case noCase, briefing, investigating, solved, weakCase, wrongCulprit

        var isClosed: Bool { self == .solved || self == .weakCase || self == .wrongCulprit }
    }

    /// How far the player has got with one suspect. Built only from what the player has seen.
    enum Standing: String, Codable, Sendable {
        case unquestioned, questioned, storyBroken
    }

    struct SuspectCard: Codable, Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        /// First name for tight layouts ("Theo").
        var shortName: String
        var role: String
        var questionsAsked: Int
        var questionsTotal: Int
        var standing: Standing
        var face: FaceStyle

        var questionsLeft: Int { max(0, questionsTotal - questionsAsked) }
    }

    var caseID: String?
    var caseTitle: String
    var stage: Stage
    var suspects: [SuspectCard]
    var evidenceFound: Int
    var evidenceTotal: Int
    var statementsPinned: Int
    var contradictionsFound: Int
    var updatedAt: Date

    /// One line for the widget: where the case stands.
    var headline: String {
        switch stage {
        case .noCase: return "No open case"
        case .briefing: return "Briefing open"
        case .investigating:
            let broken = suspects.filter { $0.standing == .storyBroken }.count
            if broken > 0 { return broken == 1 ? "1 story broken" : "\(broken) stories broken" }
            let asked = suspects.filter { $0.standing != .unquestioned }.count
            return asked == 0 ? "No one questioned yet" : "\(asked) of \(suspects.count) questioned"
        case .solved: return "Case solved"
        case .weakCase: return "Right suspect, weak case"
        case .wrongCulprit: return "Wrong suspect named"
        }
    }

    /// "3/5 clues". Empty before a case starts.
    var evidenceLine: String {
        stage == .noCase ? "" : "\(evidenceFound)/\(evidenceTotal) clues"
    }

    /// The board before any case is open.
    static func empty(now: Date = .now) -> CaseBoardSnapshot {
        CaseBoardSnapshot(caseID: nil, caseTitle: "Alibi", stage: .noCase, suspects: [],
                          evidenceFound: 0, evidenceTotal: 0, statementsPinned: 0,
                          contradictionsFound: 0, updatedAt: now)
    }

    /// A mid-investigation board for widget placeholders and the gallery. Colours mirror the scene
    /// palette's figure colours.
    static let sample = CaseBoardSnapshot(
        caseID: "halley-lens", caseTitle: "The Halley Lens", stage: .investigating,
        suspects: [
            SuspectCard(id: "vance", name: "Dr. Imogen Vance", shortName: "Imogen", role: "Curator",
                        questionsAsked: 4, questionsTotal: 10, standing: .storyBroken,
                        face: FaceStyle(skin: 0xF0C9A8, coat: 0x2A9A93, hair: .silverBun, accessory: .glasses)),
            SuspectCard(id: "park", name: "Theo Park", shortName: "Theo", role: "Night caretaker",
                        questionsAsked: 2, questionsTotal: 10, standing: .questioned,
                        face: FaceStyle(skin: 0xC98F6B, coat: 0xD9842E, hair: .flatCap, accessory: .keys)),
            SuspectCard(id: "bell", name: "Marcus Bell", shortName: "Marcus", role: "Collector",
                        questionsAsked: 0, questionsTotal: 10, standing: .unquestioned,
                        face: FaceStyle(skin: 0x8A5A3C, coat: 0xD85A72, hair: .slick, accessory: .bowTie)),
        ],
        evidenceFound: 3, evidenceTotal: 5, statementsPinned: 2, contradictionsFound: 1,
        updatedAt: Date(timeIntervalSince1970: 0))
}

/// Enough to draw a suspect's face in two dimensions, matching the peg-doll figure in the diorama.
struct FaceStyle: Codable, Equatable, Sendable {
    enum Hair: String, Codable, Sendable { case silverBun, flatCap, slick, short }
    enum Accessory: String, Codable, Sendable { case glasses, keys, bowTie, none }

    /// sRGB hex, 0xRRGGBB.
    var skin: UInt32
    var coat: UInt32
    var hair: Hair
    var accessory: Accessory

    /// Components in 0...1.
    static func components(_ hex: UInt32) -> (red: Double, green: Double, blue: Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    /// A stable look for a suspect the scene has no figure for: picked from the id, never random.
    static func fallback(for id: String) -> FaceStyle {
        let skins: [UInt32] = [0xF0C9A8, 0xC98F6B, 0x8A5A3C]
        let coats: [UInt32] = [0x46538A, 0x7A1F33, 0x4A2F22]
        let seed = id.unicodeScalars.reduce(UInt32(7)) { ($0 &* 31) &+ $1.value }
        return FaceStyle(skin: skins[Int(seed % 3)], coat: coats[Int((seed / 3) % 3)], hair: .short, accessory: .none)
    }
}

extension CaseBoardSnapshot.SuspectCard {
    /// Under the face on the board.
    var statusText: String {
        switch standing {
        case .storyBroken: "Story broken"
        case .questioned: questionsLeft == 0 ? "No questions left" : "\(questionsLeft) left"
        case .unquestioned: "Not asked"
        }
    }
}
