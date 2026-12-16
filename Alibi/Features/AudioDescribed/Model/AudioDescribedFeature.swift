// Features/AudioDescribed/Model/AudioDescribedFeature.swift
// The switch for the accessible diorama: VoiceOver elements over the 3D stage, rotors, and the
// audio-described scene narration. On by default; `-AlibiFeatureaudiodescribed NO` turns it off.
import Foundation

enum AudioDescribedFeature {
    static let launchArgument = "-AlibiFeatureaudiodescribed"
    /// DEBUG aid: draws the accessibility frames over the stage so their placement can be checked by eye.
    static let showFramesArgument = "-AlibiAudioDescribedShowFrames"

    /// DEBUG aid: reads the narration for every new shot, as if Describe had been tapped.
    static let autoDescribeArgument = "-AlibiAudioDescribedAuto"

    static let isEnabled: Bool = isEnabled(ProcessInfo.processInfo.arguments)
    static let describesOnLaunch: Bool = flag(autoDescribeArgument, in: ProcessInfo.processInfo.arguments, default: false)
    static let showsFrames: Bool = flag(showFramesArgument, in: ProcessInfo.processInfo.arguments, default: false)

    /// Enabled unless the launch argument is followed by a falsy value.
    static func isEnabled(_ arguments: [String]) -> Bool {
        flag(launchArgument, in: arguments, default: true)
    }

    /// `NAME YES|NO|true|false|1|0`; a bare trailing `NAME` counts as yes.
    static func flag(_ name: String, in arguments: [String], default fallback: Bool) -> Bool {
        guard let index = arguments.lastIndex(of: name) else { return fallback }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else { return true }
        switch arguments[valueIndex].lowercased() {
        case "yes", "true", "1": return true
        case "no", "false", "0": return false
        default: return fallback
        }
    }
}
