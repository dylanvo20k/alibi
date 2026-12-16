// Features/IntentsWidgets/App/AlibiIntents.swift
// Intents that open the game where the player wants to be. They never send a question themselves:
// the question is typed in for the player to read and send, so a misheard Siri phrase costs nothing.
import AppIntents
import Foundation

struct AskWhereaboutsIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Where They Were"
    static let description = IntentDescription("Opens Alibi on a suspect with \"Where were you when it went missing?\" typed in, ready to send.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    static let question = "Where were you when it went missing?"

    @Parameter(title: "Suspect")
    var suspect: SuspectEntity

    init() {}

    init(suspect: SuspectEntity) {
        self.suspect = suspect
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$suspect) where they were")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentRouter.shared.submit(.ask(suspect: suspect.id, question: Self.question))
        return .result()
    }
}

struct AskSuspectIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask a Suspect"
    static let description = IntentDescription("Opens Alibi on a suspect with your question typed in, ready to send.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "Suspect")
    var suspect: SuspectEntity

    @Parameter(title: "Question", requestValueDialog: "What do you want to ask?")
    var question: String?

    init() {}

    static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$suspect) \(\.$question)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let text = question?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = text.map { String($0.prefix(AlibiLink.questionLimit)) }
        IntentRouter.shared.submit(.ask(suspect: suspect.id, question: trimmed?.isEmpty == true ? nil : trimmed))
        return .result()
    }
}

struct OpenCaseBoardIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Case Board"
    static let description = IntentDescription("Opens your current case in Alibi.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentRouter.shared.submit(.board)
        return .result()
    }
}

struct AlibiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AskWhereaboutsIntent(), phrases: [
            "Ask \(\.$suspect) where they were in \(.applicationName)",
            "Ask \(\.$suspect) for an alibi in \(.applicationName)",
            "Where was \(\.$suspect) in \(.applicationName)",
        ], shortTitle: "Ask Where They Were", systemImageName: "questionmark.bubble")
        AppShortcut(intent: AskSuspectIntent(), phrases: [
            "Question \(\.$suspect) in \(.applicationName)",
            "Interrogate \(\.$suspect) in \(.applicationName)",
        ], shortTitle: "Question a Suspect", systemImageName: "person.wave.2")
        AppShortcut(intent: OpenCaseBoardIntent(), phrases: [
            "Open my case board in \(.applicationName)",
            "Show my case in \(.applicationName)",
        ], shortTitle: "Case Board", systemImageName: "rectangle.on.rectangle.angled")
    }
}
