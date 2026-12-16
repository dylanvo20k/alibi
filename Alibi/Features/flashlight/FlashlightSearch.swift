// Features/flashlight/FlashlightSearch.swift
// Flashlight search: the rooms go dark while the player searches, a beam follows the finger, and an
// evidence prop only shows its sparkle once the beam has rested on it. Pure: no renderer, no clock.
import Foundation
import simd

/// The feature switch. On by default; `-AlibiFeatureflashlight NO` turns it off.
enum FlashlightFeature {
    static let launchKey = "AlibiFeatureflashlight"

    static var isEnabled: Bool { enabled(in: .standard) }

    static func enabled(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: launchKey) == nil ? true : defaults.bool(forKey: launchKey)
    }
}

/// A spot beam in world space.
struct FlashlightBeam: Hashable, Sendable {
    var origin: SIMD3<Float>
    var direction: SIMD3<Float>                 // unit length
    var innerDegrees: Float = FlashlightSearch.innerDegrees
    var outerDegrees: Float = FlashlightSearch.outerDegrees
    var range: Float
}

enum FlashlightSearch {
    // Tuning.
    static let innerDegrees: Float = 8
    static let outerDegrees: Float = 17
    /// Seconds of full light on a prop before it gives itself away.
    static let dwell: Float = 0.45
    /// Exposure drains this fast (per second) while the beam is elsewhere, so a quick swipe past is not enough.
    static let decay: Float = 1.5
    /// Below this the prop is at the ragged edge of the cone and does not count.
    static let threshold: Float = 0.2
    /// Light levels while searching: the room lamps, the hero light and the moon fill.
    static let lampDim: Float = 0.16
    static let heroDim: Float = 0.25
    static let moonDim: Float = 0.45

    /// True when the camera is looking around rooms (not at a suspect, an item or the lineup).
    static func isSearchFocus(_ snapshot: SceneSnapshot) -> Bool {
        guard snapshot.lighting == .gala, snapshot.presented == nil else { return false }
        switch snapshot.focus {
        case .overview, .room: return true
        default: return false
        }
    }

    /// How far in front of the focus depth the lamp sits. Wider shots get a longer throw, so the pool
    /// of light stays about the same size on screen.
    static func standoff(cameraDistance: Float) -> Float {
        min(max(cameraDistance * 0.45, 1.0), 4.0)
    }

    /// The beam for a view ray: the lamp sits on the ray itself, `standoff` short of the focus depth,
    /// so the pool of light lands right under the finger whatever geometry the ray meets.
    static func beam(rayOrigin: SIMD3<Float>, rayDirection: SIMD3<Float>, cameraDistance: Float) -> FlashlightBeam {
        let direction = simd_normalize(rayDirection)
        let throwDistance = standoff(cameraDistance: cameraDistance)
        let along = max(cameraDistance - throwDistance, 0.3)
        return FlashlightBeam(origin: rayOrigin + direction * along, direction: direction,
                              range: throwDistance * 2 + 2)
    }

    /// 0 outside the cone or out of range, 1 inside the inner cone, a smooth ramp between.
    static func illumination(of point: SIMD3<Float>, by beam: FlashlightBeam) -> Float {
        let offset = point - beam.origin
        let distance = simd_length(offset)
        guard distance <= beam.range else { return 0 }
        guard distance > 0.0001 else { return 1 }
        let cosAngle = simd_dot(offset / distance, simd_normalize(beam.direction))
        let angle = acos(min(max(cosAngle, -1), 1)) * 180 / .pi
        guard angle < beam.outerDegrees else { return 0 }
        guard angle > beam.innerDegrees else { return 1 }
        let t = (beam.outerDegrees - angle) / max(beam.outerDegrees - beam.innerDegrees, 0.001)
        return t * t * (3 - 2 * t)
    }

    /// Smoothly turns one direction towards another (per-frame easing for the beam).
    static func ease(_ current: SIMD3<Float>, towards target: SIMD3<Float>, dt: Float, rate: Float = 14) -> SIMD3<Float> {
        let k = 1 - exp(-rate * max(dt, 0))
        let mixed = simd_mix(current, target, SIMD3(repeating: k))
        return simd_length(mixed) > 0.0001 ? simd_normalize(mixed) : target
    }
}

/// Which hidden props the player has lit long enough to find. Revealed stays revealed for the game.
struct FlashlightExposure: Sendable, Equatable {
    private(set) var exposure: [EvidenceID: Float] = [:]
    private(set) var revealed: Set<EvidenceID> = []

    /// Advances by `dt` seconds with the current light on each hidden prop. Returns the props found this step,
    /// sorted for a stable order.
    mutating func step(dt: Float, light: [EvidenceID: Float]) -> [EvidenceID] {
        guard dt > 0 else { return [] }
        var found: [EvidenceID] = []
        for (id, level) in light where !revealed.contains(id) {
            var value = exposure[id] ?? 0
            if level >= FlashlightSearch.threshold {
                value += dt * level / FlashlightSearch.dwell
            } else {
                value -= dt * FlashlightSearch.decay
            }
            value = max(value, 0)
            if value >= 1 {
                revealed.insert(id)
                exposure[id] = nil
                found.append(id)
            } else {
                exposure[id] = value
            }
        }
        return found.sorted { $0.rawValue < $1.rawValue }
    }

    /// Found some other way (examined from the list, taken): no sparkle needed, just stop hiding it.
    mutating func markRevealed(_ id: EvidenceID) {
        revealed.insert(id)
        exposure[id] = nil
    }

    func progress(_ id: EvidenceID) -> Float { revealed.contains(id) ? 1 : (exposure[id] ?? 0) }

    mutating func reset() {
        exposure = [:]
        revealed = []
    }
}
