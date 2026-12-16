// Features/DailyCase/DailyCaseCard.swift
// The Home card for today's generated case: what it is, how the player did, and the way in.
import SwiftUI

struct DailyCaseCard: View {
    @Environment(GameStore.self) private var store
    var compact = false

    @State private var draft: DailyCaseDraft?
    @State private var dressed: CaseFile?
    @State private var isDressing = false
    @State private var failed = false
    @State private var log = DailyCaseLog()

    private let today = DailyCaseFeature.today()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                FileLabel("Daily case · \(dateLabel)")
                Spacer(minLength: 8)
                if streak > 0 {
                    Label("\(streak) day\(streak == 1 ? "" : "s")", systemImage: "flame")
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .accessibilityLabel("Solved streak: \(streak) day\(streak == 1 ? "" : "s")")
                }
            }
            if let draft {
                content(for: draft)
            } else if failed {
                Text("No case could be proven solvable for today. Try the Halley Lens instead.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Drafting today's case…").font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
            }
        }
        .cardStyle()
        .task { await prepare() }
    }

    @ViewBuilder private func content(for draft: DailyCaseDraft) -> some View {
        let file = dressed ?? draft.caseFile
        if compact {
            compactContent(file)
        } else {
            fullContent(for: draft, file: file)
        }
    }

    /// Floating over the scene on a narrow display: the title and the way in on one row.
    @ViewBuilder private func compactContent(_ file: CaseFile) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(file.title)
                    .caseTitleStyle(.title3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let outcome = log.result(on: today) {
                    Text(resultText(outcome))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(outcome == .solved ? Theme.confirm : Theme.alarm)
                }
            }
            Spacer(minLength: 0)
            Button { store.start(file) } label: {
                Text(log.result(on: today) == nil ? "Open" : "Replay")
            }
            .buttonStyle(.lamp)
            .accessibilityLabel(log.result(on: today) == nil ? "Open today's case" : "Play today's case again")
        }
    }

    @ViewBuilder private func fullContent(for draft: DailyCaseDraft, file: CaseFile) -> some View {
        Text(file.title)
            .caseTitleStyle(.title2)
        if !compact {
            Text(teaser(for: draft) ?? "A \(draft.event.name) at Pinecrest, \(draft.object.description) gone from its case, and three stories that can't all be true.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        Text("\(file.suspects.count) suspects · \(file.evidence.count) clues · new every day")
            .font(.footnote.monospaced())
            .foregroundStyle(.secondary)
        if let outcome = log.result(on: today) {
            Label(resultText(outcome), systemImage: outcome == .solved ? "checkmark.seal" : "xmark.seal")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(outcome == .solved ? Theme.confirm : Theme.alarm)
        } else if isDressing {
            Label("Setting the scene…", systemImage: "sparkles")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        openButton(file, replay: log.result(on: today) != nil)
            .padding(.top, 4)
    }

    @ViewBuilder private func openButton(_ file: CaseFile, replay: Bool) -> some View {
        if replay {
            Button { store.start(file) } label: {
                Label("Play Again", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        } else {
            Button { store.start(file) } label: {
                Label("Open Today's Case", systemImage: "calendar.badge.clock").frame(maxWidth: .infinity)
            }
            .buttonStyle(.lamp)
            .controlSize(.large)
        }
    }

    // MARK: Data

    private var streak: Int { log.streak(asOf: today) }

    private var dateLabel: String {
        var parts = DateComponents()
        parts.year = today.year
        parts.month = today.month
        parts.day = today.day
        guard let date = Calendar.current.date(from: parts) else { return today.description }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func teaser(for draft: DailyCaseDraft) -> String? {
        guard let dressed else { return nil }
        return DailyFlavorCheck.teaser(of: dressed, template: draft.caseFile)
    }

    private func resultText(_ outcome: Outcome) -> String {
        switch outcome {
        case .solved: "Solved today"
        case .rightCulpritWeakCase: "Right person, thin case"
        case .wrongCulprit: "Wrong person named today"
        }
    }

    private func prepare() async {
        log = DailyCaseLogStore.load()
        if draft == nil {
            let day = today
            let made = await Task.detached(priority: .userInitiated) { DailyCaseGenerator().validDraft(for: day) }.value
            draft = made
            failed = made == nil
        }
        guard let draft else { return }
        if DailyCaseFeature.opensAtLaunch(), !DailyCaseAutoOpen.done, store.phase == .home {
            DailyCaseAutoOpen.done = true
            store.start(draft.caseFile)
            return
        }
        // Live mode only: the on-device model writes flavor; the engine keeps the template if it fails checks.
        guard dressed == nil, store.mode == .live, !isDressing else { return }
        isDressing = true
        defer { isDressing = false }
        let brief = DailyFlavorBrief(draft: draft)
        if let flavor = await LiveDailyFlavorWriter().write(brief) {
            let result = DailyFlavorCheck.apply(flavor, to: draft.caseFile)
            if result.applied > 0 { dressed = result.caseFile }
        }
    }
}

@MainActor
private enum DailyCaseAutoOpen {
    static var done = false
}

/// Records the first verdict of each day's case. Attach once, above the game shell.
struct DailyCaseRecorder: ViewModifier {
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        content.onChange(of: store.state?.verdict?.rules.outcome) { _, outcome in
            guard let outcome, let file = store.caseFile, let day = DailyCaseFeature.day(of: file) else { return }
            var log = DailyCaseLogStore.load()
            if log.record(outcome, on: day) { DailyCaseLogStore.save(log) }
        }
    }
}
