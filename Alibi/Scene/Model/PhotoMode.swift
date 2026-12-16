// Scene/Model/PhotoMode.swift
// Pure state for the diorama photo mode: a free camera, lighting presets, figure poses, a focus band and
// the polaroid card's layout and caption. No renderer here; the stage reads these values.
import Foundation
import simd

// MARK: Free camera

/// A free orbit camera around a movable target, with a lens expressed in millimetres.
/// Clamped so the player cannot fly inside walls or lose the diorama.
struct PhotoCamera: Hashable, Sendable {
    var target: SIMD3<Float>
    var yaw: Float
    var pitch: Float
    var distance: Float
    /// Equivalent focal length on a full-frame body (24 mm sensor height).
    var focalLength: Float

    static let pitchRange: ClosedRange<Float> = ShotPlanner.radians(-8)...ShotPlanner.radians(78)
    static let distanceRange: ClosedRange<Float> = 1.2...40
    static let focalRange: ClosedRange<Float> = 18...105
    /// Radians of orbit per point of drag.
    static let orbitRate: Float = 0.006

    /// Vertical field of view for the lens.
    var fieldOfViewDegrees: Float { Self.fieldOfView(focalLength: focalLength) }

    static func fieldOfView(focalLength: Float) -> Float {
        2 * atan(24 / (2 * max(focalLength, 1))) * 180 / .pi
    }

    static func focalLength(fieldOfView degrees: Float) -> Float {
        24 / (2 * tan(ShotPlanner.radians(max(degrees, 1)) / 2))
    }

    init(target: SIMD3<Float>, yaw: Float, pitch: Float, distance: Float, focalLength: Float) {
        self.target = target
        self.yaw = yaw
        self.pitch = pitch
        self.distance = distance
        self.focalLength = focalLength
    }

    /// Starts from an authored shot, so photo mode opens on what the player was looking at.
    init(shot: CameraShot) {
        self.init(target: shot.target, yaw: shot.yaw, pitch: shot.pitch, distance: shot.distance,
                  focalLength: Self.focalLength(fieldOfView: shot.fieldOfViewDegrees))
        clampLens()
    }

    var shot: CameraShot {
        CameraShot(target: target, yaw: yaw, pitch: pitch, distance: distance, fieldOfViewDegrees: fieldOfViewDegrees)
    }

    var position: SIMD3<Float> { ShotPlanner.cameraPosition(shot) }

    /// One-finger drag: turn around the target. Dragging right swings the camera left around it.
    mutating func orbit(dx: Float, dy: Float) {
        yaw -= dx * Self.orbitRate
        yaw = Self.wrap(yaw)
        pitch = min(max(pitch + dy * Self.orbitRate, Self.pitchRange.lowerBound), Self.pitchRange.upperBound)
    }

    /// Slides the target in the camera's screen plane. `viewHeight` is in points; the move is scaled so the
    /// scene under the finger roughly follows it at the target's depth.
    mutating func pan(dx: Float, dy: Float, viewHeight: Float, bounds: SceneLayout.Box) {
        let rotation = ShotPlanner.orientation(yaw: yaw, pitch: pitch)
        let right = rotation.act([1, 0, 0])
        let up = rotation.act([0, 1, 0])
        let worldPerPoint = 2 * distance * tan(ShotPlanner.radians(fieldOfViewDegrees) / 2) / max(viewHeight, 1)
        target += (-dx * right + dy * up) * worldPerPoint
        clampTarget(to: bounds)
    }

    /// Pinch: `scale` > 1 moves in.
    mutating func dolly(scale: Float) {
        guard scale.isFinite, scale > 0 else { return }
        distance = min(max(distance / scale, Self.distanceRange.lowerBound), Self.distanceRange.upperBound)
    }

