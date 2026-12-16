import Foundation
import Testing
import simd
@testable import Alibi

struct FlashlightSearchTests {
    let beam = FlashlightBeam(origin: .zero, direction: [0, 0, -1], range: 6)

    @Test func centreOfTheConeIsFullyLit() {
        #expect(FlashlightSearch.illumination(of: [0, 0, -3], by: beam) == 1)
    }

    @Test func outsideTheConeIsDark() {
        // 45 degrees off axis.
        #expect(FlashlightSearch.illumination(of: [3, 0, -3], by: beam) == 0)
        // Behind the lamp.
        #expect(FlashlightSearch.illumination(of: [0, 0, 3], by: beam) == 0)
    }

    @Test func beyondRangeIsDark() {
        #expect(FlashlightSearch.illumination(of: [0, 0, -7], by: beam) == 0)
    }

    @Test func edgeOfTheConeFadesSmoothly() {
        let angle = (FlashlightSearch.innerDegrees + FlashlightSearch.outerDegrees) / 2 * .pi / 180
        let point = SIMD3<Float>(tan(angle) * 3, 0, -3)
        let level = FlashlightSearch.illumination(of: point, by: beam)
        #expect(level > 0.3 && level < 0.7)
    }

    @Test func beamSitsOnTheViewRayShortOfTheFocus() {
        let b = FlashlightSearch.beam(rayOrigin: [0, 2, 8], rayDirection: [0, 0, -2], cameraDistance: 8)
        #expect(simd_length(b.direction - [0, 0, -1]) < 1e-5)
        let throwDistance = FlashlightSearch.standoff(cameraDistance: 8)
        #expect(abs(b.origin.z - (8 - (8 - throwDistance))) < 1e-4)
        #expect(b.origin.x == 0 && b.origin.y == 2)
        // Whatever the ray meets near the focus depth is lit.
        #expect(FlashlightSearch.illumination(of: [0, 2, 0], by: b) == 1)
    }

    @Test func standoffIsClamped() {
        #expect(FlashlightSearch.standoff(cameraDistance: 0.5) == 1)
        #expect(FlashlightSearch.standoff(cameraDistance: 100) == 4)
    }

    @Test func searchFocusOnlyWhenLookingAroundRooms() {
        var s = SceneSnapshot()
        s.lighting = .gala
        s.focus = .overview
        #expect(FlashlightSearch.isSearchFocus(s))
        s.focus = .room(.archive)
        #expect(FlashlightSearch.isSearchFocus(s))
        s.focus = .evidence(EvidenceID(rawValue: "till-log"))
        #expect(!FlashlightSearch.isSearchFocus(s))
        s.focus = .room(.archive)
        s.lighting = .lineup
        #expect(!FlashlightSearch.isSearchFocus(s))
        s.lighting = .interrogation(SuspectID(rawValue: "vance"))
        s.focus = .suspect(SuspectID(rawValue: "vance"))
        #expect(!FlashlightSearch.isSearchFocus(s))
    }

    @Test func easingMovesTowardsTheTargetAndStaysUnit() {
        let d = FlashlightSearch.ease([1, 0, 0], towards: [0, 1, 0], dt: 1 / 60)
        #expect(abs(simd_length(d) - 1) < 1e-5)
        #expect(d.y > 0 && d.x > d.y)
    }
}

struct FlashlightExposureTests {
    let till = EvidenceID(rawValue: "till-log")
    let keys = EvidenceID(rawValue: "key-log")

    @Test func restingTheBeamRevealsAfterTheDwell() {
        var e = FlashlightExposure()
        var found: [EvidenceID] = []
        for _ in 0..<20 { found += e.step(dt: 0.02, light: [till: 1]) }   // 0.4 s
        #expect(found.isEmpty)
        for _ in 0..<5 { found += e.step(dt: 0.02, light: [till: 1]) }    // 0.5 s
        #expect(found == [till])
        #expect(e.revealed == [till])
    }

    @Test func aQuickSwipePastDoesNotReveal() {
        var e = FlashlightExposure()
        var found: [EvidenceID] = []
        for _ in 0..<10 {
            found += e.step(dt: 0.02, light: [till: 1])                   // 0.2 s lit
            found += e.step(dt: 0.4, light: [till: 0])                    // then away
        }
        #expect(found.isEmpty)
        #expect(e.progress(till) < 0.5)
    }

    @Test func theEdgeOfTheConeDoesNotCount() {
        var e = FlashlightExposure()
        let found = e.step(dt: 10, light: [till: FlashlightSearch.threshold / 2])
        #expect(found.isEmpty)
        #expect(e.progress(till) == 0)
    }

    @Test func revealedOnlyOnceAndSorted() {
        var e = FlashlightExposure()
        let first = e.step(dt: 1, light: [till: 1, keys: 1])
        #expect(first == [keys, till])
        #expect(e.step(dt: 1, light: [till: 1, keys: 1]).isEmpty)
    }

    @Test func markRevealedAndReset() {
        var e = FlashlightExposure()
        e.markRevealed(till)
        #expect(e.progress(till) == 1)
        #expect(e.step(dt: 1, light: [till: 1]).isEmpty)
        e.reset()
        #expect(e.revealed.isEmpty)
    }

    @Test func zeroTimeDoesNothing() {
        var e = FlashlightExposure()
        #expect(e.step(dt: 0, light: [till: 1]).isEmpty)
        #expect(e.progress(till) == 0)
    }

    @Test func flagDefaultsOnAndReadsTheLaunchArgument() {
        let defaults = UserDefaults(suiteName: "flashlight-tests-\(UUID().uuidString)")!
        #expect(FlashlightFeature.enabled(in: defaults))
        defaults.set(false, forKey: FlashlightFeature.launchKey)
        #expect(!FlashlightFeature.enabled(in: defaults))
    }
}

@MainActor struct FlashlightLightingTests {
    @Test func searchDarkeningTurnsTheLampsDown() {
        var s = SceneSnapshot()
        s.lighting = .gala
        s.focus = .overview
        let layout = SceneLayout(bounds: .init(center: .zero, size: .one), rooms: [:], suspects: [:], suspectRoom: [:],
                                 evidence: [:], evidenceRoom: [:], lensBox: .init(center: .zero, size: .one),
                                 displayCase: .init(center: .zero, size: .one))
        let normal = LightRig.levels(for: s, layout: layout)
        let dark = LightRig.searchDarkened(normal)
        for room in RoomID.allCases {
            #expect((dark.lamps[room] ?? 0) < (normal.lamps[room] ?? 0))
        }
        #expect(dark.moon < normal.moon)
        #expect(dark.hero < normal.hero)
    }
}
