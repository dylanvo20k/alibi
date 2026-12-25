// Scene/Model/Directors/FaceToFaceDirector.swift
// SF2 Face to Face staging: the visitor hops to the host's guest spot, the camera frames the trip, the
// caught beat waits for the visitor to arrive, and the visitor speaks one line before going home.
// Owned by INT. Pure (Foundation and simd); `SceneDirector` calls it after its own work.
import Foundation
import simd

/// Where a confrontation is in its little play.
enum FaceToFaceStage: String, Sendable, Hashable, CaseIterable {
    /// The visitor travels to the host's guest spot.
    case crossing
    /// Both stand together while the host answers.
    case facing
    /// The host's story gave way: the visitor says one line.
    case aside
    /// The visitor goes home.
    case returning
}

struct FaceToFaceSceneInput: Sendable, Hashable {
    /// The suspect being challenged and the suspect whose words are used, while a confrontation plays.
    var host: SuspectID?
    var visitor: SuspectID?
    var stage: FaceToFaceStage?
    /// Words of the visitor's aside streamed so far (drives the talk pulse).
    var asideWords = 0
}

enum FaceToFaceDirector {
    static func direct(_ input: SceneInput, layout: SceneLayout?, into snapshot: inout SceneSnapshot) {
        let staging = input.features.faceToFace
        guard input.phase == .investigation, !input.accusationOpen,
              let host = staging.host, let visitor = staging.visitor, let stage = staging.stage, host != visitor,
              snapshot.suspects[host] != nil, snapshot.suspects[visitor] != nil
        else { return }

        var guest = snapshot.suspects[visitor] ?? SuspectVisual()
        guest.isSelected = false
        guest.talkPulse = 0
        switch stage {
        case .crossing:
            guest.visiting = host
            guest.activity = .idle
        case .facing:
            guest.visiting = host
            guest.activity = .listening
        case .aside:
            guest.visiting = host
            guest.activity = staging.asideWords > 0 ? .talking : .thinking
            guest.talkPulse = staging.asideWords
        case .returning:
            guest.visiting = nil
            guest.activity = .idle
        }
        snapshot.suspects[visitor] = guest

        // The caught beat plays when the visitor is there to see it.
        if stage == .crossing, snapshot.suspects[host]?.mood == .caught { snapshot.suspects[host]?.mood = .nervous }
        // The two-shot while they stand together; the host's own close-up as the visitor leaves.
        if stage != .returning, input.examining == nil {
            snapshot.focus = .faceToFace(host: host, visitor: visitor)
        }

        if let layout, let hostWing = FaceToFaceStaging.wing(of: host, in: layout),
           let visitorWing = FaceToFaceStaging.wing(of: visitor, in: layout), hostWing != visitorWing {
            snapshot.wing = hostWing
        }
    }
}

/// The geometry of a visit: where the visitor stands and the route there. All points are in layout space
/// (the blueprint's world space): +Y up, the diorama's open front faces +Z.
enum FaceToFaceStaging {
    /// Gap from the edge of the host's bounds to the guest spot, so two figures stand shoulder to shoulder.
    static let guestGap: Float = 0.42
    /// The visitor's footprint (metres) when checking that a spot is clear.
    static let footprint: Float = 0.5
    /// Kept clear of the room's walls.
    static let wallMargin: Float = 0.22
    /// How far inside the room's open front a lip point sits.
    static let lipInset: Float = 0.25
    static let hopLift: Float = 0.32
    static let leapLift: Float = 0.6
    /// Bulges tried in turn for a leap between rooms; the first clear one is used.
    static let leapBulges: [Float] = [0.9, 1.4, 2.0]
    static let hopDuration: Float = 0.32
    static let samplesPerLeg = 48
    /// Fastest a figure moves through the air (metres a second), so a trip reads as a leap, not a blink.
    static let maxSpeed: Float = 14
    /// Peak of the eased speed over its average (smoothstep).
    static let peakEase: Float = 1.5
    /// The longest a leap may take before the stage cross-fades instead.
    static let maxLeapDuration: Float = 2.6
    /// The most a leap's control points rise above its ends. A leap of one storey never reaches it (its low end
    /// pushes 4.8 m), so those are unchanged; in a tall wing (decision D25) a leap of two storeys or more would
    /// otherwise shoot off its low end and take longer than the longest leap.
    static let leapPush: Float = 5

