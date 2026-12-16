// Features/IntentsWidgets/Board/CaseBoardViews.swift
// The case board in the sizes the widget offers. Plain SwiftUI, so the app's widget gallery can show
// the same views the widget extension renders; the extension adds the WidgetKit container.
import SwiftUI

/// Small: the case, three faces, and how far along it is. The whole widget opens the board.
struct SmallBoardView: View {
    var snapshot: CaseBoardSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            BoardStampLabel(text: snapshot.stage == .noCase ? "Alibi" : "Case file")
            Text(snapshot.stage == .noCase ? "No open case" : snapshot.caseTitle)
                .font(.system(.headline, design: .serif).weight(.semibold))
                .foregroundStyle(BoardColors.paper)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 2)
            if snapshot.suspects.isEmpty {
                Text("Tap to open the file and start questioning.")
                    .font(.caption)
                    .foregroundStyle(BoardColors.faint)
            } else {
                HStack(spacing: -6) {
                    ForEach(snapshot.suspects.prefix(4)) { card in
                        SuspectFaceView(style: card.face, standing: card.standing)
                            .frame(width: 38, height: 38)
                    }
                }
            }
            Spacer(minLength: 2)
            HStack(spacing: 4) {
                if !snapshot.evidenceLine.isEmpty {
                    Image(systemName: "magnifyingglass")
                    Text(snapshot.evidenceLine).monospacedDigit()
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(BoardColors.lamp)
            if snapshot.stage != .noCase {
                Text(snapshot.headline)
                    .font(.caption2)
                    .foregroundStyle(snapshot.stage == .wrongCulprit ? BoardColors.alarm : BoardColors.faint)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Medium: one column per suspect. Each face is a link that opens questioning with that suspect.
struct MediumBoardView: View {
    var snapshot: CaseBoardSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    BoardStampLabel(text: snapshot.stage == .noCase ? "Alibi" : "Case file")
                    Text(snapshot.stage == .noCase ? "No open case" : snapshot.caseTitle)
                        .font(.system(.headline, design: .serif).weight(.semibold))
                        .foregroundStyle(BoardColors.paper)
                        .lineLimit(1)
                }
                Spacer()
                if !snapshot.evidenceLine.isEmpty {
                    Label(snapshot.evidenceLine, systemImage: "magnifyingglass")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(BoardColors.lamp)
                }
            }
            if snapshot.suspects.isEmpty {
                Spacer(minLength: 0)
                Text("Open the case file to meet the suspects. Ask Siri to question them once you have.")
                    .font(.caption)
                    .foregroundStyle(BoardColors.faint)
                Spacer(minLength: 0)
            } else {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(snapshot.suspects.prefix(4)) { card in
                        Link(destination: AlibiLink.ask(suspect: card.id, question: nil).url) {
                            SuspectColumn(card: card, closed: snapshot.stage.isClosed)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
            if snapshot.stage != .noCase {
                Text(footer)
                    .font(.caption2)
                    .foregroundStyle(snapshot.stage == .wrongCulprit ? BoardColors.alarm : BoardColors.faint)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var footer: String {
        var parts = [snapshot.headline]
        if snapshot.statementsPinned > 0 { parts.append("\(snapshot.statementsPinned) pinned") }
        if snapshot.contradictionsFound > 0 {
            parts.append(snapshot.contradictionsFound == 1 ? "1 conflict" : "\(snapshot.contradictionsFound) conflicts")
        }
        return parts.joined(separator: " · ")
    }
}

private struct SuspectColumn: View {
    var card: CaseBoardSnapshot.SuspectCard
    var closed: Bool

    var body: some View {
        VStack(spacing: 3) {
            SuspectFaceView(style: card.face, standing: card.standing)
                .frame(width: 44, height: 44)
            Text(card.shortName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(BoardColors.paper)
                .lineLimit(1)
            Text(card.statusText)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(card.standing == .storyBroken ? BoardColors.alarm : BoardColors.faint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(card.name), \(card.statusText)")
        .accessibilityHint(closed ? "" : "Opens questioning")
    }
}

/// Lock Screen rectangle: the title and progress in text.
struct RectangularBoardView: View {
    var snapshot: CaseBoardSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(snapshot.stage == .noCase ? "Alibi" : snapshot.caseTitle)
                .font(.headline)
                .lineLimit(1)
            Text(snapshot.headline).font(.caption).lineLimit(1)
            if !snapshot.evidenceLine.isEmpty {
                Label(snapshot.evidenceLine, systemImage: "magnifyingglass").font(.caption).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BoardStampLabel: View {
    var text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.monospaced().weight(.semibold))
            .tracking(1.1)
            .foregroundStyle(BoardColors.faint)
    }
}
