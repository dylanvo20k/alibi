// AI/Live/LiveMonologue.swift
// The detective's inner voice on the on-device model. A fresh session per thought, no tools, structured output.
// The prompt holds only the brief (notebook lines and the planner's lead), never the case's ground truth.
// Each field is checked by `MonologueGuard`; anything that fails uses the scripted line instead.
import Foundation
import FoundationModels

@Generable(description: "The detective's private thoughts while reviewing the case notebook")
struct MonologueSpeech {
    @Guide(description: "Two or three short sentences in first person, past tense, hard-boiled noir voice, summing up what the notebook holds. Use only the notebook lines.")
    var recap: String
    @Guide(description: "One or two short sentences in the same voice pointing at the lead. Mention the person or item named in the lead.")
    var nudge: String
}

actor LiveMonologue: Monologuing {
    private let model: SystemLanguageModel
    private let caseFile: CaseFile

    init(caseFile: CaseFile) {
        self.model = SystemLanguageModel(useCase: .general, guardrails: .default)
        self.caseFile = caseFile
    }

    static let instructions = """
    You are the inner voice of a weary, dry-witted detective in a family-friendly mystery party game, \
    thinking to yourself in 1940s noir style. Keep it short and atmospheric. Use only the notebook lines and the \
    lead in the prompt. Never guess or hint who is responsible. Never invent names, times, places or items.
    """

    static func prompt(for brief: MonologueBrief) -> String {
        var lines = ["Case: \(brief.caseTitle)", "Notebook:"]
        if brief.notebook.isEmpty {
            lines.append("(empty)")
        } else {
            lines += brief.notebook.map { "- \($0)" }
        }
        lines.append("Lead to point at: \(brief.lead.plainText)")
        lines.append(strengthLine(brief.strength))
        lines.append("Think it over.")
        return lines.joined(separator: "\n")
    }

    /// How specific the pointer may be.
    static func strengthLine(_ strength: HintStrength) -> String {
        switch strength {
        case .nudge: "Point at the lead vaguely. Do not name any person, item, room or subject."
        case .direction: "Point at the lead by naming only the person or place it names."
        case .answer: "Say plainly what to do next, naming what the lead names."
        }
    }

    func think(_ brief: MonologueBrief, hintNumber: Int) async -> MonologueThought {
        let fallback = ScriptedMonologue.thought(for: brief, hintNumber: hintNumber)
        guard model.isAvailable else { return fallback }
        do {
            let session = LanguageModelSession(model: model, tools: [], instructions: Instructions(Self.instructions))
            session.transcriptErrorHandlingPolicy = .revertTranscript
            let options = GenerationOptions(samplingMode: .random(probabilityThreshold: 0.9), temperature: 0.7,
                                            maximumResponseTokens: 220, toolCallingMode: .disallowed)
            let response = try await session.respond(to: Prompt(Self.prompt(for: brief)),
                                                     generating: MonologueSpeech.self, options: options,
                                                     contextOptions: ContextOptions(includeSchemaInPrompt: true))
            let speech = response.content
            let recapOK = MonologueGuard.accepts(speech.recap, brief: brief, caseFile: caseFile)
            let nudgeOK = MonologueGuard.accepts(speech.nudge, brief: brief, caseFile: caseFile)
                && MonologueGuard.staysOnLead(speech.nudge, lead: brief.lead)
                && (brief.strength != .nudge || MonologueGuard.staysVague(speech.nudge, caseFile: caseFile))
            guard recapOK || nudgeOK else { return fallback }
            return MonologueThought(
                recap: recapOK ? speech.recap.trimmingCharacters(in: .whitespacesAndNewlines) : fallback.recap,
                nudge: nudgeOK ? speech.nudge.trimmingCharacters(in: .whitespacesAndNewlines) : fallback.nudge,
                lead: brief.lead,
                origin: .model)
        } catch {
            return fallback
        }
    }
}