    // MARK: Lookups

    static func room(of suspect: SuspectID, in layout: SceneLayout) -> RoomID? {
        layout.suspectRoom[suspect]
    }

    static func wing(of suspect: SuspectID, in layout: SceneLayout) -> WingID? {
        guard let room = layout.suspectRoom[suspect] else { return nil }
        return layout.roomWing[room]
    }

    /// The floor point under a figure's resting bounds.
    static func feet(of suspect: SuspectID, in layout: SceneLayout) -> SIMD3<Float>? {
        guard let box = layout.suspects[suspect] else { return nil }
        return [box.center.x, box.center.y - box.size.y / 2, box.center.z]
    }

    // MARK: Guest spot

    /// The layout's guest spot when the builder gave one beside or behind the host, else the first clear
    /// candidate around the host. A given spot in front of the host would hide them from the camera, so it is
    /// used only when no candidate is clear.
    static func guestSpot(for host: SuspectID, in layout: SceneLayout) -> SIMD3<Float>? {
        let given = layout.guestSpot[host]
        if let given, let feet = feet(of: host, in: layout), given.z < feet.z + frontLimit { return given }
        return candidates(for: host, in: layout).first { isClear($0, for: host, in: layout) } ?? given
    }

    /// How far in front of the host's feet a guest spot may sit before it blocks the view of the host.
    static let frontLimit: Float = 0.5

    /// Candidate floor points around the host: beside them towards the room's centre, the other side, the
    /// same a little further back, then the front diagonals. Never straight in front: the visitor would hide
    /// the host from the camera.
    static func candidates(for host: SuspectID, in layout: SceneLayout) -> [SIMD3<Float>] {
        guard let feet = feet(of: host, in: layout), let box = layout.suspects[host] else { return [] }
        let roomCentre = layout.suspectRoom[host].flatMap { layout.rooms[$0]?.center.x } ?? feet.x
        let inward: Float = roomCentre >= feet.x ? 1 : -1
        let d = box.size.x / 2 + guestGap
        let offsets: [SIMD3<Float>] = [
            [inward * d, 0, 0.05], [-inward * d, 0, 0.05],
            [inward * d, 0, -0.3], [-inward * d, 0, -0.3],
            [inward * d * 0.85, 0, 0.45], [-inward * d * 0.85, 0, 0.45],
        ]
        return offsets.map { feet + $0 }
    }

    /// Inside the host's room (clear of the walls) and overlapping no other figure, evidence, container,
    /// the prize's home or the hiding place.
    static func isClear(_ spot: SIMD3<Float>, for host: SuspectID, in layout: SceneLayout) -> Bool {
        guard let roomID = layout.suspectRoom[host], let room = layout.rooms[roomID] else { return false }
        let half = room.size / 2 - SIMD3<Float>(repeating: wallMargin)
        let local = spot - room.center
        guard abs(local.x) <= half.x, abs(local.z) <= half.z,
              abs(spot.y - (room.center.y - room.size.y / 2)) < 0.05
        else { return false }
        let mine = visitorBox(at: spot)
        var obstacles = Array(layout.suspects.values)
        obstacles += Array(layout.evidence.values)
        obstacles += Array(layout.containers.values)
        obstacles += [layout.prizeHome, layout.hidingPlace]
        return !obstacles.contains { overlapsFootprint(mine, $0) }
    }

