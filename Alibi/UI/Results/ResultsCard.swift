// UI/Results/ResultsCard.swift
// The results of a closed case (PLAN-GAME 1.1, 1.3): the stars, filled one by one, their title, the lines
// behind them, the seals and what a third star needed. Replaces the old score card on the verdict screen.
import SwiftUI

struct ResultsCard: View {
    @Environment(FrontDesk.self) private var desk
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue: DetectiveMonologue?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var lit = 0

    var body: some View {
        if let result = desk.campaign.lastResult, let caseFile = store.caseFile {
            let summary = ResultsSummary(result: result, hasDecoys: caseFile.evidence.contains(where: \.isDecoy))
            let showsHints = monologue?.isEnabled ?? true
            VStack(alignment: .leading, spacing: 12) {
                let header = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center))
                header {
                    VStack(alignment: .leading, spacing: 4) {
                        FileLabel("Detective rating")
                        Text(summary.title)
                            .caseTitleStyle(.title2)
                    }
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                    StarRow(stars: summary.stars, font: .title2, lit: lit)
                }
                VStack(spacing: 0) {
                    ForEach(summary.lines.filter { showsHints || $0.label != "Hints" }) { line in
                        ResultLineRow(line: line)
                        if line.id != summary.lines.last?.id { Divider().opacity(0.5) }
                    }
                }
                if !summary.seals.isEmpty {
                    Label("Seals: " + summary.seals.joined(separator: ", "), systemImage: "seal.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
                let earned = commendations(result: result, caseFile: caseFile)
                if !earned.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        FileLabel("Commendations")
                        ForEach(earned) { commendation in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: "rosette")
                                    .foregroundStyle(Theme.accent)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(commendation.title).font(.subheadline.weight(.semibold))
                                    Text(commendation.detail).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding(.top, 4)
                }
                if let next = summary.nextStar {
                    Text(next)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .cardStyle()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Detective rating")
            .accessibilityValue(summary.accessibilityDescription + commendationSentence(result: result, caseFile: caseFile))
            .task(id: result) { await fill(to: summary.stars) }
        }
    }

    private func commendations(result: CaseResult, caseFile: CaseFile) -> [Commendation] {
        guard let state = store.state else { return [] }
        return Self.commendations(result: result, caseFile: caseFile, state: state, campaign: desk.campaign)
    }

    /// What a finished game earns. The two commendations for the whole campaign count the cases that can be
    /// played (decision D28): a case that is bundled but still hidden never puts them out of reach.
    static func commendations(result: CaseResult, caseFile: CaseFile, state: GameState,
                              campaign: any CampaignSource) -> [Commendation] {
        Commendations.earned(caseFile: caseFile, state: state, result: result,
                             progress: campaign.progress, campaign: campaign.cases)
    }

    private func commendationSentence(result: CaseResult, caseFile: CaseFile) -> String {
        let titles = commendations(result: result, caseFile: caseFile).map(\.title)
        return titles.isEmpty ? "" : " Commendations: " + ResultsSummary.list(titles) + "."
    }

    /// Lights the stars one at a time; all at once with Reduce Motion.
    private func fill(to stars: Int) async {
        if reduceMotion {
            withAnimation(.easeIn(duration: 0.3)) { lit = stars }
            return
        }
        lit = 0
        for star in 0..<stars {
            try? await Task.sleep(for: .milliseconds(star == 0 ? 350 : 220))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.35, bounce: 0.4)) { lit = star + 1 }
        }
    }
}

private struct ResultLineRow: View {
    var line: ResultsSummary.Line
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.label).font(.subheadline.weight(.semibold))
                Text(line.value)
                    .font(.subheadline)
                    .foregroundStyle(line.met ? Theme.confirm : .secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 9)
        } else {
            row
        }
    }

    private var row: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                mark
                Text(line.label).font(.subheadline.weight(.semibold))
                Spacer(minLength: 12)
                Text(line.value)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    mark
                    Text(line.label).font(.subheadline.weight(.semibold))
                }
                Text(line.value)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 9)
    }

    private var mark: some View {
        Image(systemName: line.met ? "checkmark.circle.fill" : "circle.dashed")
            .foregroundStyle(line.met ? Theme.confirm : Color.secondary)
            .font(.subheadline)
    }
}

/// Where to go after the results: the next case when it is open, the case select, or this case again.
struct ResultsActions: View {
    @Environment(FrontDesk.self) private var desk
    @Environment(GameStore.self) private var store

    var body: some View {
        let caseID = store.caseFile?.id
        let canGoOn = caseID.map { desk.campaign.canPlayNext(after: $0) } ?? false
        VStack(spacing: 10) {
            if canGoOn, let id = caseID, let next = desk.campaign.nextCase(after: id) {
                Button(action: desk.playNextCase) {
                    MenuLabel(title: "Next Case", subtitle: next.title, systemImage: "arrow.forward")
                }
                .buttonStyle(.lamp)
                .controlSize(.large)
                Button { desk.leaveForCases(from: caseID) } label: {
                    MenuLabel(title: "Cases", systemImage: "books.vertical")
                }
                .buttonStyle(.quietLamp)
            } else {
                Button { desk.leaveForCases(from: caseID) } label: {
                    MenuLabel(title: "Cases", systemImage: "books.vertical")
                }
                .buttonStyle(.lamp)
                .controlSize(.large)
                Button(action: desk.restartCase) {
                    MenuLabel(title: "Play Again", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(.quietLamp)
            }
        }
        .tint(Theme.accent)
    }
}
