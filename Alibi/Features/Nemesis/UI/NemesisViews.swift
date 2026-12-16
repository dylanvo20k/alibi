// Features/Nemesis/UI/NemesisViews.swift
// The surfaces of the recurring cast: the rival's file on the title card, returning suspects on the briefing,
// and the epilogue after the verdict. Each slot draws nothing when the feature is off or has nothing to say.
import SwiftUI

extension View {
    /// Remembers the detective across cases: records each verdict and provides `NemesisModel` to the slots.
    func nemesis(_ store: GameStore) -> some View {
        modifier(NemesisModifier(store: store))
    }
}

private struct NemesisModifier: ViewModifier {
    let store: GameStore
    @State private var model: NemesisModel?
    #if DEBUG
    @State private var showsGallery = NemesisModel.flag(NemesisModel.galleryArgument,
                                                        in: ProcessInfo.processInfo.arguments) == true
    #endif

    func body(content: Content) -> some View {
        content
            #if DEBUG
            .sheet(isPresented: $showsGallery) {
                // Only the store is passed: the model must reach the sheet through the environment,
                // as it does for the game's own sheets.
                NemesisGallery().environment(store)
            }
            #endif
            .environment(model)
            .task(id: ObjectIdentifier(store)) {
                guard NemesisModel.isEnabled() else { model = nil; return }
                model = NemesisModel.make(for: store.mode)
            }
            .onChange(of: store.state?.verdict, initial: true) { _, _ in
                model?.observeVerdict(caseFile: store.caseFile, state: store.state, accusation: store.lastAccusation)
            }
    }
}

// MARK: - Title card

/// The rival's file on the detective, above the case list. Nothing before the first closed case.
struct NemesisDossierSlot: View {
    @Environment(NemesisModel.self) private var model: NemesisModel?
    var compact = false

    var body: some View {
        if let model, let request = CallbackPlanner.dossier(for: model.profile) {
            if compact {
                CompactDossier(request: request, line: model.line(for: request), profile: model.profile)
                    .task(id: request.id) { model.requestLine(request) }
            } else {
                full(model, request)
            }
        }
    }

