import Testing
import UIKit
@testable import Alibi

@Suite struct OrientationPolicyTests {
    @Test func regularIPhonesArePortraitOnly() {
        #expect(OrientationPolicy.mask(hasHinge: false) == .portrait)
    }

    @Test func duoAllowsEveryOrientation() {
        #expect(OrientationPolicy.mask(hasHinge: true) == .all)
    }

    @MainActor @Test func hingeReportIsSticky() {
        let policy = OrientationPolicy.shared
        policy.hingeReported(available: false)
        let before = policy.hasHinge
        policy.hingeReported(available: true)
        #expect(policy.hasHinge)
        policy.hingeReported(available: false)
        #expect(policy.hasHinge)
        _ = before
    }
}
