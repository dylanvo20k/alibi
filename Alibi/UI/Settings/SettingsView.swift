// UI/Settings/SettingsView.swift
// Settings (PLAN-GAME 1.5): sound, hints, the feature sections (tone, voice), the tutorial, progress and about.
// Sound is the audio workstream's own section; tone and voice are slots their owners fill.
import SwiftUI

struct SettingsView: View {
    @Environment(FrontDesk.self) private var desk
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Pushed from the pause menu: no Done button of its own.
    var isPushed = false
    @State private var reset = ResetConfirmation()

    var body: some View {
        Form {
            AudioSettingsSection()
                .listRowBackground(Theme.cardBackground)

            Section {
                Toggle(isOn: hints) {
                    Label("Hints", systemImage: "lightbulb")
                }
                ToneSettings()
            } header: {
                Text("Play")
            } footer: {
                Text(SettingsCopy.hintsFooter(cases: desk.campaign.cases))
            }
            .listRowBackground(Theme.cardBackground)

            // A section of its own: nested in "Play", its header and footer would render as plain rows.
            VoiceSettings()
                .listRowBackground(Theme.cardBackground)

            if let tutorial = desk.campaign.cases.first(where: \.meta.isTutorial) {
                Section {
                    Button {
                        desk.campaign.tutorialCompleted = false
                    } label: {
                        Label("Replay Tutorial", systemImage: "graduationcap")
                    }
                    .disabled(!desk.campaign.tutorialCompleted)
                } footer: {
                    Text(desk.campaign.tutorialCompleted
                         ? "Shows the tips again the next time you play \(tutorial.title)."
                         : "Tips show in \(tutorial.title) while Hints is on.")
                }
                .listRowBackground(Theme.cardBackground)
            }

            Section {
                Button(role: .destructive) { reset.begin() } label: {
                    Label("Reset Progress", systemImage: "trash")
                        .foregroundStyle(Theme.alarm)
                }
            } footer: {
                Text("Deletes your stars, seals and every case in progress.")
            }
            .listRowBackground(Theme.cardBackground)

            Section {
                LabeledContent("Version", value: SettingsCopy.version(Bundle.main))
                Text(SettingsCopy.privacyLine(mode: store.mode))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Link(destination: SettingsCopy.privacyURL) {
                    Label("Privacy Policy", systemImage: "hand.raised")
                }
                Link(destination: SettingsCopy.supportURL) {
                    Label("Support", systemImage: "questionmark.circle")
                }
            } header: {
                Text("About")
            }
            .listRowBackground(Theme.cardBackground)
        }
        .nightPanelBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isPushed {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .confirmationDialog("Reset all progress?", isPresented: $reset.isAsking, titleVisibility: .visible) {
            Button("Reset Progress", role: .destructive) { reset.confirm() }
            Button("Cancel", role: .cancel) { reset.cancel() }
        } message: {
            Text("Your stars, seals and saved cases will be deleted.")
        }
        .alert("This can't be undone", isPresented: $reset.isConfirming) {
            Button("Delete Everything", role: .destructive) {
                if reset.confirm() { desk.resetProgress() }
            }
            Button("Cancel", role: .cancel) { reset.cancel() }
        } message: {
            Text("Every case goes back to the start.")
        }
    }

    private var hints: Binding<Bool> {
        Binding(get: { desk.campaign.hints }, set: { desk.campaign.hints = $0 })
    }
}

/// Reset progress asks twice (PLAN-GAME 1.5): a dialog, then an alert.
struct ResetConfirmation: Equatable {
    enum Stage: Equatable { case idle, asking, confirming }
    private(set) var stage: Stage = .idle

    mutating func begin() { stage = .asking }

    /// Moves one stage on. Returns true when the second confirmation was given and progress should be reset.
    @discardableResult
    mutating func confirm() -> Bool {
        switch stage {
        case .idle: return false
        case .asking:
            stage = .confirming
            return false
        case .confirming:
            stage = .idle
            return true
        }
    }

    mutating func cancel() { stage = .idle }

    var isAsking: Bool {
        get { stage == .asking }
        set { if !newValue, stage == .asking { stage = .idle } }
    }

    var isConfirming: Bool {
        get { stage == .confirming }
        set { if !newValue, stage == .confirming { stage = .idle } }
    }
}

enum SettingsCopy {
    static let privacyURL = URL(string: "https://dylanvo20k.github.io/alibi/privacy.html")!
    static let supportURL = URL(string: "https://dylanvo20k.github.io/alibi/support.html")!
    static let privacyLine = "Suspects are performed by the on-device model. Nothing you type leaves this iPhone."
    static let privacyPromise = "Nothing you type leaves this iPhone."

    /// Who plays the suspects, then the privacy promise. A scripted run says so in the title's own words,
    /// so About never claims a model that is not answering.
    static func privacyLine(mode: AIMode) -> String {
        switch mode {
        case .live: privacyLine
        case .scripted(let reason): ModeNoticeView.message(for: reason) + " " + privacyPromise
        }
    }

    static func version(_ bundle: Bundle) -> String {
        let short = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return build.map { "\(short) (\($0))" } ?? short
    }

    /// Names what Hints controls, and the cases that never show the tell.
    static func hintsFooter(cases: [CaseFile]) -> String {
        let base = "Hints shows the nervous tell, the tutorial tips and thoughts offered unasked."
        let noTell = cases.filter { !$0.meta.tellAllowed }.map(\.title)
        guard !noTell.isEmpty else { return base }
        return base + " " + ResultsSummary.list(noTell) + (noTell.count == 1 ? " never shows" : " never show")
            + " the tell."
    }
}
