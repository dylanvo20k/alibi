// Features/Nemesis/Model/NemesisCast.swift
// The two characters who return in every case, whatever the case file says.
import Foundation

/// Who says a callback line: a recurring character, or a returning suspect.
struct CallbackSpeaker: Codable, Sendable, Hashable {
    var name: String
    var role: String
    /// One or two sentences on how they talk, for the model's instructions.
    var voice: String
}

enum NemesisCast {
    /// The rival detective: keeps her own file on the player and comments on every verdict.
    static let rival = CallbackSpeaker(
        name: "Inspector Odile Marsh",
        role: "County police inspector, and your rival",
        voice: "Dry, clipped and competitive. Never says please. Keeps score and enjoys reminding you of it."
    )

    /// The fixer: turns up after every case to smooth over what the detective left behind.
    static let fixer = CallbackSpeaker(
        name: "Lowell Crane",
        role: "A fixer who tidies up after scandals",
        voice: "Smooth, unhurried and faintly amused. Calls the detective \"friend\". Talks about favours and debts."
    )

    static var all: [CallbackSpeaker] { [rival, fixer] }

    /// Short forms the characters go by, so a line saying "Marsh" is still recognised as naming her.
    static let shortNames: [String: String] = [
        rival.name: "Marsh",
        fixer.name: "Crane",
    ]
}
