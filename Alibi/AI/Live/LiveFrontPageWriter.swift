// AI/Live/LiveFrontPageWriter.swift
// The morning paper's live writer: one fresh session, the brief's fact lines as the whole prompt, and a
// @Generable front page. Copy that fails `FrontPageGuard` (or any model error) falls back to the template.
import Foundation
import FoundationModels

@Generable(description: "The front page of a small-town morning newspaper reporting how a case ended")
struct FrontPageDraft {
    @Guide(description: "Headline in title case, at most 9 words. Name the accused by surname. No quotation marks.")
    var headline: String
    @Guide(description: "One sentence below the headline that adds the key detail")
    var deck: String
    @Guide(description: "Byline: the word By and an invented reporter's name, for example By Ada Finch")
    var byline: String
    @Guide(description: "First paragraph, two or three sentences: who was accused and how the case ended")
    var lead: String
    @Guide(description: "Second paragraph, two or three sentences: the evening's events and what came out under questioning")
    var follow: String
}

actor LiveFrontPageWriter: FrontPageWriting {
    private let model: SystemLanguageModel
    private let fallback: any FrontPageWriting
    private let suspectNames: [String]

    init(model: SystemLanguageModel = .default, suspectNames: [String], fallback: any FrontPageWriting = TemplateFrontPageWriter()) {
        self.model = model
        self.suspectNames = suspectNames
        self.fallback = fallback
    }

    static let instructions = """
        You write the front page of a small-town morning newspaper in a crisp, old-fashioned style. \
        Report only the facts you are given. Do not invent people, times, places, quotes or events. \
        If a fact says the accusation was wrong, do not say who did it. Keep every sentence short.
        """

    static func prompt(for brief: HeadlineBrief) -> String {
        "Facts for this morning's lead story:\n" + brief.factLines.map { "- " + $0 }.joined(separator: "\n")
    }

    func write(_ brief: HeadlineBrief) async -> FrontPage {
        guard case .available = model.availability else { return await fallback.write(brief) }
        let session = LanguageModelSession(model: model, tools: [], instructions: Instructions(Self.instructions))
        let options = GenerationOptions(samplingMode: .random(probabilityThreshold: 0.8), temperature: 0.7,
                                        maximumResponseTokens: 450, toolCallingMode: .disallowed)
        do {
            let response = try await session.respond(to: Prompt(Self.prompt(for: brief)), generating: FrontPageDraft.self, options: options)
            let d = response.content
            let raw = FrontPageCopy(headline: d.headline, deck: d.deck, byline: d.byline, lead: d.lead, follow: d.follow)
            let copy = try FrontPageGuard.check(raw, against: brief, allSuspectNames: suspectNames)
            return brief.page(from: copy, origin: .model)
        } catch {
            return await fallback.write(brief)
        }
    }
}

extension HeadlineFeature {
    /// The writer for this game's AI mode.
    static func writer(for mode: AIMode, caseFile: CaseFile) -> any FrontPageWriting {
        switch mode {
        case .live: LiveFrontPageWriter(suspectNames: caseFile.suspects.map(\.name))
        case .scripted: TemplateFrontPageWriter()
        }
    }
}
