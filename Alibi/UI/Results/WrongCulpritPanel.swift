// UI/Results/WrongCulpritPanel.swift
// After a wrong accusation (D4, PLAN-GAME 1.3): the accused has shrugged and the beam has cut; the solution is
// not spoiled. Reopen the case (the result is capped at two stars) or see the solution (no stars, the next
// case stays locked).
import SwiftUI

struct WrongCulpritPanel: View {
    @Environment(FrontDesk.self) private var desk
    @Environment(GameStore.self) private var store
    @State private var confirmSolution = false
    /// Off only to lay the panel out without a scroll view (tests).
    var scrolls = true

    var body: some View {
        Group {
            if scrolls {
                ScrollView { content }
            } else {
                content
            }
        }
        .background(Theme.panel)
        .confirmationDialog("Show the solution?", isPresented: $confirmSolution, titleVisibility: .visible) {
            Button("Show the Solution", role: .destructive, action: desk.campaign.showSolution)
            Button("Not Yet", role: .cancel) {}
        } message: {
            Text("You'll see who did it. This case scores no stars and the next stays locked.")
        }
    }

    private var content: some View {
            VStack(alignment: .leading, spacing: 18) {
                FileLabel(store.caseFile?.title ?? "Case")
                Stamp(text: "Not them", color: Theme.alarm)
                    .rotationEffect(.degrees(-2))
                Text(headline)
                    .caseTitleStyle(.title2)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Nothing is lost. Your notebook and every conversation are as you left them.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: desk.campaign.reopenCase) {
                    MenuLabel(title: "Reopen the Case",
                              subtitle: "The verdict is cleared. The best you can now earn is two stars.",
                              systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.lamp)
                .controlSize(.large)

                Button { confirmSolution = true } label: {
                    MenuLabel(title: "Show the Solution",
                              subtitle: "See who did it. No stars, and the next case stays locked.",
                              systemImage: "eye")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(Theme.alarm)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headline: String {
        guard let accused = store.lastAccusation?.culprit ?? store.accusationCulprit else {
            return "The case doesn't hold."
        }
        return "\(store.name(of: accused)) didn't do it."
    }
}