    private func full(_ model: NemesisModel, _ request: CallbackRequest) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FileLabel("Marsh's file on you")
            RecordStrip(profile: model.profile)
            QuoteCard(request: request, line: model.line(for: request), tag: model.profile.standing.label)
                .task(id: request.id) { model.requestLine(request) }
            if let last = model.profile.last, let fixer = last.epilogue[CallbackSlot.fixer.rawValue] {
                Text("\(NemesisCast.fixer.name), after \(last.caseTitle): \u{201C}\(fixer)\u{201D}")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The title card floating over the scene on a narrow display: one short row, so the case's
/// Open button stays on screen.
private struct CompactDossier: View {
    var request: CallbackRequest
    var line: CallbackLine?
    var profile: DetectiveProfile

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Monogram(name: request.speaker.name)
            VStack(alignment: .leading, spacing: 3) {
                FileLabel(summary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\u{201C}\(line?.text ?? request.fallback)\u{201D}")
                    .font(.system(.footnote, design: .serif).italic())
                    .lineLimit(3)
                    .redacted(reason: line == nil ? .placeholder : [])
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        "Marsh · \(profile.records.count) closed · \(profile.solvedCount) solved · \(profile.wrongCount) wrong"
    }
}

/// Closed, solved and wrong counts, and the current streak.
private struct RecordStrip: View {
    var profile: DetectiveProfile

    var body: some View {
        HStack(spacing: 22) {
            stat(profile.records.count, "Closed")
            stat(profile.solvedCount, "Solved")
            stat(profile.wrongCount, "Wrong")
            if profile.solvedStreak >= 2 { stat(profile.solvedStreak, "Streak") }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func stat(_ value: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)")
                .font(.system(.title2, design: .serif).weight(.semibold))
                .monospacedDigit()
            Text(label.uppercased())
                .font(.caption2.monospaced().weight(.semibold))
                .tracking(1)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Briefing

/// Suspects who have met the detective before, each with a line about last time.
struct NemesisArrivalsSlot: View {
    @Environment(NemesisModel.self) private var model: NemesisModel?
    @Environment(GameStore.self) private var store

    var body: some View {
        if let model, let caseFile = store.caseFile {
            let requests = CallbackPlanner.arrivals(for: caseFile, profile: model.profile)
            if !requests.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    FileLabel("They remember you")
                    ForEach(requests) { request in
                        let last = request.subject.flatMap { model.profile.history(of: $0).last }
                        QuoteCard(request: request, line: model.line(for: request), tag: last.map { $0.treatment.label })
                            .task(id: request.id) { model.requestLine(request) }
                    }
                }
            }
        }
    }
}

// MARK: - Verdict

/// The case-to-case epilogue: the rival's comment, the fixer's word, and what became of every suspect.
struct NemesisEpilogueSlot: View {
    @Environment(NemesisModel.self) private var model: NemesisModel?

    var body: some View {
        if let model, let record = model.currentRecord {
            let requests = CallbackPlanner.epilogue(for: record, profile: model.profile)
            VStack(alignment: .leading, spacing: 12) {
                FileLabel("Epilogue")
                ForEach(requests) { request in
                    QuoteCard(request: request, line: model.line(for: request),
                              tag: request.slot == .rival ? model.profile.standing.label : nil)
                        .task(id: request.id) { model.requestLine(request) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    FileLabel("What became of them")
                        .padding(.bottom, 6)
                    ForEach(Array(CallbackPlanner.fates(for: record).enumerated()), id: \.element.id) { index, fate in
                        if index > 0 { Divider() }
                        FateRow(fate: fate)
                    }
                }
                .cardStyle()
                Text(footer(model.profile))
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func footer(_ profile: DetectiveProfile) -> String {
        var parts = ["Case \(profile.records.count) on file", "\(profile.solvedCount) solved"]
        if profile.solvedStreak >= 2 { parts.append("\(profile.solvedStreak) in a row") }
        return parts.joined(separator: " · ")
    }
}

private struct FateRow: View {
    var fate: SuspectFate

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: fate.treatment.symbol)
                .foregroundStyle(fate.treatment.tint)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(fate.treatment.label.uppercased())
                    .font(.caption2.monospaced().weight(.semibold))
                    .tracking(1)
                    .foregroundStyle(fate.treatment.tint)
                Text(fate.text)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Shared

/// A character's line: a monogram, name and role, then the quote. While the line is being written the
/// scripted line shows as a placeholder.
private struct QuoteCard: View {
    var request: CallbackRequest
    var line: CallbackLine?
    var tag: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Monogram(name: request.speaker.name)
                VStack(alignment: .leading, spacing: 1) {
                    Text(request.speaker.name).font(.headline)
                    Text(request.speaker.role)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let tag {
                    Text(tag)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.raised, in: Capsule())
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                }
            }
            Text("\u{201C}\(line?.text ?? request.fallback)\u{201D}")
                .font(.system(.body, design: .serif).italic())
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .redacted(reason: line == nil ? .placeholder : [])
                .contentTransition(.opacity)
        }
        .cardStyle()
        .animation(.easeOut(duration: 0.35), value: line)
        .accessibilityElement(children: .combine)
    }
}

private struct Monogram: View {
    var name: String

    var body: some View {
        Text(initials)
            .font(.system(.subheadline, design: .serif).weight(.bold))
            .foregroundStyle(Theme.accent)
            .frame(width: 38, height: 38)
            .overlay(Circle().strokeBorder(Theme.accent.opacity(0.7), lineWidth: 1.5))
            .accessibilityHidden(true)
    }

    private var initials: String {
        let skip: Set<String> = ["Dr.", "Mr.", "Mrs.", "Ms.", "Inspector"]
        let parts = name.split(separator: " ").map(String.init).filter { !skip.contains($0) }
        return String(parts.prefix(2).compactMap(\.first))
    }
}

extension Treatment {
    var label: String {
        switch self {
        case .caught: "Caught"
        case .wronglyAccused: "Wrongly accused"
        case .escaped: "Got away"
        case .cracked: "Caught lying"
        case .grilled: "Grilled"
        case .ignored: "Ignored"
        case .heard: "Questioned"
        }
    }

    var symbol: String {
        switch self {
        case .caught: "lock.fill"
        case .wronglyAccused: "exclamationmark.triangle.fill"
        case .escaped: "figure.walk.departure"
        case .cracked: "bolt.fill"
        case .grilled: "flame.fill"
        case .ignored: "moon.zzz.fill"
        case .heard: "bubble.left.fill"
        }
    }

    var tint: Color {
        switch self {
        case .caught: Theme.confirm
        case .wronglyAccused, .escaped: Theme.alarm
        case .cracked, .grilled: Theme.accent
        case .ignored, .heard: .secondary
        }
    }
}

#if DEBUG
/// Debug only (`-AlibiNemesisGallery YES`): every slot in one scrolling sheet, for screenshots.
private struct NemesisGallery: View {
    @Environment(NemesisModel.self) private var model: NemesisModel?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text(model == nil ? "No profile in the environment" : "Nemesis")
                    .caseTitleStyle(.title2)
                NemesisArrivalsSlot()
                NemesisDossierSlot()
                NemesisEpilogueSlot()
            }
            .padding()
        }
        .background(Theme.panel)
        .preferredColorScheme(.dark)
    }
}
#endif
