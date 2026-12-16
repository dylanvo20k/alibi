import SwiftUI

/// A notebook entry as a row: icon, title and the text it records.
struct EntryRow: View {
    @Environment(GameStore.self) private var store
    var entry: NotebookEntry
    var lineLimit: Int? = 3

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.title(for: entry))
                    .font(.subheadline.weight(.semibold))
                Text(store.detail(for: entry))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(lineLimit)
            }
        } icon: {
            Image(systemName: store.systemImage(for: entry))
                .foregroundStyle(Theme.accent)
        }
        .accessibilityElement(children: .combine)
    }
}