    /// Moves a shot framed for the whole view into the print's square: backs off so what filled the view
    /// fits the square, then slides the target so the old view centre lands on the square's centre.
    /// Sizes are in points, in the view's own coordinates.
    func reframed(viewWidth: Float, viewHeight: Float, squareMidX: Float, squareMidY: Float, squareSide: Float,
                  bounds: SceneLayout.Box) -> PhotoCamera {
        guard viewWidth > 1, viewHeight > 1, squareSide > 1 else { return self }
        var camera = self
        let fit = min(max(squareSide / min(viewWidth, viewHeight), 0.5), 1)
        camera.dolly(scale: fit)
        camera.pan(dx: squareMidX - viewWidth / 2, dy: squareMidY - viewHeight / 2,
                   viewHeight: viewHeight, bounds: bounds)
        return camera
    }

    mutating func setFocalLength(_ mm: Float) {
        focalLength = mm
        clampLens()
    }

    mutating func clampLens() {
        focalLength = min(max(focalLength, Self.focalRange.lowerBound), Self.focalRange.upperBound)
    }

    /// Keeps the target inside the diorama's bounds grown by a margin, so it can sit on the plinth edge.
    mutating func clampTarget(to bounds: SceneLayout.Box, margin: Float = 1.5) {
        let half = bounds.size / 2 + SIMD3(repeating: margin)
        let lo = bounds.center - half
        let hi = bounds.center + half
        target = simd_clamp(target, lo, hi)
    }

    static func wrap(_ angle: Float) -> Float {
        var a = angle
        while a > .pi { a -= 2 * .pi }
        while a < -.pi { a += 2 * .pi }
        return a
    }
}

// MARK: Lighting presets

/// A colour blended from two palette colours, so presets never need colour literals.
struct PhotoTint: Hashable, Sendable {
    var from: PaletteColor
    var to: PaletteColor
    var amount: Float

    init(_ color: PaletteColor) { self.init(color, color, 0) }
    init(_ from: PaletteColor, _ to: PaletteColor, _ amount: Float) {
        self.from = from
        self.to = to
        self.amount = amount
    }

    var rgb: SIMD3<Float> { simd_mix(Palette.rgb(from), Palette.rgb(to), SIMD3(repeating: min(max(amount, 0), 1))) }
}

/// What a preset does to the diorama's own lights. Factors scale each light's authored intensity.
struct PhotoLightLevels: Hashable, Sendable {
    var lamps: Float
    var lampTint: PhotoTint
    var lampGlow: Float               // opacity of the lamp globes
    var moon: Float
    var moonTint: PhotoTint
    /// Key light direction: elevation above the horizon and azimuth (0 comes from the front, +Z).
    var moonElevationDegrees: Float
    var moonAzimuthDegrees: Float
    var hero: Float
    var slitGlow: Bool
    /// A hand-held torch beam from the camera (the selection spot re-aimed). 0 is off.
    var torch: Float
    var ambientExponent: Float        // image-based fill, powers of two relative to the stage
    var skyTop: PhotoTint
    var skyBottom: PhotoTint
}

