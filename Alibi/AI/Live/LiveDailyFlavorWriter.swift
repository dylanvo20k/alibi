// AI/Live/LiveDailyFlavorWriter.swift
// Dresses a daily case with a teaser and voice lines. It sees only public facts (event, object, names,
// roles); `DailyFlavorCheck` vets every line and the engine validator re-checks the dressed case.
import Foundation
import FoundationModels

@Generable(description: "Atmosphere for a cozy detective puzzle set at an observatory party")
struct DailyFlavorDraft {
    @Guide(description: "One vivid sentence setting the mood at the observatory tonight. At most 25 words. Name no one.")
    var teaser: String
    @Guide(description: "For each person in the order given, one or two sentences describing how they talk. Use she or he, not names.",
           .count(3))
    var voices: [String]
}

struct LiveDailyFlavorWriter: DailyFlavorWriting {
    var timeout: Duration = .seconds(12)

    func write(_ brief: DailyFlavorBrief) async -> DailyFlavor? {
        let model = SystemLanguageModel(useCase: .general, guardrails: .default)
        guard model.isAvailable else { return nil }
        let people = brief.people.enumerated()
            .map { "\($0.offset + 1). \($0.element.name), \($0.element.role)" }
            .joined(separator: "\n")
        let prompt = """
            Tonight Pinecrest Observatory holds its \(brief.event). On display is \(brief.objectTitle), \
            \(brief.objectDescription). The people present:
            \(people)
            Write the teaser and one voice description per person.
            """
        let instructions = """
            You write short flavor text for a gentle, family-friendly mystery game. Keep it warm and atmospheric. \
            Do not mention times, keys, rooms below ground, or who might be responsible. Plain sentences only.
            """
        let options = GenerationOptions(samplingMode: .random(top: 20, seed: brief.seed), maximumResponseTokens: 220)
        return await withTaskGroup(of: DailyFlavor?.self) { group in
            group.addTask {
                let session = LanguageModelSession(model: model, tools: [], instructions: Instructions(instructions))
                guard let response = try? await session.respond(
                    to: Prompt(prompt), generating: DailyFlavorDraft.self, options: options) else { return nil }
                let draft = response.content
                var voices: [SuspectID: String] = [:]
                for (person, voice) in zip(brief.people, draft.voices) { voices[person.id] = voice }
                return DailyFlavor(teaser: draft.teaser, voices: voices)
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
