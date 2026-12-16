import SwiftUI

/// The end of the game: outcome and grades (primary) beside the cited proof and the lie reveal (secondary).
struct VerdictView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        NavigationStack {
            AdaptiveArrangement {
                VerdictSummaryView()
            } secondary: {
                CitedProofListView()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Verdict")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: store.restart) {
                        Label("Play Again", systemImage: "arrow.counterclockwise")
                    }
                }
                .visibilityPriority(.high)
            }
        }
        .tint(Theme.accent)
    }
}

struct VerdictSummaryView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        if let verdict = store.state?.verdict {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    FileLabel(store.caseFile?.title ?? "Case")
                    Stamp(text: stamp(verdict.rules.outcome), color: color(verdict.rules.outcome))
                        .rotationEffect(.degrees(-2))
                    Text(headline(verdict.rules.outcome))
                        .caseTitleStyle(.title2)
                    if let accused = store.lastAccusation?.culprit {
                        Text("You accused \(store.name(of: accused)).")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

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

                VStack(alignment: .leading, spacing: 8) {
                    FileLabel("The judge")
                    Text(verdict.summary).font(.body)
                    if !verdict.irrelevantItems.isEmpty {
                        Text("Didn't help your case: \(verdict.irrelevantItems.joined(separator: ", ")).")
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

                Button(action: store.restart) {
                    Label("Play Again", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
    }

    private func stamp(_ outcome: Outcome) -> String {
        switch outcome {
        case .solved: "Case closed"
        case .rightCulpritWeakCase: "Not proven"
        case .wrongCulprit: "Wrong person"
        }
    }

    private func headline(_ outcome: Outcome) -> String {
        switch outcome {
        case .solved: "You solved it."
        case .rightCulpritWeakCase: "Right suspect, but the case didn't hold."
        case .wrongCulprit: "The real culprit walked free."
        }
    }

    private func color(_ outcome: Outcome) -> Color {
        switch outcome {
        case .solved: .green
        case .rightCulpritWeakCase: .orange
        case .wrongCulprit: Theme.accent
        }
    }
}

private struct GradeRow: View {
    var title: String
    var support: Support
    var satisfied: Bool

    var body: some View {
        HStack {
            Image(systemName: satisfied ? "checkmark.seal.fill" : "xmark.seal")
                .foregroundStyle(satisfied ? Color.green : Color.secondary)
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
                                    .foregroundStyle(Theme.accent)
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
                    .foregroundStyle(item.broken ? Color.green : Theme.accent)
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