    /// A standing visitor's box at a floor point.
    static func visitorBox(at feet: SIMD3<Float>) -> SceneLayout.Box {
        .init(center: feet + [0, 0.8, 0], size: [footprint, 1.6, footprint])
    }

    /// Plan-view overlap of two boxes that also overlap in height.
    static func overlapsFootprint(_ a: SceneLayout.Box, _ b: SceneLayout.Box) -> Bool {
        (0..<3).allSatisfy { abs(a.center[$0] - b.center[$0]) < (a.size[$0] + b.size[$0]) / 2 }
    }

    // MARK: Route

    /// One movement of a trip: a cubic Bezier from `from` to `to`.
    struct Leg: Hashable, Sendable {
        var from: SIMD3<Float>
        var control1: SIMD3<Float>
        var control2: SIMD3<Float>
        var to: SIMD3<Float>
        var duration: Float

        func point(at s: Float) -> SIMD3<Float> {
            let t = min(max(s, 0), 1), u = 1 - t
            let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
            return a * from + b * control1 + c * control2 + d * to
        }

        /// The largest distance covered per unit of the curve's parameter (metres per whole leg).
        var peakRate: Float {
            let n = FaceToFaceStaging.samplesPerLeg
            var previous = from, peak: Float = 0
            for i in 1...n {
                let next = point(at: Float(i) / Float(n))
                peak = max(peak, simd_distance(previous, next) * Float(n))
                previous = next
            }
            return peak
        }

        /// A hop: up and over, landing where it aims.
        static func hop(_ from: SIMD3<Float>, _ to: SIMD3<Float>, lift: Float = FaceToFaceStaging.hopLift,
                        duration: Float = FaceToFaceStaging.hopDuration) -> Leg {
            let up = SIMD3<Float>(0, lift * 4 / 3, 0)
            return Leg(from: from, control1: from + (to - from) / 3 + up,
                       control2: from + (to - from) * 2 / 3 + up, to: to, duration: duration)
        }
    }

    struct Route: Hashable, Sendable {
        var legs: [Leg]
        var duration: Float { legs.reduce(0) { $0 + $1.duration } }

        /// Where the feet are `t` seconds into the trip, and the leg's travel direction.
        func sample(at t: Float) -> (feet: SIMD3<Float>, direction: SIMD3<Float>) {
            guard let last = legs.last else { return (.zero, .zero) }
            var remaining = max(t, 0)
            for leg in legs {
                if remaining <= leg.duration {
                    let s = leg.duration > 0 ? remaining / leg.duration : 1
                    return (leg.point(at: ease(s)), leg.to - leg.from)
                }
                remaining -= leg.duration
            }
            return (last.to, last.to - last.from)
        }

        /// Smooth start and stop within each leg.
        func ease(_ s: Float) -> Float { s * s * (3 - 2 * s) }

        var end: SIMD3<Float> { legs.last?.to ?? .zero }
    }

