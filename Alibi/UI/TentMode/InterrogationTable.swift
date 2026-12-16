import SwiftUI

/// The flat half of a half-open device: the interrogation table. The notebook's cards lie on the left,
/// ready to slide across to the suspect; the conversation and the question field sit on the right.
/// With nobody seated, the table asks who to bring in.
struct InterrogationTable: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            SeatBar()
                .padding(.horizontal)
                .padding(.vertical, 10)
            Divider()
            if let suspect = store.selectedSuspect {
                HStack(spacing: 0) {
                    CardSpread(suspect: suspect)
                        .frame(maxWidth: .infinity)
                    Divider()
                    InterrogationView(suspect: suspect)
                        .id(suspect)
                        .frame(maxWidth: .infinity)
                }
            } else {
                ContentUnavailableView {
                    Label("Who sits across from you?", systemImage: "chair")
                } description: {
                    Text("Choose a suspect above to bring them to the table.")
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.panel)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Interrogation table")
    }
}

/// One chair per suspect along the table's edge. The seated suspect is highlighted.
private struct SeatBar: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        HStack(spacing: 10) {
            FileLabel("Interrogation table")
            Spacer(minLength: 8)
            ForEach(store.suspects) { suspect in
                let seated = store.selectedSuspect == suspect.id
                Button {
                    store.select(suspect.id)
                } label: {
                    Label(suspect.name, systemImage: seated ? "person.fill" : "person")
                        .font(.subheadline.weight(seated ? .semibold : .regular))
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
                .tint(seated ? Theme.accent : .secondary)
                .disabled(store.isAnswering)
                .accessibilityAddTraits(seated ? .isSelected : [])
                .accessibilityHint(seated ? "Seated across the table." : "Brings \(suspect.name) to the table.")
            }
        }
    }
}

/// The notebook as cards on the table. Tapping a card presents it to the seated suspect.
private struct CardSpread: View {
    @Environment(GameStore.self) private var store
    var suspect: SuspectID

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 12)]

    var body: some View {
        let hand = TableHand.deal(store.notebook, facing: suspect)
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.canSendMove ? "Tap a card to slide it across to \(store.name(of: suspect))."
                                       : "Your cards. Wait for an answer to present one.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if hand.isEmpty {
                    Label("Nothing on the table yet. Search the rooms for evidence, or pin what a suspect says.",
                          systemImage: "tray")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                        ForEach(Array(hand.enumerated()), id: \.element.id) { index, entry in
                            TableCard(entry: entry, facing: suspect, tilt: Self.tilt(index))
                        }
                    }
                }
            }
            .padding()
        }
    }

    /// A small, repeatable tilt so the cards look dropped on the table rather than filed.
    static func tilt(_ index: Int) -> Angle {
        .degrees([-1.6, 1.1, -0.6, 1.8, -1.2, 0.7][index % 6])
    }
}

private struct TableCard: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var entry: NotebookEntry
    var facing: SuspectID
    var tilt: Angle

    var body: some View {
        let enabled = store.canSendMove
        let theirs = isTheirOwnWords
        Button {
            store.present(entry)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: store.systemImage(for: entry))
                        .foregroundStyle(Theme.accent)
                    Text(store.title(for: entry))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                Text(store.detail(for: entry))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if theirs {
                    Text("Their own words")
                        .font(.caption2.monospaced().weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(theirs ? Theme.accent.opacity(0.6) : Theme.raised, lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            .rotationEffect(reduceMotion ? .zero : tilt)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.6)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Presents this to \(store.name(of: facing)).")
    }

    private var isTheirOwnWords: Bool {
        if case .statement(let statement) = entry.content { return statement.suspect == facing }
        return false
    }
}

/// The upright half: a placard and a subtitle under the suspect's close-up.
struct TableCaptionView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        let suspect = store.selectedSuspect
        let line = TableCaption.line(facing: suspect,
                                     transcript: suspect.map { store.transcript(for: $0) } ?? [],
                                     answering: store.answeringSuspect,
                                     streamingText: store.streamingText)
        if let suspect, line != .empty {
            VStack(spacing: 6) {
                Text(store.name(of: suspect).uppercased())
                    .font(.caption.monospaced().weight(.bold))
                    .tracking(2)
                    .foregroundStyle(Theme.accent)
                caption(line, name: store.name(of: suspect))
                    .font(.system(.title3, design: .serif))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .truncationMode(.head)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: 640)
            .background(Theme.night.opacity(0.78), in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal)
            .padding(.bottom, 12)
            .accessibilityElement(children: .combine)
            .accessibilityHidden(isLive(line))
        }
    }

    @ViewBuilder private func caption(_ line: TableCaption.Line, name: String) -> some View {
        switch line {
        case .empty: EmptyView()
        case .thinking:
            HStack(spacing: 8) {
                ProgressView()
                Text("\(name) is thinking…").foregroundStyle(.secondary)
            }
        case .speech(let text, _):
            Text("“\(text)”")
        case .prompt:
            Text("Ask your first question below.").foregroundStyle(.secondary)
        }
    }

    /// Streaming text is announced once it is finished (by the transcript), not piece by piece.
    private func isLive(_ line: TableCaption.Line) -> Bool {
        if case .speech(_, let live) = line { return live }
        return line == .thinking
    }
}
