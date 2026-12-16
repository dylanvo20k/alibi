import Foundation

/// Switch for the post-verdict reconstruction of the evening. On by default;
/// `-AlibiFeaturereconstruction NO` turns it off (the verdict then behaves exactly as before).
///
/// Debug only: `-AlibiReconstructionTime <seconds>` pins playback to one moment for repeatable screenshots.
enum ReconstructionFeature {
    static let launchKey = "AlibiFeaturereconstruction"

    static var isEnabled: Bool { isEnabled(UserDefaults.standard) }

    static func isEnabled(_ defaults: UserDefaults) -> Bool {
        defaults.object(forKey: launchKey) == nil ? true : defaults.bool(forKey: launchKey)
    }

    static var pinnedTime: Double? {
        #if DEBUG
        let defaults = UserDefaults.standard
        return defaults.object(forKey: "AlibiReconstructionTime") == nil ? nil : defaults.double(forKey: "AlibiReconstructionTime")
        #else
        return nil
        #endif
    }

    /// The replay starts on its own after the reveal only when the case was solved; otherwise it is offered.
    static func playsAutomatically(after outcome: Outcome) -> Bool { outcome == .solved }
}
