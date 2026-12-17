// UI/FaceToFace/FaceToFaceBanner.swift
// SF2 Face to Face: a card over the scene while a confrontation plays. It says who was brought to whom, then
// carries the visitor's line when the story gives way. Owned by INT; hosted in the scene HUD.
import SwiftUI

struct FaceToFaceBanner: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let model = store.features.faceToFace
        Group {
            if let current = model.current {
                card(current)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: model.current?.id)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.current?.stage)
        .onChange(of: model.current?.stage) { _, stage in
            announce(stage, model.current)
        }
        .onChange(of: model.current?.outcome) { _, outcome in
            guard let outcome, outcome != .cancelled, let current = model.current, let line = status(current) else { return }
            AccessibilityNotification.Announcement(line).post()
        }
        .onChange(of: model.current?.asideOrigin) { _, origin in
            guard origin != nil, let current = model.current, !current.aside.isEmpty else { return }
            AccessibilityNotification.Announcement("\(store.name(of: current.visitor)) said: \(current.aside)").post()
        }
    }

    private func card(_ current: FaceToFaceModel.Confrontation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            let quoting = current.stage == .aside || (current.stage == .returning && !current.aside.isEmpty)
            if !quoting {
                HStack(spacing: 6) {
                    Image(systemName: "person.2.fill")
                        .foregroundStyle(Theme.accent)
                    Text(heading(current))
                        .font(.footnote.weight(.semibold))
                        .lineLimit(2)
                }
            }
            if quoting {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: "person.2.fill")
                            .foregroundStyle(Theme.accent)
                            .font(.caption)
                        FileLabel(store.name(of: current.visitor))
                    }
                    Text(current.aside.isEmpty ? "…" : "\u{201C}\(current.aside)\u{201D}")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let line = status(current) {
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(lineColor(current))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: 340, alignment: .leading)
        .background(Theme.panel.opacity(0.92), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Theme.accent.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(current))
    }

    // MARK: Words

    private func heading(_ c: FaceToFaceModel.Confrontation) -> String {
        "Face to Face: \(store.name(of: c.visitor)) and \(store.name(of: c.host))"
    }

    private func status(_ c: FaceToFaceModel.Confrontation) -> String? {
        let visitor = first(c.visitor), host = first(c.host)
        switch (c.stage, c.outcome) {
        case (.crossing, _):
            return "\(visitor) crosses to \(host)."
        case (.facing, .broke?):
            return "\(host)'s story gives way."
        case (.facing, .held?):
            return "\(host) sticks to the story."
        case (.facing, _):
            return "\(host) hears \(visitor)'s words…"
        case (.aside, _):
            return nil
        case (.returning, .broke?):
            return "\(host)'s story gave way."
        case (.returning, .held?):
            return "\(host) stuck to the story."
        case (.returning, _):
            return "\(visitor) goes back."
        }
    }

    private func lineColor(_ c: FaceToFaceModel.Confrontation) -> Color {
        c.outcome == .broke ? Theme.alarm : .secondary
    }

    private func accessibilityText(_ c: FaceToFaceModel.Confrontation) -> String {
        var parts = [heading(c)]
        if !c.aside.isEmpty { parts.append("\(store.name(of: c.visitor)) said: \(c.aside)") }
        else if let line = status(c) { parts.append(line) }
        return parts.joined(separator: ". ")
    }

    private func announce(_ stage: FaceToFaceStage?, _ c: FaceToFaceModel.Confrontation?) {
        guard let stage, let c else { return }
        switch stage {
        case .crossing:
            AccessibilityNotification.Announcement(
                "\(store.name(of: c.visitor)) is brought face to face with \(store.name(of: c.host))").post()
        case .facing, .aside, .returning:
            break
        }
    }

    private func first(_ id: SuspectID) -> String {
        SuspectPromptBuilder.firstName(of: store.name(of: id))
    }
}
