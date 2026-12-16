#if DEBUG
import Foundation

/// Debug only: brings a match to a known point through the same calls the panels make, for screenshots.
@MainActor
enum HotseatDemo {
    static func run(_ controller: HotseatController, caseID: String, step: String) async {
        let one = AppEnvironment.make().store, two = AppEnvironment.make().store
        do {
            try await ShellAutoplay.run(one, through: step == "won" ? .verdict : .breakVance)
            try await ShellAutoplay.run(two, through: .question)
        } catch {
            return
        }
        controller.install(one, two, caseID: caseID, style: .turns)
        controller.reconcile()
        if !HotseatFeature.keepsCurtain { controller.beginTurn() }
    }
}
#endif
