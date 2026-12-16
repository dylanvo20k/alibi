// Features/AudioDescribed/UI/AudioDescriptionBar.swift
// A "Describe" chip over the stage, and the caption of the narration while it is read aloud.
import SwiftUI

struct AudioDescriptionBar: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    var layout: SceneLayout?
    var narration: AudioDescriptionController

    var body: some View {
        if let layout, store.phase != .home {
            VStack(alignment: .leading, spacing: 8) {
                Button(action: { describe(layout) }) {
                    Label(narration.isWorking ? "Describing…" : "Describe", systemImage: "eye.circle")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.panel.opacity(0.85), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.primary)
                .accessibilityLabel("Describe the scene")
                .accessibilityHint("Reads an audio description of what the camera shows. Magic tap does the same on the diorama.")
                if let caption = narration.caption, !voiceOver {
                    captionCard(caption)
                        .transition(.opacity)
                }
            }
            .animation(.snappy, value: narration.caption)
            #if DEBUG
            .task(id: store.sceneSnapshot.focus) {
                // Screenshot aid: describe each new shot without a tap.
                guard AudioDescribedFeature.describesOnLaunch else { return }
                try? await Task.sleep(for: .seconds(1.5))
                if !Task.isCancelled { describe(layout) }
            }
            #endif
        }
    }

    private func captionCard(_ caption: SceneNarration) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ScrollView {
                Text(caption.text)
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: 300, maxHeight: 96)
            .scrollBounceBehavior(.basedOnSize)
            Button(action: narration.dismiss) {
                Label("Close description", systemImage: "xmark")
                    .labelStyle(.iconOnly)
                    .font(.footnote.weight(.semibold))
                    .frame(minWidth: 28, minHeight: 28)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Theme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.accent.opacity(0.35), lineWidth: 1))
    }

    private func describe(_ layout: SceneLayout) {
        narration.configure(mode: store.mode)
        let facts = SceneNarrationFactsBuilder.facts(for: DioramaScene(store: store, layout: layout))
        narration.describe(facts, voiceOver: voiceOver)
    }
}