enum PhotoLightingPreset: String, CaseIterable, Hashable, Sendable, Identifiable {
    case gala, blackout, dawn

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gala: "Gala"
        case .blackout: "Blackout"
        case .dawn: "Dawn"
        }
    }

    var systemImage: String {
        switch self {
        case .gala: "sparkles"
        case .blackout: "flashlight.on.fill"
        case .dawn: "sunrise.fill"
        }
    }

    /// Short line for the card's caption.
    var captionPhrase: String {
        switch self {
        case .gala: "gala night"
        case .blackout: "the blackout"
        case .dawn: "first light"
        }
    }

    var levels: PhotoLightLevels {
        switch self {
        case .gala:
            PhotoLightLevels(lamps: 1.15, lampTint: PhotoTint(.lampWarm), lampGlow: 1, moon: 0.8,
                             moonTint: PhotoTint(.moon), moonElevationDegrees: 55, moonAzimuthDegrees: -25,
                             hero: 1, slitGlow: false, torch: 0, ambientExponent: 0,
                             skyTop: PhotoTint(.night), skyBottom: PhotoTint(.night, .slate, 0.6))
        case .blackout:
            PhotoLightLevels(lamps: 0, lampTint: PhotoTint(.lampWarm), lampGlow: 0.1, moon: 0.35,
                             moonTint: PhotoTint(.moon, .slateLight, 0.3), moonElevationDegrees: 40,
                             moonAzimuthDegrees: 35, hero: 0, slitGlow: true, torch: 1.3, ambientExponent: -1.5,
                             skyTop: PhotoTint(.night), skyBottom: PhotoTint(.night))
        case .dawn:
            PhotoLightLevels(lamps: 0.25, lampTint: PhotoTint(.lampWarm, .paper, 0.4), lampGlow: 0.4, moon: 1.6,
                             moonTint: PhotoTint(.lampWarm, .alarm, 0.35), moonElevationDegrees: 14,
                             moonAzimuthDegrees: -60, hero: 0.3, slitGlow: false, torch: 0, ambientExponent: 0.6,
                             skyTop: PhotoTint(.slateLight, .moon, 0.35), skyBottom: PhotoTint(.lampWarm, .alarm, 0.3))
        }
    }

    /// Unit vector the key light travels along (from the light into the scene).
    static func lightDirection(elevationDegrees: Float, azimuthDegrees: Float) -> SIMD3<Float> {
        let el = ShotPlanner.radians(elevationDegrees)
        let az = ShotPlanner.radians(azimuthDegrees)
        let toLight = SIMD3<Float>(sin(az) * cos(el), sin(el), cos(az) * cos(el))
        return -simd_normalize(toLight)
    }
}

// MARK: Poses

/// One acted pose per suspect, picked from the figures' mood tables.
struct PhotoPose: Hashable, Sendable {
    var mood: Mood = .calm
    var activity: Activity = .idle

    /// The poses offered in order. Each is a resting pose the stage already knows how to act.
    static let menu: [PhotoPose] = [
        PhotoPose(mood: .calm, activity: .idle),
        PhotoPose(mood: .calm, activity: .talking),
        PhotoPose(mood: .evasive, activity: .idle),
        PhotoPose(mood: .nervous, activity: .thinking),
        PhotoPose(mood: .caught, activity: .idle),
    ]

    var title: String {
        switch (mood, activity) {
        case (.calm, .talking): "Holding court"
        case (.calm, _): "Composed"
        case (.evasive, _): "Evasive"
        case (.nervous, _): "Nervous"
        case (.caught, _): "Caught"
        }
    }

    var systemImage: String {
        switch mood {
        case .calm: activity == .talking ? "bubble.left.fill" : "face.smiling"
        case .evasive: "eye.slash"
        case .nervous: "drop.fill"
        case .caught: "exclamationmark.triangle.fill"
        }
    }

    /// The next pose in the menu (wraps). An unknown pose starts the menu.
    var next: PhotoPose {
        guard let i = Self.menu.firstIndex(of: self) else { return Self.menu[0] }
        return Self.menu[(i + 1) % Self.menu.count]
    }

    /// The menu entry closest to what the scene is showing, so the photo opens on the live acting.
    static func nearest(to visual: SuspectVisual) -> PhotoPose {
        let exact = PhotoPose(mood: visual.mood, activity: visual.activity)
        if menu.contains(exact) { return exact }
        return menu.first { $0.mood == visual.mood } ?? menu[0]
    }
}

// MARK: Focus band (depth-of-field-style framing)

/// A horizontal band of sharp focus with a soft falloff above and below, like a tilt-shift lens.
/// Values are fractions of the frame height, 0 at the top.
struct FocusBand: Hashable, Sendable {
    var center: Float = 0.55
    var width: Float = 0.28
    /// 0 is off (everything sharp), 1 is the strongest blur.
    var strength: Float = 0.6

    static let maxBlurPoints: Float = 14
    /// Fraction of the frame over which blur ramps from none to full on each side.
    static let falloff: Float = 0.22

    var isOff: Bool { strength <= 0.001 }

    /// Blur amount at a vertical position, 0...1.
    func blur(atY y: Float) -> Float {
        guard !isOff else { return 0 }
        let half = max(width, 0) / 2
        let d = max(abs(y - center) - half, 0)
        let ramp = min(d / Self.falloff, 1)
        return ramp * ramp * (3 - 2 * ramp) * min(strength, 1)
    }

