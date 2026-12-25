import SwiftUI

/// The end of the game, shown in the panel position after the reveal: outcome and grades, then the
/// cited proof and every lie in the case. One scrolling column; the scene stays beside or above it.
struct VerdictView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VerdictSummaryView()
                CitedProofListView()
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.panel)
    }
}

struct VerdictSummaryView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        if let verdict = store.state?.verdict {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    FileLabel(store.caseFile?.title ?? "Case")
                    Stamp(text: VerdictCopy.stamp(verdict.rules.outcome), color: VerdictCopy.color(verdict.rules.outcome))
                        .rotationEffect(.degrees(-2))
                    Text(VerdictCopy.headline(verdict.rules.outcome))
                        .caseTitleStyle(.title2)
                    if let accused = store.lastAccusation?.culprit {
                        Text("You accused \(store.name(of: accused)).")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                ConfessionSection()

                VStack(alignment: .leading, spacing: 0) {
                    GradeRow(title: "Motive", support: verdict.motive,
                             satisfied: verdict.rules.satisfied.contains(.motive))
                    Divider()
                    GradeRow(title: "Means", support: verdict.means,
                             satisfied: verdict.rules.satisfied.contains(.means))
                    Divider()
                    GradeRow(title: "Opportunity", support: verdict.opportunity,
                             satisfied: verdict.rules.satisfied.contains(.opportunity))
                }
                .padding(.horizontal)
                .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14))

                ResultsCard()

                VStack(alignment: .leading, spacing: 8) {
                    FileLabel("The judge")
                    Text(verdict.summary).font(.body)
                    if !verdict.irrelevantItems.isEmpty {
                        Text("Didn't help your case: " + verdict.irrelevantItems.joined(separator: ", ")
                             + (verdict.irrelevantItems.last?.hasSuffix("\u{2026}") == true ? "" : "."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    FileLabel("What really happened")
                    Text(verdict.solutionNarrative)
                        .font(.body)
                        .lineSpacing(3)
                }
                .cardStyle()

                ReconstructionReplayButton()
                MorningPaperButton()

                ResultsActions()
            }
        }
    }
}

/// The words and colour for each outcome, shared by the verdict and its peek.
enum VerdictCopy {
    static func stamp(_ outcome: Outcome) -> String {
        switch outcome {
        case .solved: "Case closed"
        case .rightCulpritWeakCase: "Not proven"
        case .wrongCulprit: "Wrong person"
        }
    }

    static func headline(_ outcome: Outcome) -> String {
        switch outcome {
        case .solved: "You solved it."
        case .rightCulpritWeakCase: "You were right, but you had not shown it."
        case .wrongCulprit: "The real culprit walked free."
        }
    }

    static func color(_ outcome: Outcome) -> Color {
        switch outcome {
        case .solved: Theme.confirm
        case .rightCulpritWeakCase: Theme.accent
        case .wrongCulprit: Theme.alarm
        }
    }
}

/// The compact sheet at its lowest detent once the reveal is over (while the evening replays, or when the
/// player drags the verdict down): the case, its stamp and, where there is room, one line. It shows the
/// most that fits in whole lines, so nothing is ever cut through by the sheet's edge (decision D21).
struct VerdictPeek: View {
    @Environment(GameStore.self) private var store
    @Environment(FrontDesk.self) private var desk
    @Environment(ReconstructionDirector.self) private var director: ReconstructionDirector?

    var body: some View {
        ViewThatFits(in: .vertical) {
            block(label: true, line: true)
            block(label: true, line: false)
            block(label: false, line: false)
        }
        .padding(.horizontal)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.panel)
    }

    private func block(label: Bool, line showsLine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if label { FileLabel(store.caseFile?.title ?? "Case").lineLimit(1) }
            Stamp(text: stamp.text, color: stamp.color)
                .rotationEffect(.degrees(-2))
                .padding(.vertical, 2)
            if showsLine {
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var stamp: (text: String, color: Color) {
        if desk.campaign.pendingWrongVerdict { return ("Not them", Theme.alarm) }
        guard let outcome = store.state?.verdict?.rules.outcome else { return ("Verdict", Theme.accent) }
        return (VerdictCopy.stamp(outcome), VerdictCopy.color(outcome))
    }

    private var line: String {
        if director?.isPlaying == true { return "The evening is replaying. Pull up for the verdict." }
        if desk.campaign.pendingWrongVerdict { return "Pull up to reopen the case." }
        return "Pull up for the verdict."
    }
}

private struct GradeRow: View {
    var title: String
    var support: Support
    var satisfied: Bool

    var body: some View {
        HStack {
            Image(systemName: satisfied ? "checkmark.seal.fill" : "xmark.seal")
                .foregroundStyle(satisfied ? Theme.confirm : Color.secondary)
                .font(.title3)
                .accessibilityHidden(true)
            Text(title).font(.headline)
            Spacer()
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(label)")
    }

    private var label: String {
        switch support {
        case .established: "Established"
        case .partial: "Partly shown"
        case .unsupported: "Not shown"
        }
    }
}

/// The items the player cited, then the reveal of every lie and withheld fact in the case.
struct CitedProofListView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let cited = store.lastAccusation?.cited, !cited.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    FileLabel("Your proof")
                    ForEach(cited) { entry in
                        VStack(alignment: .leading, spacing: 6) {
                            EntryRow(entry: entry, lineLimit: nil)
                            if store.wasDeceptive(entry) {
                                Label("This was a lie", systemImage: "exclamationmark.triangle.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Theme.alarm)
                            }
                        }
                        .cardStyle()
                    }
                }
            }

            let reveal = store.lieReveal()
            if !reveal.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    FileLabel("The lies")
                    ForEach(reveal) { item in
                        LieRevealRow(item: item)
                    }
                }
            }
        }
    }
}

private struct LieRevealRow: View {
    var item: LieRevealItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.suspectName).font(.headline)
                Spacer()
                Text(status)
                    .font(.caption.monospaced().weight(.semibold))
                    .foregroundStyle(item.broken ? Theme.confirm : Theme.alarm)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.kind == .cover ? "Claimed" : "Held back")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text("“\(item.told)”").font(.subheadline).strikethrough(item.kind == .cover)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("The truth").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(item.truth).font(.subheadline)
            }
        }
        .cardStyle()
        .accessibilityElement(children: .combine)
    }

    private var status: String {
        if item.broken { return "BROKEN" }
        return item.heard ? "NEVER BROKEN" : "NEVER HEARD"
    }
}
