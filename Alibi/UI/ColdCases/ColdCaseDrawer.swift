// UI/ColdCases/ColdCaseDrawer.swift
// Case select extra: the cold-case drawer (SF5). Owned by GEN. Today's file as a card (the day, the location,
// difficulty, counts, best stars, the streak, the typing line while the model writes it) and the six days
// before it as a strip. Lays out to nothing while locked or loading, so the host never shows a hole.
import SwiftUI

struct ColdCaseDrawer: View {
    @Environment(GameStore.self) private var store
    /// Floating over the scene on a narrow display: the card without the tagline.
    var compact = false

    private var model: ColdCaseModel { store.features.coldCases }

    /// The model loads itself at the title (`ColdCaseModel.contribute`); the drawer only shows what is ready.
    var body: some View {
        Group {
            if model.isUnlocked, model.status == .ready, let today = model.today {
                VStack(alignment: .leading, spacing: compact ? 10 : 14) {
                    if compact {
                        CompactToday(entry: today, streak: model.streak, writing: model.writingProgress) {
                            model.open(today, in: store)
                        }
                    } else {
                        TodayCard(entry: today, streak: model.streak, writing: model.writingProgress) {
                            model.open(today, in: store)
                        }
                    }
                    if !model.shelf.isEmpty {
                        PastDays(entries: model.shelf, compact: compact) { model.open($0, in: store) }
                    }
                }
                .cardStyle()
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.status)
    }
}

// MARK: - Today

/// Floating over the scene on a narrow display: one row, so the diorama stays in view.
private struct CompactToday: View {
    let entry: ColdCaseModel.Entry
    let streak: Int
    let writing: Double?
    let onOpen: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                FileLabel("Cold case · \(entry.day.shortTitle)")
                Spacer(minLength: 8)
                if streak > 1 {
                    Label("\(streak)", systemImage: "flame")
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .accessibilityLabel("\(streak) days in a row")
                }
            }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) { summary; button }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    summary.frame(maxWidth: .infinity, alignment: .leading)
                    button.fixedSize()
                }
            }
            if let writing { TypingLine(progress: writing) }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.caseFile.title)
                .caseTitleStyle(.title3)
            HStack(spacing: 8) {
                ColdDifficultyPips(level: entry.difficulty, size: 6)
                Text(entry.location)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var button: some View {
        if let record = entry.record {
            Button(action: onOpen) { ColdStarRow(stars: record.stars) }
                .buttonStyle(.bordered)
                .tint(Theme.accent)
                .accessibilityLabel("Replay today's file, \(record.stars) of 3 stars")
        } else {
            Button("Open", systemImage: "archivebox", action: onOpen)
                .buttonStyle(.lamp)
                .accessibilityLabel("Open today's file")
        }
    }
}

private struct TodayCard: View {
    let entry: ColdCaseModel.Entry
    let streak: Int
    let writing: Double?
    let onOpen: () -> Void

    private var file: CaseFile { entry.caseFile }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                FileLabel("Cold case · \(entry.day.longTitle)")
                Spacer(minLength: 8)
                if streak > 1 {
                    Label("\(streak) days", systemImage: "flame")
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .accessibilityLabel("\(streak) days in a row")
                }
            }
            Text(file.title)
                .caseTitleStyle(.title2)
            Text(entry.location)
                .font(.subheadline.weight(.medium))
            Text(file.meta.tagline)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                ColdDifficultyPips(level: entry.difficulty)
                Text("\(file.suspects.count) suspects · \(file.evidence.count) clues · par \(file.meta.parQuestions)")
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
            }
            if let writing {
                TypingLine(progress: writing)
            }
            if let record = entry.record {
                HStack {
                    ColdStarRow(stars: record.stars)
                    Text(record.isSolved ? "Closed in \(record.questions) questions" : "Wrong suspect named")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("Replay", systemImage: "arrow.counterclockwise", action: onOpen)
                        .buttonStyle(.bordered)
                        .tint(Theme.accent)
                }
            } else {
                Button(action: onOpen) {
                    Label("Open Today's File", systemImage: "archivebox")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.lamp)
                .controlSize(.large)
                .padding(.top, 2)
            }
        }
    }
}

/// "Typing up the file", with how far the model has got. The case is playable at every point.
private struct TypingLine: View {
    let progress: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Typing up the file…")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            ProgressView(value: progress)
                .tint(Theme.accent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Typing up the file")
        .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }
}

// MARK: - Past days

private struct PastDays: View {
    let entries: [ColdCaseModel.Entry]
    let compact: Bool
    let onOpen: (ColdCaseModel.Entry) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !compact { FileLabel("This week's files") }
            if compact, !typeSize.isAccessibilitySize {
                HStack(spacing: 6) {
                    ForEach(entries) { entry in
                        Button { onOpen(entry) } label: { DayTile(entry: entry, compact: true) }
                            .buttonStyle(.plain)
                    }
                }
            } else if typeSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    ForEach(entries) { entry in
                        Button { onOpen(entry) } label: { DayRow(entry: entry) }
                            .buttonStyle(.plain)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    ForEach(entries) { entry in
                        Button { onOpen(entry) } label: { DayTile(entry: entry) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct DayTile: View {
    let entry: ColdCaseModel.Entry
    var compact = false

    var body: some View {
        VStack(spacing: compact ? 2 : 4) {
            Text(entry.day.shortWeekday.uppercased())
                .font(.caption2.monospaced().weight(.semibold))
                .foregroundStyle(.secondary)
            if !compact {
                Text("\(entry.day.day)")
                    .font(.system(.headline, design: .serif))
            }
            if let record = entry.record {
                Text(String(repeating: "★", count: record.stars) + String(repeating: "☆", count: 3 - record.stars))
                    .font(.caption2)
                    .foregroundStyle(record.isSolved ? Theme.accent : Theme.alarm)
            } else {
                ColdDifficultyPips(level: entry.difficulty, size: 4)
                    .padding(.vertical, 3)
            }
        }
        .frame(maxWidth: .infinity, minHeight: compact ? 44 : 64)
        .background(Theme.raised.opacity(entry.record == nil ? 0.7 : 0.35), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DayRow.label(for: entry))
        .accessibilityHint("Opens this day's file")
    }
}

private struct DayRow: View {
    let entry: ColdCaseModel.Entry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.day.longTitle)
                    .font(.subheadline.weight(.semibold))
                Text(entry.caseFile.title)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if let record = entry.record { ColdStarRow(stars: record.stars) } else { ColdDifficultyPips(level: entry.difficulty) }
        }
        .padding(10)
        .background(Theme.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.label(for: entry))
    }

    static func label(for entry: ColdCaseModel.Entry) -> String {
        let result: String = if let record = entry.record {
            record.isSolved ? "\(record.stars) of 3 stars" : "wrong suspect named"
        } else {
            "not played, difficulty \(entry.difficulty) of 3"
        }
        return "\(entry.day.longTitle), \(entry.caseFile.title), \(result)"
    }
}

// MARK: - Marks

private struct ColdDifficultyPips: View {
    let level: Int
    var size: CGFloat = 7

    var body: some View {
        HStack(spacing: size * 0.6) {
            ForEach(1...3, id: \.self) { index in
                Circle()
                    .fill(index <= level ? Theme.accent : Theme.raised)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Difficulty \(level) of 3")
    }
}

private struct ColdStarRow: View {
    let stars: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index < stars ? "star.fill" : "star")
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stars) of 3 stars")
    }
}
