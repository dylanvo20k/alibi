import Foundation
import simd
import Testing
@testable import Alibi

/// PLAN-GAME 4.2: twelve generic evidence forms, brass plus one other material, each its own outline.
@Suite struct EvidenceFormTests {
    @Test(arguments: EvidenceForm.allCases)
    func formIsBrassPlusOneMaterialOnItsBase(_ form: EvidenceForm) throws {
        let parts = PropBuilder.evidence(form)
        #expect(parts.materials.count == 2, "\(form): \(parts.materials)")
        #expect(parts.materials.contains(Palette.brass), "\(form) shows brass")
        let box = try #require(parts.bounds)
        #expect(abs(box.center.y - box.size.y / 2) <= 0.005, "\(form) stands on y 0")
        #expect(abs(box.center.x) < 0.1 && abs(box.center.z) < 0.1, "\(form) is centred on its footprint")
        #expect(parts.triangleCount <= (form == .displayCase ? 1_500 : 600), "\(form): \(parts.triangleCount)")
        #expect(box.size.max() >= 0.1, "\(form) reads at overview distance")
    }

    @Test func formsHaveTheirOwnOutlines() throws {
        let sizes = try EvidenceForm.allCases.map { try #require(PropBuilder.evidence($0).bounds).size }
        for i in sizes.indices {
            for j in sizes.indices where i < j {
                #expect(simd_abs(sizes[i] - sizes[j]).max() > 0.015,
                        "\(EvidenceForm.allCases[i]) and \(EvidenceForm.allCases[j]) share an outline")
            }
        }
    }

    @Test func formsAreShownLargerThanLifeExceptTheDisplayCase() {
        #expect(PropBuilder.evidenceScale(for: .displayCase) == 1)
        for form in EvidenceForm.allCases where form != .displayCase {
            #expect(PropBuilder.evidenceScale(for: form) == PropBuilder.evidenceScale)
        }
    }

    @Test func placedFormsAreTwoDrawsEach() throws {
        let b = try KitFixtures.blueprint()
        for form in EvidenceForm.allCases {
            var draws = 0
            MeshMath.walk(b.root) { n, _ in
                if n.role == .evidenceProp(KitFixtures.item(form)) {
                    MeshMath.walk(n) { m, _ in if m.shape != nil { draws += 1 } }
                }
            }
            #expect(draws == 2, "\(form): \(draws) draws")
        }
    }
}
