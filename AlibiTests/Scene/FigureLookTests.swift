import Foundation
import simd
import Testing
@testable import Alibi

/// PLAN-GAME 4.3: figures from parameters.
@Suite struct FigureLookTests {
    static func look(_ build: FigureLook.Build = .tall, hair: FigureLook.Hair = .bun,
                     accessory: FigureLook.Accessory = .scarf, prop: FigureLook.HandProp = .none,
                     habit: FigureLook.Habit = .glasses, scale: Float = 1) -> FigureLook {
        FigureLook(suspect: SuspectID(rawValue: "t-\(build)-\(hair)-\(accessory)-\(prop)"), build: build,
                   heightScale: scale, coat: .coat5, skin: .skinMid, hair: hair, accessory: accessory,
                   handProp: prop, habit: habit)
    }

    /// Checks the joints of one built figure.
    static func checkJoints(_ look: FigureLook) {
        let node = FigureBuilder.node(FigureSpec(look: look), feet: .zero)
        var joints: [FigureJoint] = []
        var shapes = 0
        MeshMath.walk(node) { n, _ in
            if case .joint(let j)? = n.role { joints.append(j) }
            if let s = n.shape {
                shapes += 1
                if let m = MeshMath.mesh(for: s) {
                    #expect(m.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "\(n.name)")
                }
                #expect(n.material.map { Palette.materials.contains($0) } == true, "\(n.name)")
            }
        }
        #expect(joints.count == FigureJoint.allCases.count && Set(joints) == Set(FigureJoint.allCases), "\(look.suspect.rawValue)")
        #expect(shapes >= 8)
    }

    @Test(arguments: FigureLook.Build.allCases)
    func everyBuildBuilds(_ build: FigureLook.Build) { Self.checkJoints(Self.look(build)) }

    @Test(arguments: FigureLook.Hair.allCases)
    func everyHairBuilds(_ hair: FigureLook.Hair) {
        for build in FigureLook.Build.allCases { Self.checkJoints(Self.look(build, hair: hair)) }
    }

    @Test(arguments: FigureLook.Accessory.allCases)
    func everyAccessoryBuilds(_ accessory: FigureLook.Accessory) {
        for build in FigureLook.Build.allCases { Self.checkJoints(Self.look(build, accessory: accessory)) }
    }

    @Test(arguments: FigureLook.HandProp.allCases)
    func everyHandPropBuilds(_ prop: FigureLook.HandProp) {
        let spec = FigureSpec(look: Self.look(prop: prop))
        Self.checkJoints(spec.look)
        #expect(FigureBuilder.propParts(spec).isEmpty == (prop == .none))
    }

    @Test func carryDecidesThePropHand() {
        #expect(FigureSpec(look: Self.look(prop: .rolledChart)).rig.propHand == .handL)
        #expect(FigureSpec(look: Self.look(prop: .clipboard)).rig.propHand == .handL)
        for prop in [FigureLook.HandProp.torch, .lantern, .flute, .tray, .gavel] {
            #expect(FigureSpec(look: Self.look(prop: prop)).rig.propHand == .handR, "\(prop)")
        }
        let raised = FigureSpec(look: Self.look(prop: .tray)).rig
        #expect(raised.propRest.y > raised.handRest.y + 0.1, "a tray is carried high")
    }

    @Test func heightScaleIsClampedAndScalesTheWholeFigure() {
        #expect(FigureSpec(look: Self.look(scale: 1.3)).scale == 1.08)
        #expect(FigureSpec(look: Self.look(scale: 0.5)).scale == 0.92)
        #expect(FigureSpec(look: Self.look(scale: .nan)).scale == 1)
        func height(_ s: Float) -> Float {
            MeshMath.worldBounds(of: FigureBuilder.node(FigureSpec(look: Self.look(scale: s)), feet: .zero))!.size.y
        }
        #expect(abs(height(1.08) / height(1) - 1.08) < 0.01)
        let spec = FigureSpec(look: Self.look(scale: 1.08))
        if case .interactable(_, .cylinder(let h, _))? = FigureBuilder.node(spec, feet: .zero).role {
            #expect(abs(h - (spec.rig.height * 1.08 + 0.12)) < 1e-4, "the tap capsule grows with the figure")
        } else {
            Issue.record("no capsule")
        }
    }

    @Test(arguments: FigureRig.Habit.allCases)
    func everyHabitMovesAHandWhenEvasive(_ habit: FigureRig.Habit) {
        var rig = FigureSpec(look: Self.look(prop: .torch)).rig
        rig.habit = habit
        let calm = FigurePose.resting(mood: .calm, activity: .idle, rig: rig, subdued: false)
        let evasive = FigurePose.resting(mood: .evasive, activity: .idle, rig: rig, subdued: false)
        let moved = [FigureJoint.handL, .handR].map { simd_length(evasive[$0].offset - calm[$0].offset) }.max()!
        #expect(moved > 0.08, "\(habit): \(moved)")
        // Hands stay out of the body.
        for hand in [FigureJoint.handL, .handR] {
            let p = rig.restPosition(hand) + evasive[hand].offset
            let r = simd_length(SIMD2(p.x, p.z))
            #expect(r >= rig.handRadius * 0.5 || p.y > rig.neck, "\(habit) \(hand)")
        }
    }

    @Test func habitsMatchTheLookNames() {
        #expect(Set(FigureRig.Habit.allCases.map(\.rawValue)) == Set(FigureLook.Habit.allCases.map(\.rawValue)))
    }

    /// Any two figures in one diorama differ in build, coat and hair, and their silhouettes differ by a readable
    /// margin (4 cm of coat radius at some height, or 8 cm of height).
    @Test func figuresInEveryDioramaAreDistinct() {
        for spec in DioramaCatalog.all + [KitFixtures.spec()] {
            let figures = spec.figures.map { FigureSpec(look: $0.look) }
            for i in figures.indices {
                for j in figures.indices where i < j {
                    let a = figures[i], b = figures[j]
                    let label = "\(spec.caseID): \(a.suspect.rawValue) vs \(b.suspect.rawValue)"
                    #expect(a.look.build != b.look.build, "\(label) build")
                    #expect(a.look.coat != b.look.coat, "\(label) coat")
                    #expect(a.look.hair != b.look.hair, "\(label) hair")
                    let radius = zip(a.silhouette(), b.silhouette()).map { abs($0 - $1) }.max() ?? 0
                    #expect(radius >= 0.04 || abs(a.height - b.height) >= 0.08, "\(label) silhouette")
                }
            }
        }
    }

    @Test func registeredRigsReachTheStageByCase() {
        let rig = FigureSpec(look: Self.look(.stout)).rig
        let id = SuspectID(rawValue: "registry-test")
        FigureRigs.shared.register(rig, for: id, caseID: "case-a")
        var other = rig
        other.habit = .smoothHair
        FigureRigs.shared.register(other, for: id, caseID: "case-b")
        #expect(FigureRig.rig(for: id, caseID: "case-a") == rig)
        #expect(FigureRig.rig(for: id, caseID: "case-b") == other)
        #expect(FigureRig.rig(for: id) == other, "without a case: the latest")
        #expect(FigureRig.rig(for: SuspectID(rawValue: "never-built")) == .standard)
    }
}
