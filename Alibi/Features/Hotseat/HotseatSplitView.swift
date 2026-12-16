import SwiftUI

/// Regular width (the unfolded iPhone Duo): one detective per half. `ArrangementView` with the split style
/// keeps each half clear of the fold (side by side when wide, stacked when half open). Each half has its
/// own camera on the shared diorama, placed at the edge nearest the fold so the two views meet in the
/// middle, and its own panel with that detective's conversations and notebook.
struct HotseatSplitView: View {
    var body: some View {
        ArrangementView {
            DetectivePane(detective: .one)
        } secondary: {
            DetectivePane(detective: .two)
        }
        .arrangementViewStyle(.split)
    }
}

struct DetectivePane: View {
    @Environment(HotseatController.self) private var controller
    var detective: Detective

    var body: some View {
        if let store = controller.store(detective), let match = controller.match {
            DetectivePaneContent(detective: detective, match: match)
                .environment(store)
        }
    }
}

private struct DetectivePaneContent: View {
    @Environment(HotseatController.self) private var controller
    @Environment(GameStore.self) private var store
    var detective: Detective
    var match: HotseatMatch

    /// Out of the race while the rival plays on: the verdict (and the solution in it) stays hidden.
    private var sealed: Bool { !match.isOver && match.isOut(detective) }

    /// The match was decided without this detective accusing: nothing left to do but read the result.
    private var benched: Bool { match.isOver && !match.hasAccused(detective) }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height * 1.1
            let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            VStack(spacing: 0) {
                PaneHeader(detective: detective, match: match)
                Divider()
                layout {
                    // The stage sits toward the middle of the device: after the panel on the first half.
                    if detective == .two || !wide { stage(wide: wide, size: proxy.size) }
                    panel
                    if detective == .one && wide { stage(wide: wide, size: proxy.size) }
                }
            }
        }
        .background(Theme.panel)
        .overlay {
            if sealed { SealedVeil(detective: detective) }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if match.isOver { MatchResultBanner(perspective: detective) }
        }
        .animation(.snappy, value: match)
    }

    private func stage(wide: Bool, size: CGSize) -> some View {
        StageHost(blueprint: controller.blueprint, sheetHeight: 0, isSplit: false, onTap: store.handleSceneTap)
            .frame(width: wide ? size.width * 0.5 : nil, height: wide ? nil : size.height * 0.38)
            .clipped()
            .allowsHitTesting(!benched)
            // Each half renders its own copy of the diorama, with its own camera following its detective.
            .environment(\.stageSlot, detective.rawValue)
    }

    @ViewBuilder private var panel: some View {
        Group {
            switch store.phase {
            case .home:
                Color.clear
            case .briefing:
                ScrollView { BriefingCard().padding() }
            case .investigation:
                if store.accusationOpen {
                    AccusationSheet()
                } else if let evidence = store.examining {
                    ScrollView {
                        ExamineCard(evidence: evidence, floating: false).padding()
                    }
                } else {
                    CasePanel()
                }
            case .verdict:
                if store.isRevealComplete { VerdictView() } else { RevealPanel() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .disabled(benched)
        .opacity(benched ? 0.45 : 1)
    }
}

/// The strip at the top of each half: whose half it is, their budget, and their actions. Custom rather
/// than a toolbar because two detectives each need their own Accuse.
private struct PaneHeader: View {
    @Environment(HotseatController.self) private var controller
    @Environment(GameStore.self) private var store
    var detective: Detective
    var match: HotseatMatch
    @State private var confirmEnd = false

    var body: some View {
        HStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    title(detective.title)
                    statusText
                }
                title(detective.title)
                title(detective.shortTitle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if store.phase == .investigation, store.canStepBack, !store.accusationOpen {
                Button(action: store.stepBack) {
                    Label("Back", systemImage: "chevron.backward").labelStyle(.iconOnly)
                }
                .buttonStyle(.bordered)
            }
            if store.phase == .investigation, match.canAct(detective) {
                Button {
                    store.dismissExamine()
                    store.accusationOpen.toggle()
                } label: {
                    Label(store.accusationOpen ? "Cancel" : "Accuse",
                          systemImage: store.accusationOpen ? "xmark" : "hand.point.right")
                }
                .buttonStyle(.lamp)
                .tint(detective.tint)
                .fixedSize()
                .disabled(store.isJudging)
            }
            Menu {
                if store.phase == .investigation {
                    Button(action: store.reviewBriefing) {
                        Label("Case Briefing", systemImage: "doc.richtext")
                    }
                }
                Button(role: .destructive) { confirmEnd = true } label: {
                    Label("End Match", systemImage: "flag.checkered")
                }
            } label: {
                Label("More", systemImage: "ellipsis").labelStyle(.iconOnly)
                    .frame(minWidth: 32, minHeight: 32)
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(detective.tint.opacity(0.10))
        .confirmationDialog("End the match?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End Match", role: .destructive, action: controller.end)
        } message: {
            Text("Both notebooks will be cleared.")
        }
    }

    private func title(_ text: String) -> some View {
        Label(text, systemImage: detective.systemImage)
            .font(.headline)
            .foregroundStyle(detective.tint)
            .lineLimit(1)
            .fixedSize()
    }

    private var statusText: some View {
        Text(status)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
    }

    private var status: String {
        let left = store.suspects.reduce(0) { $0 + store.questionsLeft(for: $1.id) }
        let progress = store.evidenceProgress
        return "\(left) questions · \(progress.found)/\(progress.total) clues"
    }
}

/// Covers a half whose detective accused and missed while the rival is still racing.
private struct SealedVeil: View {
    var detective: Detective

    var body: some View {
        ZStack {
            Theme.night.opacity(0.96)
            VStack(spacing: 14) {
                Stamp(text: "Sealed", color: Theme.alarm)
                    .rotationEffect(.degrees(-3))
                Text("\(detective.title) is out.")
                    .caseTitleStyle(.title2)
                Text("The accusation missed. Your verdict stays sealed until \(detective.other.title) accuses, so the solution can't leak across the table.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
            }
            .padding()
        }
        .accessibilityElement(children: .combine)
    }
}