    /// The trip from `start` (in `startRoom`) to `end` (in `endRoom`), or nil when no clear route exists
    /// (the stage then cross-fades).
    static func route(from start: SIMD3<Float>, in startRoom: RoomID?, to end: SIMD3<Float>, in endRoom: RoomID?,
                      layout: SceneLayout, ignoring travellers: Set<SuspectID> = []) -> Route? {
        if simd_distance(start, end) < 0.01 { return Route(legs: []) }
        if startRoom == endRoom || startRoom == nil || endRoom == nil {
            let route = Route(legs: [.hop(start, end, duration: hopDuration * 1.5)])
            return isClear(route, rooms: [startRoom, endRoom].compactMap { $0 }, layout: layout,
                           ignoring: travellers) ? route : nil
        }
        guard let a = layout.rooms[startRoom!], let b = layout.rooms[endRoom!] else { return nil }
        let lipA = SIMD3<Float>(start.x, start.y, a.center.z + a.size.z / 2 - lipInset)
        let lipB = SIMD3<Float>(end.x, end.y, b.center.z + b.size.z / 2 - lipInset)
        let peak = max(lipA.y, lipB.y) + leapLift
        let length = simd_distance(lipA, lipB)
        let baseDuration = min(max(0.55 + length * 0.09, 0.55), 1.0)
        for bulge in leapBulges {
            let forward = SIMD3<Float>(0, 0, bulge)
            var leap = Leg(from: lipA,
                           control1: [lipA.x + (lipB.x - lipA.x) * 0.15, lipA.y + min((peak - lipA.y) * 4 / 3, leapPush), lipA.z]
                               + forward,
                           control2: [lipB.x - (lipB.x - lipA.x) * 0.15, lipB.y + min((peak - lipB.y) * 4 / 3, leapPush), lipB.z]
                               + forward,
                           to: lipB, duration: baseDuration)
            // A long leap (a wide building, another floor) slows down so the figure never blurs across.
            let needed = leap.peakRate * peakEase / maxSpeed
            guard needed <= maxLeapDuration else { continue }
            leap.duration = max(baseDuration, needed)
            let route = Route(legs: [.hop(start, lipA), leap, .hop(lipB, end)])
            if isClear(route, rooms: [startRoom!, endRoom!], layout: layout, ignoring: travellers) { return route }
        }
        return nil
    }

    /// How long the visitor's trip to the host's guest spot takes, or nil when there is no clear route.
    static func tripDuration(of visitor: SuspectID, to host: SuspectID, in layout: SceneLayout) -> Float? {
        guard let home = feet(of: visitor, in: layout), let spot = guestSpot(for: host, in: layout) else { return nil }
        return route(from: home, in: layout.suspectRoom[visitor], to: spot, in: layout.suspectRoom[host],
                     layout: layout, ignoring: [visitor])?.duration
    }

    /// The front plane of the building: the largest open-front z of any room.
    static func facadeZ(in layout: SceneLayout) -> Float {
        layout.rooms.values.map { $0.center.z + $0.size.z / 2 }.max() ?? (layout.bounds.center.z + layout.bounds.size.z / 2)
    }

    /// Every sample is inside one of `rooms` or in front of the façade, and never inside a figure's hit box
    /// (other than the travellers').
    static func isClear(_ route: Route, rooms: [RoomID], layout: SceneLayout,
                        ignoring travellers: Set<SuspectID> = []) -> Bool {
        let front = facadeZ(in: layout) + 0.02
        let boxes = rooms.compactMap { layout.rooms[$0] }
        let figures = layout.suspects.filter { !travellers.contains($0.key) }.map(\.value)
        for leg in route.legs {
            for i in 0...samplesPerLeg {
                let p = leg.point(at: Float(i) / Float(samplesPerLeg))
                let body = visitorBox(at: p)
                let inRoom = boxes.contains { contains($0, p, margin: 0.02) }
                guard inRoom || p.z > front else { return false }
                if figures.contains(where: { overlapsFootprint(shrunk(body), $0) }) { return false }
            }
        }
        return true
    }

    static func contains(_ box: SceneLayout.Box, _ p: SIMD3<Float>, margin: Float) -> Bool {
        (0..<3).allSatisfy { abs(p[$0] - box.center[$0]) <= box.size[$0] / 2 + margin }
    }

    /// The traveller's body is slimmer than its footprint allowance; a near miss is fine in the air.
    private static func shrunk(_ box: SceneLayout.Box) -> SceneLayout.Box {
        .init(center: box.center, size: [box.size.x * 0.6, box.size.y, box.size.z * 0.6])
    }

    /// Yaw (radians, about +Y, 0 faces +Z) that turns a figure at `from` to look at `to`.
    static func yaw(from: SIMD3<Float>, to: SIMD3<Float>) -> Float {
        let d = to - from
        return atan2(d.x, d.z)
    }
}
