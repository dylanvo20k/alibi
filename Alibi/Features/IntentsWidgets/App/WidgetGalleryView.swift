// Features/IntentsWidgets/App/WidgetGalleryView.swift
// Debug aid (`-AlibiWidgetGallery YES`): the widget sizes drawn in the app with the live board and a
// sample mid-case board, so the widget can be checked without adding it to a Home Screen.
import SwiftUI

struct WidgetGalleryView: View {
    var live: CaseBoardSnapshot
    var onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Widget preview").font(.title2.weight(.semibold))
                    Spacer()
                    Button("Close", action: onClose).buttonStyle(.bordered)
                }
                section("Your board", board: live)
                section("Mid-case sample", board: .sample)
            }
            .padding()
        }
        .background(LinearGradient(colors: [BoardColors.panel, BoardColors.night], startPoint: .top, endPoint: .bottom))
        .foregroundStyle(BoardColors.paper)
    }

    private func section(_ title: String, board: CaseBoardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            BoardStampLabel(text: title)
            HStack(alignment: .top, spacing: 14) {
                tile(SmallBoardView(snapshot: board), width: 158, height: 158)
                tile(RectangularBoardView(snapshot: board).foregroundStyle(.white), width: 160, height: 72)
            }
            tile(MediumBoardView(snapshot: board), width: 338, height: 158)
        }
    }

    private func tile(_ content: some View, width: CGFloat, height: CGFloat) -> some View {
        content
            .padding(14)
            .frame(width: width, height: height)
            .background(WidgetBackground(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
