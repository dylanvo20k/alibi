// Features/IntentsWidgets/Board/WidgetBackground.swift
import SwiftUI

/// The widget's own background: the night panel with a faint lamp glow in one corner.
struct WidgetBackground: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        LinearGradient(colors: [BoardColors.card, BoardColors.night], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
