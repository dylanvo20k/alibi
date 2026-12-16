// App/DebugOrientation.swift
#if DEBUG
import UIKit

/// Debug only: `-AlibiOrientation landscape|landscapeLeft|landscapeRight|portrait` asks the window scene to
/// rotate at launch, so simulator screenshots and layout checks can cover landscape without a person turning
/// the device (simctl has no rotate command). Compiled out of Release builds.
@MainActor
enum DebugOrientation {
    static let argument = "-AlibiOrientation"

    static func requested(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> UIInterfaceOrientationMask? {
        guard let index = arguments.lastIndex(of: argument), index + 1 < arguments.count else { return nil }
        switch arguments[index + 1] {
        case "landscape", "landscapeRight": return .landscapeRight
        case "landscapeLeft": return .landscapeLeft
        case "portrait": return .portrait
        default: return nil
        }
    }

    static func apply() {
        guard let mask = requested() else { return }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                print("ALIBI_ORIENTATION_ERROR \(error.localizedDescription)")
            }
        }
    }
}
#endif
