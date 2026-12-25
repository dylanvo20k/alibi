// UI/DarkRooms/DarkRoomsViews.swift
// What the panel and the HUD show of dark rooms (decision D26): the room list's row that lights a lamp, and
// the one line that explains dark rooms until the first lamp has been lit.
import SwiftUI

/// A dark room in "Search the rooms": one button that lights its lamp. What lies in the room is not listed
/// until it is lit.
struct DarkRoomRow: View {
    @Environment(GameStore.self) private var store
    var room: RoomID

    var body: some View {
        let title = room.displayName(in: store.sceneLayout)
        Button {
            store.lightLamp(in: room)
            AccessibilityNotification.Announcement("\(title): the lamp is lit").post()
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    name(title)
                    Spacer(minLength: 8)
                    action
                }
                VStack(alignment: .leading, spacing: 4) {
                    name(title)
                    action
                }
            }
            .contentShape(Rectangle())
        }
        .tint(.primary)
        // The separator under the row runs its full width, like the lit rooms' rows.
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), dark")
        .accessibilityHint("Lights the lamp.")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("light-\(room.rawValue)")
    }

    private func name(_ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "moon.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title).font(.headline)
        }
    }

    /// An icon and a text side by side, not a `Label`: in a list a label's icon stands in its own column
    /// and the row's separator starts at its title.
    private var action: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "lightbulb")
                .accessibilityHidden(true)
            Text("Light the lamp")
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.accent)
    }
}

/// The first-time line over the scene, in the coach's style. It goes for good once any lamp has been lit.
struct DarkRoomsTip: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let line = "Some rooms are dark. Tap one to light its lamp."

    var body: some View {
        let shows = store.showsDarkRoomsTip
        Group {
            if shows {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "lightbulb")
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                    Text(Self.line)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Theme.panel.opacity(0.92), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.accent.opacity(0.35)))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Tip: \(Self.line)")
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy, value: shows)
    }
}