    /// Blur radius in points at a vertical position.
    func radius(atY y: Float) -> Float { blur(atY: y) * Self.maxBlurPoints }

    /// Mask stops for a vertical gradient: location (0 top) and opacity of the blurred layer.
    func maskStops(samples: Int = 9) -> [(location: Float, opacity: Float)] {
        let n = max(samples, 2)
        return (0..<n).map { i in
            let y = Float(i) / Float(n - 1)
            return (y, blur(atY: y))
        }
    }

    mutating func moveCenter(to y: Float) {
        center = min(max(y, 0.05), 0.95)
    }
}

// MARK: The polaroid card

/// Proportions of an instant-film print: a square window, thin borders, a deep chin for the caption.
struct PolaroidLayout: Hashable, Sendable {
    var cardWidth: Float
    var border: Float
    var chin: Float
    var photoSide: Float

    var cardHeight: Float { border + photoSide + chin }

    static let borderRatio: Float = 0.06
    static let chinRatio: Float = 0.30

    init(cardWidth: Float) {
        self.cardWidth = cardWidth
        border = cardWidth * Self.borderRatio
        photoSide = cardWidth - 2 * border
        chin = cardWidth * Self.chinRatio
    }

    /// The largest square centred in a region (any unit). Rounded down to whole units.
    static func squareCrop(x: Float, y: Float, width: Float, height: Float) -> (x: Float, y: Float, side: Float) {
        let side = max(min(width, height), 0).rounded(.down)
        return ((x + (width - side) / 2).rounded(.down), (y + (height - side) / 2).rounded(.down), side)
    }
}

/// The handwritten lines under the photo.
struct PolaroidCaption: Hashable, Sendable {
    var title: String
    var subtitle: String
    var stamp: String

    static func make(caseTitle: String?, preset: PhotoLightingPreset, poses: [SuspectID: PhotoPose],
                     names: [SuspectID: String], date: Date, calendar: Calendar = Calendar(identifier: .gregorian))
        -> PolaroidCaption {
        let trimmed = caseTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let place = "Pinecrest Observatory"
        let title = trimmed.isEmpty ? place : trimmed
        // Do not repeat the place when the title already names it.
        let phrase = preset.captionPhrase
        var subtitle = title.localizedCaseInsensitiveContains(place)
            ? phrase.prefix(1).uppercased() + phrase.dropFirst()
            : "\(place), \(phrase)"
        // Name the most dramatic pose in the shot, if any figure is acting.
        let ranked = poses.filter { $0.value.mood != .calm }
            .sorted { rank($0.value.mood) > rank($1.value.mood) || (rank($0.value.mood) == rank($1.value.mood) && $0.key.rawValue < $1.key.rawValue) }
        if let top = ranked.first {
            let name = names[top.key] ?? top.key.rawValue.capitalized
            subtitle += ". \(name), \(top.value.title.lowercased())"
        }
        return PolaroidCaption(title: title, subtitle: subtitle, stamp: stamp(date, calendar: calendar))
    }

    static func rank(_ mood: Mood) -> Int {
        switch mood {
        case .calm: 0
        case .evasive: 1
        case .nervous: 2
        case .caught: 3
        }
    }

    /// "16 DEC 2026", fixed English month names so the card reads like a date stamp.
    static func stamp(_ date: Date, calendar: Calendar) -> String {
        let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
        let c = calendar.dateComponents([.day, .month, .year], from: date)
        let month = months[max(min((c.month ?? 1) - 1, 11), 0)]
        return String(format: "%02d %@ %04d", c.day ?? 1, month, c.year ?? 2026)
    }
}

/// Everything the photo stage needs to draw one frame.
struct PhotoSetup: Hashable, Sendable {
    var camera: PhotoCamera
    var preset: PhotoLightingPreset = .gala
    var poses: [SuspectID: PhotoPose] = [:]
}
