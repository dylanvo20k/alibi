// UI/Settings/PauseMenu.swift
// The pause menu (PLAN-GAME 1.1, 1.7), from the toolbar's overflow menu. The stage holds still while it is up.
// Resume, Case Briefing, Settings, Restart Case and, once games are saved, Save and Exit.
import SwiftUI

struct PauseMenu: View {
    @Environment(FrontDesk.self) private var desk
    @Environment(GameStore.self) private var store
    @State private var confirmRestart = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        FileLabel("Paused")
                        Text(store.caseFile?.title ?? "Case")
                            .caseTitleStyle(.title2)
                        Text(PauseCopy.progressLine(store: store))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                    Button { desk.isPauseOpen = false } label: {
                        MenuLabel(title: "Resume", systemImage: "play.fill")
                    }
                    .buttonStyle(.lamp)
                    .controlSize(.large)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                }

                Section {
                    if store.phase == .investigation {
                        Button {
                            desk.isPauseOpen = false
                            store.reviewBriefing()
                        } label: {
                            Label("Case Briefing", systemImage: "doc.richtext")
                        }
                    }
                    NavigationLink {
                        SettingsView(isPushed: true)
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                    Button(role: .destructive) { confirmRestart = true } label: {
                        Label("Restart Case", systemImage: "arrow.counterclockwise")
                            .foregroundStyle(Theme.alarm)
                    }
                    if desk.campaign.canSaveAndExit {
                        Button(action: desk.saveAndExit) {
                            Label("Save and Exit", systemImage: "tray.and.arrow.down")
                        }
                    }
                } footer: {
                    if !desk.campaign.canSaveAndExit {
                        Text("Your case stays open while the app is running.")
                    }
                }
                .listRowBackground(Theme.cardBackground)
                .tint(.primary)
            }
            .nightPanelBackground()
            .tint(Theme.accent)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { desk.isPauseOpen = false } label: {
                        Label("Resume", systemImage: "xmark")
                    }
                }
            }
            .confirmationDialog("Restart the case?", isPresented: $confirmRestart, titleVisibility: .visible) {
                Button("Restart", role: .destructive, action: desk.restartCase)
            } message: {
                Text("Your notebook and every conversation will be cleared.")
            }
        }
    }
}

enum PauseCopy {
    /// "Evidence 3 of 5 · 7 questions used".
    @MainActor static func progressLine(store: GameStore) -> String {
        let progress = store.evidenceProgress
        let cap = store.caseFile?.questionsPerSuspect ?? 0
        let used = store.suspects.reduce(0) { $0 + max(0, cap - store.questionsLeft(for: $1.id)) }
        let questions = used == 1 ? "1 question used" : "\(used) questions used"
        return "Evidence \(progress.found) of \(progress.total) · \(questions)"
    }
}
