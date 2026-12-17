// UI/Duo/DevicePolicy.swift
// SF6: pure rules for the hinge. How far the façade opens for a hinge reading, and when the Duo stands
// half open as a desk. Foundation only, so it is unit tested. Owned by DEV.
//
// The hinge drives cosmetic motion only (D12): the façade's swing. Layout never reads it; the shell's
// `ArrangementView` keeps both halves off the fold by itself.
import Foundation

/// A plain reading of the device hinge, free of SwiftUI. Nil wherever a reading is optional means "no
/// hinge here" (every regular iPhone, and the Duo's outer display).
struct HingeReading: Equatable, Sendable {
    enum Status: Equatable, Sendable { case closed, partiallyOpen, fullyOpen }
    var status: Status
    /// The angle as the system reports it: 0 closed, about 180 flat.
    var degrees: Double
}

enum DevicePolicy {
    /// Openings are rounded to this step so hinge jitter does not produce a new scene every frame.
    static let openingStep: Float = 1 / 48
    /// The house starts to open past this angle and is fully open beyond `fullAngle`.
    static let startAngle = 20.0
    static let fullAngle = 160.0

    /// The façade's target, 0 closed ... 1 open. While the Duo unfolds it follows the hinge. With no hinge
    /// (every other iPhone), or folded shut (the Duo's outer display, which is a whole phone of its own),
    /// the house is closed until the launch beat and then opens: so folding the Duo closes the house and the
    /// outer display opens it again.
    static func opening(hinge: HingeReading?, launchOpened: Bool) -> Float {
        guard let hinge else { return launchOpened ? 1 : 0 }
        switch hinge.status {
        case .closed:
            return launchOpened ? 1 : 0
        case .fullyOpen:
            return 1
        case .partiallyOpen:
            let t = (hinge.degrees - startAngle) / (fullAngle - startAngle)
            let clamped = Float(min(max(t, 0), 1))
            let eased = clamped * clamped * (3 - 2 * clamped)
            return quantised(eased)
        }
    }

    static func quantised(_ value: Float) -> Float {
        (min(max(value, 0), 1) / openingStep).rounded() * openingStep
    }

    /// Angles at which a half-open hinge enters the desk pose (the tent-mode prototype's band) ...
    static let deskEnter: ClosedRange<Double> = 35...155
    /// ... and the wider band it must leave before the pose ends, so it does not flicker mid-fold.
    static let deskExit: ClosedRange<Double> = 25...165

    /// Whether the Duo stands half open on a table: the flat half is the desk, the upright half the stage.
    static func isDeskPose(_ reading: HingeReading?, wasDesk: Bool) -> Bool {
        guard let reading, reading.status == .partiallyOpen else { return false }
        return (wasDesk ? deskExit : deskEnter).contains(reading.degrees)
    }
}

/// What a notebook card dropped on the stage does. Pure: built from plain values so the rules are tested
/// without a store or a stage.
enum DropResolver {
    struct Context: Equatable, Sendable {
        var isInvestigating: Bool
        /// A reply is streaming, the judge is working, or the lineup is open.
        var isBusy: Bool
        var hasVerdict: Bool
        /// Suspects of the case who still have questions left.
        var canQuestion: Set<SuspectID>
        /// Notebook entries that prove something and can therefore be presented.
        var presentable: Set<UUID>
    }

    /// The suspect to present `entry` to, or nil when the drop should do nothing.
    static func recipient(of entry: UUID?, droppedOn target: SceneTarget?, context: Context) -> SuspectID? {
        guard let entry, case .suspect(let suspect)? = target else { return nil }
        guard context.isInvestigating, !context.isBusy, !context.hasVerdict else { return nil }
        guard context.canQuestion.contains(suspect), context.presentable.contains(entry) else { return nil }
        return suspect
    }
}
