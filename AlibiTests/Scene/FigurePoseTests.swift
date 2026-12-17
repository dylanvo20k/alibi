import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct FigurePoseTests {
    static let suspects = ["vance", "park", "bell"].map { SuspectID(rawValue: $0) }

    /// The Halley figures' rigs, from their looks (independent of what has been built in this process).
    static func rig(_ suspect: SuspectID) -> FigureRig {
        HalleyLensDiorama.figures().first { $0.look.suspect == suspect }.map { FigureSpec(look: $0.look).rig } ?? .standard
    }

    /// How far a joint moved, in "readable units": 4 cm, 0.12 rad (about 7 degrees) or a 6% scale change each
    /// count as 1. A joint "differs" when the sum reaches 1.
    static func distance(_ a: FigurePose.JointPose, _ b: FigurePose.JointPose) -> Float {
        simd_length(a.offset - b.offset) / 0.04 + simd_length(a.euler - b.euler) / 0.12
            + simd_length(a.scale - b.scale) / 0.06
    }

    static func differingJoints(_ a: FigurePose, _ b: FigurePose) -> Int {
        FigureJoint.allCases.filter { distance(a[$0], b[$0]) >= 1 }.count
    }

    static func maxDeviation(_ p: FigurePose) -> (offset: Float, euler: Float, scale: Float) {
        var o: Float = 0, e: Float = 0, s: Float = 0
        for j in FigureJoint.allCases {
            o = max(o, simd_length(p[j].offset))
            e = max(e, abs(p[j].euler).max())
            s = max(s, abs(p[j].scale - 1).max())
        }
        return (o, e, s)
    }

    @Test(arguments: suspects)
    func everyPairOfMoodsDiffersInAtLeastThreeJoints(_ suspect: SuspectID) {
        for activity in [Activity.idle, .listening] {
            for a in Mood.allCases {
                for b in Mood.allCases where a.rawValue < b.rawValue {
                    let pa = FigurePose.resting(mood: a, activity: activity, rig: Self.rig(suspect), subdued: false)
                    let pb = FigurePose.resting(mood: b, activity: activity, rig: Self.rig(suspect), subdued: false)
                    #expect(Self.differingJoints(pa, pb) >= 3, "\(suspect.rawValue) \(a) vs \(b) (\(activity))")
                }
            }
        }
    }

    @Test func everyPoseHasAllTenJoints() {
        for s in Self.suspects { for m in Mood.allCases { for a in Activity.allCases { for sub in [false, true] {
            #expect(Set(FigurePose.resting(mood: m, activity: a, rig: Self.rig(s), subdued: sub).joints.keys) == Set(FigureJoint.allCases))
            #expect(Set(FigurePose.motion(mood: m, activity: a, t: 1.3, talkEnergy: 1, reduceMotion: sub).joints.keys)
                == Set(FigureJoint.allCases))
        } } } }
    }

    @Test func calmIdleIsTheRestPose() {
        for s in Self.suspects {
            #expect(FigurePose.resting(mood: .calm, activity: .idle, rig: Self.rig(s), subdued: false) == .identity)
        }
    }

    @Test func activitiesAndSubduedChangeThePose() {
        let s = SuspectID(rawValue: "bell")
        let calm = FigurePose.resting(mood: .calm, activity: .idle, rig: Self.rig(s), subdued: false)
        for a in [Activity.listening, .thinking, .talking] {
            #expect(calm != FigurePose.resting(mood: .calm, activity: a, rig: Self.rig(s), subdued: false))
        }
        #expect(calm != FigurePose.resting(mood: .calm, activity: .idle, rig: Self.rig(s), subdued: true))
        // Thinking puts the free hand near the chin, at least 25 cm up from rest.
        let think = FigurePose.resting(mood: .calm, activity: .thinking, rig: Self.rig(s), subdued: false)
        let free = Self.rig(s).freeHand
        #expect(think[free].offset.y > 0.25)
    }

    @Test(arguments: suspects)
    func evasiveHabitUsesTheFreeHand(_ suspect: SuspectID) {
        let rig = Self.rig(suspect)
        let p = FigurePose.resting(mood: .evasive, activity: .idle, rig: Self.rig(suspect), subdued: false)
        #expect(simd_length(p[rig.freeHand].offset) > 0.08)
        #expect(simd_length(p[rig.propHand].offset) < 1e-6)
    }

    @Test func propFollowsItsHand() {
        for s in Self.suspects { for m in Mood.allCases { for a in Activity.allCases {
            let rig = Self.rig(s)
            let p = FigurePose.resting(mood: m, activity: a, rig: Self.rig(s), subdued: false)
            #expect(p[.prop].offset == p[rig.propHand].offset)
        } } }
        let motion = FigurePose.motion(mood: .nervous, activity: .talking, t: 0.77, talkEnergy: 1, reduceMotion: false)
        #expect(motion[.prop].offset == motion[.handL].offset)
        #expect(motion[.prop].offset == motion[.handR].offset)
    }

    @Test func blendHitsBothEndsAndClamps() {
        let a = FigurePose.resting(mood: .calm, activity: .idle, rig: Self.rig(Self.suspects[0]), subdued: false)
        let b = FigurePose.resting(mood: .caught, activity: .talking, rig: Self.rig(Self.suspects[0]), subdued: false)
        #expect(FigurePose.blend(a, b, t: 0) == a)
        #expect(FigurePose.blend(a, b, t: 1) == b)
        #expect(FigurePose.blend(a, b, t: 3) == b)
        #expect(FigurePose.blend(a, b, t: -1) == a)
        #expect(FigurePose.blend(a, b, t: .nan) == a)
        // Missing joints blend from the rest transform.
        let partial = FigurePose(joints: [.head: .init(euler: [0.4, 0, 0])])
        let mid = FigurePose.blend(partial, b, t: 0.5)
        #expect(Set(mid.joints.keys) == Set(FigureJoint.allCases))
    }

    @Test func blendIsContinuous() {
        let a = FigurePose.resting(mood: .evasive, activity: .thinking, rig: Self.rig(Self.suspects[1]), subdued: true)
        let b = FigurePose.resting(mood: .nervous, activity: .talking, rig: Self.rig(Self.suspects[1]), subdued: false)
        var previous = FigurePose.blend(a, b, t: 0)
        for i in 1...100 {
            let next = FigurePose.blend(a, b, t: Float(i) / 100)
            for j in FigureJoint.allCases { #expect(Self.distance(previous[j], next[j]) < 0.2) }
            previous = next
        }
    }

    @Test func repeatedBlendingConvergesOnTheTarget() {
        // How the stage uses it: ease the current pose towards the target every frame.
        let target = FigurePose.resting(mood: .caught, activity: .idle, rig: Self.rig(Self.suspects[2]), subdued: false)
        var current = FigurePose.resting(mood: .evasive, activity: .listening, rig: Self.rig(Self.suspects[2]), subdued: false)
        let step = 1 - exp(-Float(1.0 / 60) / 0.13)
        for _ in 0..<60 { current = FigurePose.blend(current, target, t: step) }
        for j in FigureJoint.allCases { #expect(Self.distance(current[j], target[j]) < 0.05) }
    }

    @Test func motionIsZeroAtTimeZero() {
        for m in Mood.allCases { for a in Activity.allCases {
            let p = FigurePose.motion(mood: m, activity: a, t: 0, talkEnergy: 1, reduceMotion: false)
            let d = Self.maxDeviation(p)
            #expect(d.offset < 1e-6 && d.euler < 1e-6 && d.scale < 1e-6, "\(m) \(a)")
        } }
    }

    @Test func oscillatorsAreBoundedAndMove() {
        for m in Mood.allCases { for a in Activity.allCases {
            var moved = false
            for i in 0..<400 {
                let t = Float(i) * 0.037
                let p = FigurePose.motion(mood: m, activity: a, t: t, talkEnergy: 1, reduceMotion: false)
                let d = Self.maxDeviation(p)
                #expect(d.offset <= 0.05 && d.euler <= 0.6 && d.scale <= 0.9)
                for j in [FigureJoint.body, .head, .handL] where p[j].scale != .one || p[j].euler != .zero
                    || p[j].offset != .zero { moved = true }
            }
            #expect(moved, "\(m) \(a)")
        } }
    }

    @Test func reduceMotionHalvesEveryAmplitude() {
        for m in Mood.allCases { for a in Activity.allCases {
            for i in 0..<50 {
                let t = Float(i) * 0.173
                let full = FigurePose.motion(mood: m, activity: a, t: t, talkEnergy: 0.8, reduceMotion: false)
                let half = FigurePose.motion(mood: m, activity: a, t: t, talkEnergy: 0.8, reduceMotion: true)
                for j in FigureJoint.allCases {
                    #expect(simd_distance(half[j].offset * 2, full[j].offset) < 1e-5)
                    #expect(simd_distance(half[j].euler * 2, full[j].euler) < 1e-5)
                    #expect(simd_distance((half[j].scale - 1) * 2, full[j].scale - 1) < 1e-5)
                }
            }
        } }
    }

    @Test func talkEnergyDrivesTheTalkBob() {
        let t: Float = 0.41
        let quiet = FigurePose.motion(mood: .calm, activity: .talking, t: t, talkEnergy: 0, reduceMotion: false)
        let idle = FigurePose.motion(mood: .calm, activity: .idle, t: t, talkEnergy: 0, reduceMotion: false)
        let loud = FigurePose.motion(mood: .calm, activity: .talking, t: t, talkEnergy: 1, reduceMotion: false)
        #expect(quiet == idle)
        #expect(Self.distance(loud[.head], idle[.head]) > 0.3)
    }

    @Test func evasiveGlancesBackTowardsTheCamera() {
        // At the middle of the 2.5 s cycle the head turns back by about half a radian.
        let p = FigurePose.motion(mood: .evasive, activity: .idle, t: 1.25, talkEnergy: 0, reduceMotion: false)
        #expect(p[.head].euler.y < -0.45)
        let rest = FigurePose.resting(mood: .evasive, activity: .idle, rig: Self.rig(Self.suspects[2]), subdued: false)
        #expect(rest[.head].euler.y + rest[.body].euler.y > 0.7)
    }

    @Test func unknownSuspectStillGetsAPose() {
        let p = FigurePose.resting(mood: .nervous, activity: .idle, suspect: SuspectID(rawValue: "nobody"), subdued: false)
        #expect(Set(p.joints.keys) == Set(FigureJoint.allCases))
    }
}
