// AlibiWidgets/AlibiWidgetsBundle.swift
// The widget extension: today it holds only the case Live Activity.
import SwiftUI
import WidgetKit

@main
struct AlibiWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CaseActivityWidget()
    }
}
