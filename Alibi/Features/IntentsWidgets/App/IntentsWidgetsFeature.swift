// Features/IntentsWidgets/App/IntentsWidgetsFeature.swift
// Siri, Shortcuts, Spotlight and the Home Screen widget. On by default; `-AlibiFeatureintentswidgets NO`
// turns the in-app side off (no board publishing, no Spotlight, no routing).
import Foundation

enum IntentsWidgetsFeature {
    static let defaultEnabled = true
    static let argument = "-AlibiFeatureintentswidgets"
    /// Debug aid: `-AlibiWidgetGallery YES` shows the widget sizes over the game, for screenshots.
    static let galleryArgument = "-AlibiWidgetGallery"
    /// Debug aid: `-AlibiOpenLink alibi://...` applies a link at launch, as if it came from Siri or a widget.
    static let openLinkArgument = "-AlibiOpenLink"
    /// The case Siri opens when no case is in play yet.
    static let defaultCaseID = "halley-lens"

    static var isEnabled: Bool { isEnabled(ProcessInfo.processInfo.arguments) }
    static var showsGallery: Bool { flag(galleryArgument, in: ProcessInfo.processInfo.arguments) ?? false }

    static var launchLink: AlibiLink? { launchLink(in: ProcessInfo.processInfo.arguments) }

    static func launchLink(in arguments: [String]) -> AlibiLink? {
        guard let index = arguments.lastIndex(of: openLinkArgument) else { return nil }
        let next = arguments.index(after: index)
        guard next < arguments.endIndex, let url = URL(string: arguments[next]) else { return nil }
        return AlibiLink(url: url)
    }

    static func isEnabled(_ arguments: [String]) -> Bool {
        flag(argument, in: arguments) ?? defaultEnabled
    }

    /// The value after `name`, read as a boolean. Nil when the argument is absent or not a boolean.
    static func flag(_ name: String, in arguments: [String]) -> Bool? {
        guard let index = arguments.lastIndex(of: name) else { return nil }
        let next = arguments.index(after: index)
        guard next < arguments.endIndex else { return true }
        switch arguments[next].lowercased() {
        case "yes", "true", "1": return true
        case "no", "false", "0": return false
        default: return nil
        }
    }
}
