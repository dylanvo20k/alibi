#if DEBUG
import Foundation

/// Debug only, for screenshots: `-AlibiDeductionDemo <n>` forms up to n deductions from whatever the
/// notebook holds when the deductions section first appears (pair with `-AlibiAutoplay notebook`).
/// `-AlibiDeductionDemoSheet YES` then opens the craft sheet showing the last one.
@MainActor
enum DeductionDemo {
    private static var didRun = false

    static func run(_ store: GameStore, openSheet: () -> Void) async {
        let defaults = UserDefaults.standard
        let count = defaults.integer(forKey: "AlibiDeductionDemo")
        guard count > 0, !didRun else { return }
        didRun = true
        let items = store.craftableEntries
        var formed = 0
        outer: for i in items.indices {
            for j in items.indices where j > i {
                guard formed < count else { break outer }
                if case .formed = await store.craft(items[i], items[j]) { formed += 1 }
            }
        }
        if defaults.bool(forKey: "AlibiDeductionDemoSheet") { openSheet() }
    }
}
#endif
