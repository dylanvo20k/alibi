// AlibiWidgets/CaseBoardWidget.swift
// The Home Screen and Lock Screen case board. The app writes the board to the shared app group
// whenever play changes and asks WidgetKit to reload; the timeline is that one entry.
import SwiftUI
import WidgetKit

struct CaseBoardEntry: TimelineEntry {
    var date: Date
    var board: CaseBoardSnapshot
}

struct CaseBoardProvider: TimelineProvider {
    func placeholder(in context: Context) -> CaseBoardEntry {
        CaseBoardEntry(date: .now, board: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (CaseBoardEntry) -> Void) {
        let board = context.isPreview ? (BoardStore.shared.load() ?? .sample) : current()
        completion(CaseBoardEntry(date: .now, board: board))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<CaseBoardEntry>) -> Void) {
        completion(Timeline(entries: [CaseBoardEntry(date: .now, board: current())], policy: .never))
    }

    private func current() -> CaseBoardSnapshot {
        BoardStore.shared.load() ?? .empty()
    }
}

struct CaseBoardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CaseBoardWidgetKind.kind, provider: CaseBoardProvider()) { entry in
            CaseBoardWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackgroundView() }
                .widgetURL(AlibiLink.board.url)
        }
        .configurationDisplayName("Case Board")
        .description("Your open case: the suspects, whose story has broken, and the clues you hold.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct CaseBoardWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: CaseBoardEntry

    var body: some View {
        switch family {
        case .systemMedium: MediumBoardView(snapshot: entry.board)
        case .accessoryRectangular: RectangularBoardView(snapshot: entry.board)
        default: SmallBoardView(snapshot: entry.board)
        }
    }
}

private struct WidgetBackgroundView: View {
    var body: some View {
        Rectangle().fill(WidgetBackground())
    }
}
