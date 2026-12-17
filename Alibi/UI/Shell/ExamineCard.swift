import SwiftUI

/// The close-up of one piece of evidence. Examining is free and does not collect: the player takes the
/// item with "Take" (product decision 8.4.2).
struct ExamineCard: View {
    @Environment(GameStore.self) private var store
    var evidence: EvidenceID
    /// Its own rounded surface when floating over the scene; none inside the compact sheet.
    var floating = true

    var body: some View {
        let item = store.evidence(evidence)
        let taken = store.hasTaken(evidence)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                FileLabel(item.flatMap { store.room(of: .evidence($0.id))?.displayName(in: store.sceneLayout) } ?? "Exhibit")
                Spacer()
                Button(action: store.dismissExamine) {
                    Label("Close", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Close")
            }
            Text(item?.title ?? "")
                .caseTitleStyle(.title2)
                .accessibilityAddTraits(.isHeader)
            Text(item?.detail ?? "")
                .font(.body)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if taken {
                Label("In your notebook", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.confirm)
            } else {
                Button(action: take) {
                    Label("Take", systemImage: "hand.raised.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.lamp)
                .controlSize(.large)
                .disabled(store.state?.verdict != nil)
                .accessibilityHint("Adds it to your notebook so you can show it to a suspect.")
            }
        }
        .padding(floating ? 18 : 4)
        .background(floating ? Theme.panel.opacity(0.96) : .clear, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            if floating {
                RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.accent.opacity(0.35), lineWidth: 1)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func take() {
        store.take(evidence)
        let title = store.evidence(evidence)?.title ?? "Evidence"
        AccessibilityNotification.Announcement("\(title) added to your notebook").post()
    }
}
