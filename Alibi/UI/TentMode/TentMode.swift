import SwiftUI

/// The interrogation-table mode for a half-open iPhone Duo.
///
/// - Feature flag: on by default; `-AlibiFeaturetentmode NO` turns it off.
/// - Debug only: `-AlibiTentPose <degrees>` pretends the hinge is partially open at that angle, so the
///   table can be seen on a flat simulator. Inert in Release builds.
enum TentMode {
    static let flagKey = "AlibiFeaturetentmode"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: flagKey) == nil || UserDefaults.standard.bool(forKey: flagKey)
    }

    /// The pretend reading from `-AlibiTentPose`, if any (debug builds only).
    static var forcedReading: HingeReading? {
        #if DEBUG
        guard UserDefaults.standard.object(forKey: "AlibiTentPose") != nil else { return nil }
        return HingeReading(status: .partiallyOpen, degrees: UserDefaults.standard.double(forKey: "AlibiTentPose"))
        #else
        return nil
        #endif
    }
}

extension HingeReading {
    /// Converts the system's hinge context. A context without a hinge (every regular iPhone, or a window
    /// that is not on the folding display) gives nil.
    init?(_ context: DeviceHingeContext) {
        guard let hinge = context.hinge else { return nil }
        let status: Status
        switch hinge.status {
        case .closed: status = .closed
        case .partiallyOpen: status = .partiallyOpen
        case .fullyOpen: status = .fullyOpen
        default: return nil
        }
        self.init(status: status, degrees: hinge.angle.degrees)
    }
}

/// Watches the hinge and keeps `isTablePose` current. The hinge is used as a mode switch (which
/// content goes on which half); the geometry of the halves is still left to `ArrangementView`, which
/// keeps each half clear of the fold.
struct TentPoseObserver: ViewModifier {
    @Binding var isTablePose: Bool

    func body(content: Content) -> some View {
        content
            .onHingeChange(isEnabled: TentMode.isEnabled) { _, new in
                update(HingeReading(new))
            }
            .onAppear {
                if let forced = TentMode.forcedReading { update(forced) }
            }
    }

    private func update(_ reading: HingeReading?) {
        let reading = TentMode.forcedReading ?? reading
        let next = TentPolicy.isTablePose(reading, wasTable: isTablePose)
        if next != isTablePose { isTablePose = next }
    }
}

extension View {
    /// Keeps `isTablePose` in step with the hinge. A no-op on devices without one.
    func observesTentPose(_ isTablePose: Binding<Bool>) -> some View {
        modifier(TentPoseObserver(isTablePose: isTablePose))
    }
}
