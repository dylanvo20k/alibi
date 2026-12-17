// UI/Tutorial/CoachBanner.swift
// The tutorial's coach line in the HUD (PLAN-GAME 1.6): one line, a lamp, suggestions for the first question,
// and Skip tips. Never blocks input. Also keeps the meta model's latches current from the store.
import SwiftUI

struct CoachBanner: View {
    @Environment(GameStore.self) private var store
    @Environment(FrontDesk.self) private var desk
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var meta: MetaModel { store.features.meta }

    var body: some View {
        let caseFile = store.caseFile
        let step = store.phase == .investigation && !store.accusationOpen ? meta.step(caseFile: caseFile) : nil
        Group {
            if let step, let caseFile {
                banner(step: step, caseFile: caseFile)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .id(step)
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy, value: step)
        .onChange(of: TutorialObservation(store), initial: true) { _, _ in
            if meta.observe(store) { desk.campaign.tutorialCompleted = true }
        }
        .onChange(of: desk.campaign.hints, initial: true) { _, _ in syncSettings() }
        .onChange(of: desk.campaign.tutorialCompleted, initial: true) { _, _ in syncSettings() }
    }

    private func syncSettings() {
        meta.configure(hints: desk.campaign.hints, tutorialCompleted: desk.campaign.tutorialCompleted)
    }

    private func banner(step: TutorialStep, caseFile: CaseFile) -> some View {
        let suggestions = TutorialCoach.suggestions(for: step, caseFile: caseFile)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "lightbulb.max.fill")
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text(TutorialCoach.line(for: step, caseFile: caseFile, facts: meta.facts))
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
                Spacer(minLength: 4)
                Button("Skip tips", action: meta.skipTips)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityHint("Hides the tips for this case.")
            }
            if !suggestions.isEmpty, store.selectedSuspect != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { chips(suggestions) }
                    VStack(alignment: .leading, spacing: 8) { chips(suggestions) }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(maxWidth: 520, alignment: .leading)
        .background(Theme.panel.opacity(0.92), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.accent.opacity(0.35)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tip")
    }

    private func chips(_ suggestions: [CoachSuggestion]) -> some View {
        ForEach(suggestions) { suggestion in
            Button { store.draft = suggestion.text } label: {
                Text(suggestion.text)
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(minHeight: 32)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.onAccent)
            .background(Theme.accent, in: Capsule())
            .accessibilityHint("Puts this question in the field.")
        }
    }
}

/// Everything the tutorial's latches read from the store, so the banner re-reads only when one changes.
struct TutorialObservation: Hashable {
    var caseID: String?
    var phase: GameStore.Phase
    var examining: EvidenceID?
    var notebook: Int
    var selected: SuspectID?
    var replies: Int
    var accusing: Bool

    @MainActor init(_ store: GameStore) {
        caseID = store.caseFile?.id
        phase = store.phase
        examining = store.examining
        notebook = store.notebook.count
        selected = store.selectedSuspect
        replies = store.state?.transcripts.values.reduce(0) { $0 + $1.count } ?? 0
        accusing = store.accusationOpen
    }
}
