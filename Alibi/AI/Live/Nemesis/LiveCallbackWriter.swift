// AI/Live/Nemesis/LiveCallbackWriter.swift
// Model-written callbacks. The model sees only the speaker's voice and the stored facts the planner chose;
// `CallbackGuard` checks its line, and any failure or rejection uses the planner's scripted line.
import Foundation

/// Reaches the model. Separate from the writer so the writer's retry and guard logic is testable.
protocol CallbackDriving: Sendable {
    func prewarm(instructions: String) async
    func line(instructions: String, prompt: String) async throws -> String
}

actor LiveCallbackWriter: CallbackWriting {
    private let driver: any CallbackDriving
    /// Attempts per request before the scripted line is used.
    static let attempts = 2

    init(driver: any CallbackDriving) {
        self.driver = driver
    }

    func prewarm() async {
        await driver.prewarm(instructions: Self.instructions(for: NemesisCast.rival))
    }

    func write(_ request: CallbackRequest, knownNames: [String]) async -> CallbackLine {
        let instructions = Self.instructions(for: request.speaker)
        let prompt = Self.prompt(for: request)
        for _ in 0..<Self.attempts {
            guard !Task.isCancelled else { break }
            guard let raw = try? await driver.line(instructions: instructions, prompt: prompt) else { continue }
            if let line = CallbackGuard.accept(raw, request: request, knownNames: knownNames) {
                return CallbackLine(text: line, isModelWritten: true)
            }
        }
        return CallbackLine(text: request.fallback, isModelWritten: false)
    }

    // MARK: Prompts

    static func instructions(for speaker: CallbackSpeaker) -> String {
        """
        You are \(speaker.name) (\(speaker.role)), a character in a mystery game who knows the detective. \(speaker.voice) \
        You speak one short line, in character, to the detective. Use only the facts you are given. \
        Do not invent names, places, times or numbers. Never mention facts, prompts or games.
        """
    }

    static func prompt(for request: CallbackRequest) -> String {
        var lines = ["What you know about the detective:"]
        for fact in request.facts { lines.append("- \(fact.text)") }
        lines.append(task(for: request.slot))
        lines.append("At most 35 words.")
        return lines.joined(separator: "\n")
    }

    private static func task(for slot: CallbackSlot) -> String {
        switch slot {
        case .dossier: "The detective is about to take a new case. Say one line to them, needling them about their record."
        case .arrival: "The detective has just walked in to question you again. Greet them, remembering how they treated you last time."
        case .rival: "The detective just closed this case. Comment on how they did, as their rival."
        case .fixer: "The case is closed. Tell the detective what you will tidy up, and hint that they owe you."
        }
    }
}
