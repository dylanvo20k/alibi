import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct PhotoModeTests {
    static let bounds = SceneLayout.Box(center: [0, 3, 0], size: [12, 6, 5])

    static func camera() -> PhotoCamera {
        PhotoCamera(target: [0, 2, 0], yaw: 0, pitch: ShotPlanner.radians(15), distance: 12, focalLength: 35)
    }

    // MARK: Camera

    @Test func lensRoundTripsThroughFieldOfView() {
        for mm: Float in [18, 24, 35, 50, 85, 105] {
            let fov = PhotoCamera.fieldOfView(focalLength: mm)
            #expect(abs(PhotoCamera.focalLength(fieldOfView: fov) - mm) < 0.01)
        }
        // A 50 mm lens on a full-frame body is about 27 degrees vertically.
        #expect(abs(PhotoCamera.fieldOfView(focalLength: 50) - 26.99) < 0.1)
    }

    @Test func longerLensNarrowsTheView() {
        #expect(PhotoCamera.fieldOfView(focalLength: 85) < PhotoCamera.fieldOfView(focalLength: 24))
    }

    @Test func startsFromAnAuthoredShot() {
        let shot = CameraShot(target: [1, 2, 3], yaw: 0.3, pitch: 0.2, distance: 9, fieldOfViewDegrees: 40)
        let camera = PhotoCamera(shot: shot)
        #expect(camera.shot.target == shot.target)
        #expect(camera.shot.yaw == shot.yaw)
        #expect(abs(camera.shot.fieldOfViewDegrees - 40) < 0.01)
    }

    @Test func authoredShotWithExtremeFieldOfViewIsClampedToTheLensRange() {
        let wide = PhotoCamera(shot: CameraShot(target: .zero, yaw: 0, pitch: 0, distance: 5, fieldOfViewDegrees: 120))
        #expect(wide.focalLength == PhotoCamera.focalRange.lowerBound)
    }

    @Test func orbitClampsPitchAndWrapsYaw() {
        var c = Self.camera()
        c.orbit(dx: 0, dy: 100_000)
        #expect(c.pitch == PhotoCamera.pitchRange.upperBound)
        c.orbit(dx: 0, dy: -100_000)
        #expect(c.pitch == PhotoCamera.pitchRange.lowerBound)
        c.orbit(dx: 5_000, dy: 0)
        #expect(c.yaw >= -.pi && c.yaw <= .pi)
    }

    @Test func orbitKeepsTheTargetAndDistance() {
        var c = Self.camera()
        c.orbit(dx: 120, dy: -40)
        #expect(c.target == Self.camera().target)
        #expect(abs(simd_distance(c.position, c.target) - c.distance) < 1e-3)
    }

    @Test func dollyClampsDistance() {
        var c = Self.camera()
        c.dolly(scale: 1000)
        #expect(c.distance == PhotoCamera.distanceRange.lowerBound)
        c.dolly(scale: 0.0001)
        #expect(c.distance == PhotoCamera.distanceRange.upperBound)
        let before = c
        c.dolly(scale: 0)
        c.dolly(scale: .nan)
        #expect(c == before)
    }

    @Test func panMovesTheTargetInTheScreenPlaneAndStaysNearTheDiorama() {
        var c = Self.camera()
        c.yaw = 0
        c.pitch = 0
        c.pan(dx: -100, dy: 0, viewHeight: 800, bounds: Self.bounds)
        // Dragging left moves the view right: the target slides towards +X, with no depth change.
        #expect(c.target.x > 0)
        #expect(abs(c.target.z) < 1e-4)
        c.pan(dx: -1_000_000, dy: 1_000_000, viewHeight: 800, bounds: Self.bounds)
        #expect(c.target.x <= Self.bounds.center.x + Self.bounds.size.x / 2 + 1.5 + 1e-4)
        #expect(c.target.y <= Self.bounds.center.y + Self.bounds.size.y / 2 + 1.5 + 1e-4)
    }

    @Test func reframingMovesTheShotIntoAHighSmallSquare() {
        var c = Self.camera()
        c.pitch = 0
        // A 400 x 800 view whose print square (300 pt) sits high, centred 150 pt above the middle.
        let r = c.reframed(viewWidth: 400, viewHeight: 800, squareMidX: 200, squareMidY: 250, squareSide: 300,
                           bounds: Self.bounds)
        #expect(r.distance > c.distance)
        // The target drops, so the diorama rises on screen into the square.
        #expect(r.target.y < c.target.y)
        #expect(abs(r.target.x - c.target.x) < 1e-4)
        #expect(r.yaw == c.yaw && r.pitch == c.pitch && r.focalLength == c.focalLength)
    }

    @Test func reframingACentredFullSquareChangesNothing() {
        let c = Self.camera()
        let r = c.reframed(viewWidth: 400, viewHeight: 400, squareMidX: 200, squareMidY: 200, squareSide: 400,
                           bounds: Self.bounds)
        #expect(r == c)
        #expect(c.reframed(viewWidth: 0, viewHeight: 0, squareMidX: 0, squareMidY: 0, squareSide: 0,
                           bounds: Self.bounds) == c)
    }

    // MARK: Presets

    @Test func everyPresetHasDistinctLook() {
        let levels = PhotoLightingPreset.allCases.map(\.levels)
        #expect(Set(levels).count == PhotoLightingPreset.allCases.count)
    }

    @Test func blackoutKillsTheLampsAndLightsATorch() {
        let l = PhotoLightingPreset.blackout.levels
        #expect(l.lamps == 0)
        #expect(l.torch > 0)
        #expect(l.slitGlow)
        #expect(PhotoLightingPreset.gala.levels.torch == 0)
    }

    @Test func dawnIsALowWarmKeyLight() {
        let dawn = PhotoLightingPreset.dawn.levels
        let gala = PhotoLightingPreset.gala.levels
        #expect(dawn.moonElevationDegrees < gala.moonElevationDegrees)
        let tint = dawn.moonTint.rgb
        #expect(tint.x > tint.z)   // warmer than it is blue
    }

    @Test func lightDirectionPointsDownFromAbove() {
        let d = PhotoLightingPreset.lightDirection(elevationDegrees: 30, azimuthDegrees: 0)
        #expect(abs(simd_length(d) - 1) < 1e-4)
        #expect(d.y < 0)
        #expect(d.z < 0)       // light from the front travels into the diorama (-Z)
    }

    @Test func tintBlendsPaletteColours() {
        let t = PhotoTint(.night, .paper, 0.5)
        let expected = (Palette.rgb(.night) + Palette.rgb(.paper)) / 2
        #expect(simd_distance(t.rgb, expected) < 1e-5)
        #expect(PhotoTint(.brass).rgb == Palette.rgb(.brass))
        #expect(PhotoTint(.night, .paper, 4).rgb == Palette.rgb(.paper))
    }

    // MARK: Poses

    @Test func poseMenuCyclesThroughEveryMood() {
        var pose = PhotoPose.menu[0]
        var seen: Set<Mood> = []
        for _ in PhotoPose.menu.indices {
            seen.insert(pose.mood)
            pose = pose.next
        }
        #expect(seen == Set(Mood.allCases))
        #expect(pose == PhotoPose.menu[0])
    }

    @Test func poseMenuEntriesHaveDistinctTitles() {
        #expect(Set(PhotoPose.menu.map(\.title)).count == PhotoPose.menu.count)
    }

    @Test func nearestPoseFollowsTheLiveMood() {
        var visual = SuspectVisual()
        visual.mood = .nervous
        visual.activity = .listening
        #expect(PhotoPose.nearest(to: visual).mood == .nervous)
        visual.mood = .calm
        visual.activity = .talking
        #expect(PhotoPose.nearest(to: visual) == PhotoPose(mood: .calm, activity: .talking))
    }

    @Test func eachMenuPoseIsARealRestingPose() {
        let suspect = SuspectID(rawValue: "vance")
        let calm = FigurePose.resting(mood: .calm, activity: .idle, suspect: suspect, subdued: false)
        for pose in PhotoPose.menu.dropFirst() {
            let p = FigurePose.resting(mood: pose.mood, activity: pose.activity, suspect: suspect, subdued: false)
            #expect(p != calm, "\(pose.title) looks the same as composed")
        }
    }

    // MARK: Focus band

    @Test func focusBandIsSharpInsideAndBlurredFarAway() {
        let band = FocusBand(center: 0.5, width: 0.2, strength: 1)
        #expect(band.blur(atY: 0.5) == 0)
        #expect(band.blur(atY: 0.59) == 0)
        #expect(band.blur(atY: 0) == 1)
        #expect(band.blur(atY: 1) == 1)
        #expect(band.blur(atY: 0.7) > 0 && band.blur(atY: 0.7) < 1)
    }

    @Test func focusBlurRisesMonotonicallyAwayFromTheBand() {
        let band = FocusBand(center: 0.4, width: 0.1, strength: 0.8)
        var last: Float = 0
        for i in 0...60 {
            let y = 0.45 + Float(i) / 60 * 0.55
            let b = band.blur(atY: y)
            #expect(b >= last - 1e-6)
            last = b
        }
        #expect(abs(last - 0.8) < 1e-5)
    }

    @Test func zeroStrengthTurnsTheBandOff() {
        let band = FocusBand(center: 0.5, width: 0.1, strength: 0)
        #expect(band.isOff)
        #expect(band.maskStops().allSatisfy { $0.opacity == 0 })
    }

    @Test func maskStopsCoverTheFrame() {
        let stops = FocusBand().maskStops(samples: 5)
        #expect(stops.count == 5)
        #expect(stops.first?.location == 0)
        #expect(stops.last?.location == 1)
    }

    @Test func focusCentreStaysInFrame() {
        var band = FocusBand()
        band.moveCenter(to: -3)
        #expect(band.center == 0.05)
        band.moveCenter(to: 3)
        #expect(band.center == 0.95)
    }

    // MARK: Polaroid

    @Test func polaroidHasASquareWindowAndADeepChin() {
        let l = PolaroidLayout(cardWidth: 340)
        #expect(abs(l.photoSide + 2 * l.border - l.cardWidth) < 1e-4)
        #expect(l.chin > 3 * l.border)
        #expect(l.cardHeight > l.cardWidth)
    }

    @Test func squareCropIsCentredInTheRegion() {
        let tall = PolaroidLayout.squareCrop(x: 0, y: 100, width: 400, height: 600)
        #expect(tall.side == 400)
        #expect(tall.x == 0)
        #expect(tall.y == 200)
        let wide = PolaroidLayout.squareCrop(x: 10, y: 0, width: 900, height: 300)
        #expect(wide.side == 300)
        #expect(wide.x == 310)
        let empty = PolaroidLayout.squareCrop(x: 0, y: 0, width: -5, height: 10)
        #expect(empty.side == 0)
    }

    @Test func captionNamesTheCaseAndTheMostDramaticPose() {
        let date = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 6).date!
        let caption = PolaroidCaption.make(
            caseTitle: "The Halley Lens", preset: .blackout,
            poses: [SuspectID(rawValue: "vance"): PhotoPose(mood: .nervous, activity: .thinking),
                    SuspectID(rawValue: "park"): PhotoPose(mood: .caught),
                    SuspectID(rawValue: "bell"): PhotoPose()],
            names: [SuspectID(rawValue: "park"): "Theo Park"], date: date)
        #expect(caption.title == "The Halley Lens")
        #expect(caption.subtitle.contains("the blackout"))
        #expect(caption.subtitle.contains("Theo Park, caught"))
        #expect(caption.stamp == "06 DEC 2026")
    }

    @Test func captionFallsBackWithoutATitleOrActing() {
        let caption = PolaroidCaption.make(caseTitle: "  ", preset: .dawn, poses: [:], names: [:], date: Date())
        #expect(caption.title == "Pinecrest Observatory")
        #expect(caption.subtitle == "First light")
    }

    @Test func captionNamesThePlaceWhenTheTitleDoesNot() {
        let caption = PolaroidCaption.make(caseTitle: "The Halley Lens", preset: .gala, poses: [:], names: [:],
                                           date: Date())
        #expect(caption.subtitle == "Pinecrest Observatory, gala night")
    }
}
