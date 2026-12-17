import SwiftUI

extension GameStore {
    /// The director's snapshot, with an overheard conversation acted out while it plays.
    var stagedSceneSnapshot: SceneSnapshot {
        let snapshot = sceneSnapshot
        return overheard?.staged(snapshot, in: self) ?? snapshot
    }
}

extension View {
    /// Presents the overheard conversation sheet. Attach where the accusation sheet is presented.
    func overheardSheet() -> some View {
        modifier(OverheardSheetModifier())
    }
}

/// The HUD chip: two suspects are talking and you can listen. After the first conversation it also
/// reopens what was heard.
struct OverheardChip: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        if let desk = store.overheard, !store.accusationOpen {
            if let cue = desk.cue(in: store) {
                Button { desk.listen(in: store) } label: {
                    Label("\(first(cue.pair.first)) and \(first(cue.pair.second)) are whispering",
                          systemImage: "ear")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .foregroundStyle(Theme.onAccent)
                        .background(Theme.accent, in: Capsule())
                        .symbolEffect(.pulse, isActive: !store.isAnswering)
                }
                .buttonStyle(.plain)
                .disabled(store.isAnswering || store.isJudging)
                .opacity(store.isAnswering ? 0.6 : 1)
                .accessibilityLabel("\(store.name(of: cue.pair.first)) and \(store.name(of: cue.pair.second)) are talking")
                .accessibilityHint("Listen in")
                #if DEBUG
                .task(id: cue) {
                    // `-AlibiOverheardAutolisten YES` opens a waiting conversation for screenshots.
                    guard UserDefaults.standard.bool(forKey: "AlibiOverheardAutolisten") else { return }
                    // The cue can appear while a reply is still streaming; wait for the lane to free up.
                    repeat { try? await Task.sleep(for: .seconds(1.5)) }
                    while !Task.isCancelled && (store.isAnswering || store.isJudging)
                    if !Task.isCancelled { desk.listen(in: store) }
                }
                #endif
            } else if !desk.history.isEmpty {
                Button { desk.isPresented = true } label: {
                    Label("Overheard \(desk.history.count)", systemImage: "ear")
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.panel.opacity(0.85), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Overheard conversations: \(desk.history.count)")
            }
        }
    }

    private func first(_ id: SuspectID) -> String {
        let parts = store.name(of: id).split(separator: " ").map(String.init)
        let honorifics: Set<String> = ["Dr.", "Mr.", "Mrs.", "Ms.", "Prof."]
        return parts.first { !honorifics.contains($0) } ?? store.name(of: id)
    }
}

private struct OverheardSheetModifier: ViewModifier {
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        if let desk = store.overheard {
            @Bindable var desk = desk
            content.sheet(isPresented: $desk.isPresented) {
                OverheardSheet()
                    .presentationDetents([.medium, .large])
                    .presentationBackground(Theme.panel)
                    .environment(store)
            }
        } else {
            content
        }
    }
}

/// Everything overheard so far, with the conversation that is playing at the bottom.
struct OverheardSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private let bottomID = "overheard-bottom"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if let desk = store.overheard {
                            ForEach(desk.history) { record in
                                RecordView(record: record, isLatest: record.id == desk.latest?.id)
                            }
                        }
                        Color.clear.frame(height: 1).id(bottomID)
                    }
                    .padding()
                }
                .defaultScrollAnchor(.bottom)
                .onChange(of: store.overheard?.partialText) { scroll(proxy) }
                .onChange(of: store.overheard?.latest?.lines.count) { scroll(proxy) }
            }
            .background(Theme.panel)
            .navigationTitle("Overheard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Label("Done", systemImage: "checkmark") }
                }
            }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(bottomID, anchor: .bottom) }
    }
}

private struct RecordView: View {
    @Environment(GameStore.self) private var store
    var record: OverheardRecord
    var isLatest: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                FileLabel("Overheard · \(record.plan.topicLabel)")
                Text("\(store.name(of: record.plan.cue.pair.first)) and \(store.name(of: record.plan.cue.pair.second))")
                    .caseTitleStyle(.title3)
                if isLatest, store.overheard?.isListening == true {
                    Text("They have not noticed you. Note anything useful.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            ForEach(record.lines) { line in
                LineView(line: line, leading: line.speaker == record.plan.cue.opener)
            }
            if isLatest, let desk = store.overheard, desk.isListening, let beat = desk.speakingBeat,
               beat < record.plan.beats.count {
                let speaker = record.plan.beats[beat].speaker
                SpeakingView(name: store.name(of: speaker), text: desk.partialText,
                             leading: speaker == record.plan.cue.opener)
            }
            if isLatest, store.overheard?.isListening == false, record.lines.count < record.plan.beats.count {
                Text("You stepped away before they finished.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, 12)
    }
}

private struct LineView: View {
    @Environment(GameStore.self) private var store
    @ScaledMetric(relativeTo: .body) private var maxWidth = Theme.bubbleMaxWidth
    var line: OverheardLine
    var leading: Bool

    var body: some View {
        let desk = store.overheard
        let noted = desk?.isNoted(line, in: store) ?? false
        let canNote = desk?.canNote(line, in: store) ?? false
        let isLead = desk?.newLeads.contains(line.id) ?? false
        Bubble(leading: leading, maxWidth: maxWidth) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(store.name(of: line.speaker))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if isLead {
                        Text("NEW LEAD")
                            .font(.caption2.monospaced().weight(.bold))
                            .foregroundStyle(Theme.accent)
                    }
                }
                Text(line.text)
                if noted {
                    Label("In notebook", systemImage: "pin.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                } else if canNote {
                    Button { desk?.note(line, in: store) } label: {
                        Label("Note it", systemImage: "pin")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if canNote { Button("Note it") { desk?.note(line, in: store) } }
        }
    }
}

private struct SpeakingView: View {
    @ScaledMetric(relativeTo: .body) private var maxWidth = Theme.bubbleMaxWidth
    var name: String
    var text: String
    var leading: Bool

    var body: some View {
        Bubble(leading: leading, maxWidth: maxWidth) {
            if text.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("\(name) leans in…").foregroundStyle(.secondary)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(name).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(text)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) is talking")
    }
}

private struct Bubble<Content: View>: View {
    var leading: Bool
    var maxWidth: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        HStack {
            if !leading { Spacer(minLength: 40) }
            content
                .font(.body)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(leading ? Theme.suspectBubble : Theme.raised, in: RoundedRectangle(cornerRadius: 18))
                .frame(maxWidth: maxWidth, alignment: .leading)
            if leading { Spacer(minLength: 40) }
        }
    }
}
