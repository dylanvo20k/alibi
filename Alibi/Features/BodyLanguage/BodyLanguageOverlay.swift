// Features/BodyLanguage/BodyLanguageOverlay.swift
import SwiftUI

extension BodyLanguageDesk {
    /// The one desk of the running app (one game at a time). Tests make their own.
    static let shared = BodyLanguageDesk()
}

/// Floats over the scene while a suspect answers: a "watch closely" caption and the Note Tell control,
/// placed just above whatever covers the bottom of the scene. Also keeps the desk in step with the store.
struct BodyLanguageOverlay: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var desk: BodyLanguageDesk = .shared
    /// Points of the scene hidden under the bottom panel.
    var bottomInset: CGFloat

    /// Height the watch bar takes over the scene, with its margin; the close-up frames the face above it.
    static let reservedHeight: Float = 72

    var body: some View {
        VStack(spacing: 10) {
            if let feedback = desk.feedback {
                FeedbackChip(feedback: feedback)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let suspect = desk.stage.closeUp, store.phase == .investigation {
                WatchBar(name: store.name(of: suspect), isOpen: desk.window != nil) {
                    desk.noteTell()
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, bottomInset + 12)
        .frame(maxWidth: 520)
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: desk.stage.closeUp)
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: desk.feedback)
        .sensoryFeedback(.success, trigger: desk.notedCount)
        .onChange(of: store.bodyLanguageSignal, initial: true) { _, signal in
            desk.sync(signal, store: store)
        }
        .onAppear { desk.adopt(store.state) }
    }
}

private struct WatchBar: View {
    var name: String
    var isOpen: Bool
    var onNote: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isOpen ? "eye.fill" : "ellipsis.bubble")
                .foregroundStyle(Theme.accent)
                .symbolEffect(.pulse, isActive: isOpen)
                .accessibilityHidden(true)
            Text(isOpen ? "Watch closely" : "\(name) is answering…")
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button(action: onNote) {
                Label("Note Tell", systemImage: "eye")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.lamp)
            .disabled(!isOpen)
            .accessibilityHint("Writes what you just saw into the notebook")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(Theme.panel.opacity(0.92), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.accent.opacity(isOpen ? 0.55 : 0.15)))
    }
}

private struct FeedbackChip: View {
    var feedback: BodyLanguageDesk.Feedback

    var body: some View {
        Label(feedback.text, systemImage: feedback.symbol)
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(feedback.isPositive ? Theme.onAccent : .primary)
            .background(feedback.isPositive ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.panel.opacity(0.92)),
                        in: Capsule())
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// The notebook's record of noted tells. Not presentable: a tell is a hunch, not proof.
struct TellNotebookSection: View {
    @Environment(GameStore.self) private var store
    var desk: BodyLanguageDesk = .shared

    var body: some View {
        if BodyLanguageFeature.isEnabled, let caseFile = store.caseFile, let state = store.state {
            let tells = desk.ledger.current(in: state.transcripts)
            Section {
                ForEach(tells) { tell in
                    TellRow(tell: tell,
                            name: store.name(of: tell.suspect),
                            topics: tell.topics.compactMap { id in caseFile.topics.first { $0.id == id }?.label },
                            confirmed: TellLedger.isConfirmed(tell, transcript: state.transcripts[tell.suspect] ?? [],
                                                              caseFile: caseFile),
                            revealed: state.verdict != nil)
                }
            } header: {
                Text("Tells")
            } footer: {
                if tells.isEmpty {
                    Text("While a suspect answers, watch the close-up and tap Note Tell when they give something away.")
                } else {
                    Text("Tells are hunches, not proof. Two open tells on one person leave them visibly nervous.")
                }
            }
            .listRowBackground(Theme.cardBackground)
        }
    }
}

private struct TellRow: View {
    var tell: NotedTell
    var name: String
    var topics: [String]
    var confirmed: Bool
    var revealed: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: BodyLanguageDesk.symbol(tell.kind))
                .foregroundStyle(Theme.accent)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(name): \(BodyLanguageDesk.title(tell.kind).lowercased())")
                    .font(.subheadline.weight(.semibold))
                if !topics.isEmpty {
                    Text("While talking about " + ListFormatter.localizedString(byJoining: topics.map { $0.lowercased() }))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if confirmed {
                    Label("A story on this broke later", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.confirm)
                } else if revealed {
                    Text(tell.isGenuine ? "It was real: they were hiding something." : "A false alarm: just nerves.")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(tell.isGenuine ? Theme.confirm : Theme.alarm)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The few places the shell calls into the feature. Each is a no-op when the feature is off.
@MainActor enum BodyLanguageHooks {
    /// The director's snapshot, with rattled suspects made nervous.
    static func snapshot(_ snapshot: SceneSnapshot, store: GameStore, desk: BodyLanguageDesk = .shared) -> SceneSnapshot {
        guard BodyLanguageFeature.isEnabled, store.phase == .investigation, let caseFile = store.caseFile,
              let state = store.state, state.verdict == nil else { return snapshot }
        let rattled = desk.ledger.rattled(transcripts: state.transcripts, caseFile: caseFile)
        return TellLedger.adjust(snapshot, rattled: rattled)
    }

    static func options(_ options: StageOptions, desk: BodyLanguageDesk = .shared) -> StageOptions {
        guard BodyLanguageFeature.isEnabled else { return options }
        var out = options
        out.bodyLanguage = desk.stage
        if out.bodyLanguage.closeUp != nil { out.bodyLanguage.reservedBottom = BodyLanguageOverlay.reservedHeight }
        return out
    }

    /// True when the tap was a tap on the watched figure, taken as noting a tell.
    static func handleTap(_ target: SceneTarget, desk: BodyLanguageDesk = .shared) -> Bool {
        guard BodyLanguageFeature.isEnabled, let suspect = desk.tappableSuspect, target == .suspect(suspect) else {
            return false
        }
        desk.noteTell()
        return true
    }
}
