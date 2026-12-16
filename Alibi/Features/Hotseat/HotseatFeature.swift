import Foundation

/// Launch switches for the two-detective mode.
///
/// - `-AlibiFeaturehotseat NO` hides the mode (it is on by default).
/// - Debug only: `-AlibiHotseatAutostart YES` opens a match on launch, and
///   `-AlibiHotseatDemo <race|won>` plays moves for each detective first, for screenshots.
enum HotseatFeature {
    static let flagKey = "AlibiFeaturehotseat"

    static var isEnabled: Bool { isEnabled(in: .standard) }

    static func isEnabled(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: flagKey) == nil ? true : defaults.bool(forKey: flagKey)
    }

    static var autostart: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "AlibiHotseatAutostart") || demoStep != nil
        #else
        false
        #endif
    }

    #if DEBUG
    /// `-AlibiHotseatDemo race` plays a few moves for each detective; `won` has detective 1 solve it.
    /// `-AlibiHotseatCurtain YES` leaves the handoff curtain up.
    static var demoStep: String? {
        UserDefaults.standard.string(forKey: "AlibiHotseatDemo")
    }

    static var keepsCurtain: Bool {
        UserDefaults.standard.bool(forKey: "AlibiHotseatCurtain")
    }
    #endif
}
