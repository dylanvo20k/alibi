// Scene/Model/ShotPlanner.swift
import Foundation
import simd

/// Authored camera shots: focus + layout + view aspect + covered edges -> `CameraShot`.
/// Pure. Conventions: +Y up, the diorama's open front faces +Z, `yaw == 0` looks along -Z,
/// positive pitch looks down, field of view is vertical, NDC is -1...1 with y up.
struct ShotPlanner: Sendable {
    /// `covered` is the fraction of the view hidden at each edge (sheet, reserved regions).
    struct Covered: Hashable, Sendable {
        var top: Float = 0, bottom: Float = 0, leading: Float = 0, trailing: Float = 0
    }

    /// At least this fraction of each axis stays visible whatever `covered` says.
    static let minimumVisible: Float = 0.15
    /// Fraction of the visible half extent kept free around the framed boxes.
    static let defaultMargin: Float = 0.08

    /// Keeps the line of sight this far under a room's ceiling where it crosses the room's open front.
    static let ceilingMargin: Float = 0.12

    /// `wing` is the active wing (nil: the layout's first). Shots of things inside a room never look through
    /// the floor above: the pitch drops until the line of sight passes under the ceiling at the open front.
    static func shot(for focus: CameraFocus, layout: SceneLayout, aspect: Float,
                     covered: Covered, wing: WingID? = nil) -> CameraShot {
        // A two-wing diorama: the title and case select show its first wing alone; the overview keeps a short
        // stand-in for the other wing beside the active one (decision D37).
        let wing = showsOneWingAlone(focus, layout: layout) ? layout.wings.first : wing
        if case .overview = focus, let standIn = standIn(beside: wing, layout: layout) {
            return overview(with: standIn, layout: layout, aspect: aspect, covered: covered, wing: wing)
        }
        let (boxes, yaw, pitch, fov) = composition(for: focus, layout: layout, wing: wing)
        var degrees = pitch
        var shot = frame(boxes, yaw: radians(yaw), pitch: radians(degrees), fov: fov, aspect: aspect, covered: covered)
        if let room = room(of: focus, layout: layout), let box = layout.rooms[room] {
            // A close-up of a prop also keeps the camera itself under the ceiling: framed into a small uncovered
            // area it pulls back far, and the floor slab above would hide the prop (QA-8).
            let isEvidence = if case .evidence = focus { true } else { false }
            let ceiling = box.center.y + box.size.y / 2 - ceilingMargin
            while degrees > 0, !clearsCeiling(shot, room: box) || (isEvidence && cameraPosition(shot).y > ceiling) {
                degrees = max(degrees - 2, 0)
                shot = frame(boxes, yaw: radians(yaw), pitch: radians(degrees), fov: fov, aspect: aspect, covered: covered)
            }
        }
        return shot
    }

    /// The room a focus looks into, when it looks into one.
    static func room(of focus: CameraFocus, layout: SceneLayout) -> RoomID? {
        switch focus {
        case .room(let r): return r
        case .suspect(let s): return layout.suspectRoom[s]
        case .evidence(let e): return layout.evidenceRoom[e]
        case .container(let c): return layout.containerRoom[c]
        case .reveal(.prizeFound): return layout.hidingRoom
        default: return nil
        }
    }

    /// True when the camera sees its target under the room's ceiling: inside the room the camera is below the
    /// ceiling; in front of it, the line of sight crosses the open front below the ceiling.
    static func clearsCeiling(_ shot: CameraShot, room: SceneLayout.Box) -> Bool {
        let ceiling = room.center.y + room.size.y / 2 - ceilingMargin
        let front = room.center.z + room.size.z / 2
        let camera = cameraPosition(shot)
        if camera.y <= ceiling { return true }
        guard camera.z > front, camera.z - shot.target.z > 1e-4 else { return false }
        let t = (front - shot.target.z) / (camera.z - shot.target.z)
        return shot.target.y + (camera.y - shot.target.y) * t <= ceiling
    }

    // MARK: Wings (PLAN-GAME 4.5)

    /// The wing a focus belongs to, when it names something in one.
    static func wing(of focus: CameraFocus, layout: SceneLayout, accused: SuspectID? = nil) -> WingID? {
        let room: RoomID? = switch focus {
        case .reveal(.accused): accused.flatMap { layout.suspectRoom[$0] }
        case .reveal(.hidingPlace), .reveal(.prizeFound): layout.hidingRoom
        case .reveal(.restored): layout.prizeRoom
        case .faceToFace(let host, _): layout.suspectRoom[host]
        default: self.room(of: focus, layout: layout)
        }
        return room.flatMap { layout.roomWing[$0] }
    }

    /// The one active wing: the wing of the focused thing, else the snapshot's, else the layout's first. On the
    /// title and on case select it is always the first (decision D37).
    static func activeWing(for snapshot: SceneSnapshot, layout: SceneLayout) -> WingID? {
        if showsOneWingAlone(snapshot.focus, layout: layout) { return layout.wings.first }
        if let w = wing(of: snapshot.focus, layout: layout, accused: snapshot.accused) { return w }
        if let w = snapshot.wing, layout.wings.contains(w) { return w }
        return layout.wings.first
    }

    /// What wide shots frame: the whole model with one wing, the active wing with two.
    static func wideBox(_ layout: SceneLayout, wing: WingID?) -> SceneLayout.Box {
        guard layout.wings.count > 1, let w = wing ?? layout.wings.first, let box = layout.wingBounds[w] else {
            return layout.bounds
        }
        return box
    }

    // MARK: Wide shots of two wings (decision D37)

    /// True for the wide shots that draw a two-wing diorama's first wing alone, whole and centred like a
    /// one-wing case: the title and case select. The other wing's stand-in is not drawn there.
    static func showsOneWingAlone(_ focus: CameraFocus, layout: SceneLayout) -> Bool {
        guard layout.wings.count > 1 else { return false }
        switch focus {
        case .title, .cabinet: return true
        default: return false
        }
    }

    /// The node an envelope gives each wing of a two-wing diorama to stand on: a plinth of its own under the
    /// wing and the piece that joins it to the other. The stage shows the active wing's and never the long
    /// plinth under both, so no wide shot shows a plinth running on under a wing that is not drawn.
    static func wingPlinthName(_ wing: WingID) -> String { "plinth.wing.\(wing.rawValue)" }
    /// Nodes whose names start with this are drawn only while a wing stands alone (what ends the joining piece).
    static let aloneNamePrefix = "alone."

    /// What stands when the first wing of a two-wing diorama stands alone: the wing, the piece that joins it to
    /// the other (up to where the other begins), and its own plinth. Nil with one wing.
    static func aloneBox(_ layout: SceneLayout) -> SceneLayout.Box? {
        guard layout.wings.count > 1, let first = layout.wings.first, let wing = layout.wingBounds[first],
              let other = layout.wings.dropFirst().compactMap({ layout.wingBounds[$0] }).first else { return nil }
        let all = (lo: layout.bounds.center - layout.bounds.size / 2, hi: layout.bounds.center + layout.bounds.size / 2)
        var lo = wing.center - wing.size / 2, hi = wing.center + wing.size / 2
        // The plinth's foot stands out beyond the wing by as much as the whole plinth does at its outer end.
        if other.center.x > wing.center.x {
            let foot = max(lo.x - all.lo.x, 0)
            lo.x -= foot
            hi.x = other.center.x - other.size.x / 2 + foot
        } else {
            let foot = max(all.hi.x - hi.x, 0)
            hi.x += foot
            lo.x = other.center.x + other.size.x / 2 - foot
        }
        // Down to the plinth's base, and as deep as the plinth.
        lo.y = min(lo.y, all.lo.y)
        lo.z = min(lo.z, all.lo.z)
        hi.z = max(hi.z, all.hi.z)
        return .init(center: (lo + hi) / 2, size: hi - lo)
    }

    /// The most of the other wing an overview shows beside the active one: this many metres of its near end.
    /// An envelope's proxy is this long.
    static let standInLength: Float = 1.1
    /// The share of the stand-in's length over which it fades into the night, at its far end. The near half is
    /// drawn in full: that is where an envelope puts the stand-in's lit window, because a lamp is far brighter
    /// than a wall and would still shine where the wall round it had faded.
    static let standInFade: Float = 0.5
    /// The active wing keeps at least this share of the size it has when framed on its own.
    static let standInWingScale: Float = 0.9
    /// Margin kept at the active wing's outer side when a stand-in shares the shot (fraction of the visible
    /// half width; a wing framed on its own keeps `defaultMargin`).
    static let standInOuterMargin: Float = 0.03
    /// The room a stand-in has, as a share of the active wing's width: what the wing frees beside itself, in a
    /// view that its width fills, by standing at `standInWingScale` of its size against its outer margin. The
    /// gap between the wings comes out of it first.
    static let standInRoom: Float = 0.185

    /// How much of the other wing fits beside an active wing `width` metres wide, `gap` metres away: short on
    /// purpose, because the stand-in has to lie inside the uncovered part of the view without the active wing
    /// giving up more than a tenth of its size. Beside a narrow wing little more than the joining piece fits.
    static func standInLength(beside width: Float, gap: Float) -> Float {
        min(max(width * standInRoom - max(gap, 0), 0), standInLength)
    }

    /// The other wing's stand-in in an overview: which wing it stands for, the part of it that is drawn, and
    /// the box a tap on it must hit (the drawn part and the gap between the wings).
    struct StandIn: Hashable, Sendable {
        var wing: WingID
        /// The drawn part: the near end of the wing's box, `standInLength(beside:gap:)` long.
        var box: SceneLayout.Box
        /// The drawn part with the piece that joins the wings.
        var tapBox: SceneLayout.Box
        /// True when it stands to the right of the active wing (towards +x).
        var isTrailing: Bool
        /// World x where the fade begins and where it ends (the drawn part's far end).
        var fadeFrom: Float
        var fadeTo: Float
    }

    /// The stand-in drawn beside `active` (nil: the layout's first wing), or nil with one wing.
    static func standIn(beside active: WingID?, layout: SceneLayout) -> StandIn? {
        guard layout.wings.count > 1, let active = active ?? layout.wings.first, let own = layout.wingBounds[active],
              let other = layout.wings.first(where: { $0 != active }), let far = layout.wingBounds[other] else { return nil }
        let trailing = far.center.x > own.center.x
        let near = trailing ? far.center.x - far.size.x / 2 : far.center.x + far.size.x / 2
        let ownEdge = trailing ? own.center.x + own.size.x / 2 : own.center.x - own.size.x / 2
        let length = min(standInLength(beside: own.size.x, gap: abs(near - ownEdge)), far.size.x)
        let end = trailing ? near + length : near - length
        func slab(_ a: Float, _ b: Float) -> SceneLayout.Box {
            .init(center: [(a + b) / 2, far.center.y, far.center.z], size: [abs(b - a), far.size.y, far.size.z])
        }
        let fade = length * standInFade
        return StandIn(wing: other, box: slab(near, end), tapBox: slab(ownEdge, end), isTrailing: trailing,
                       fadeFrom: trailing ? end - fade : end + fade, fadeTo: end)
    }

    /// The overview of a two-wing diorama: the active wing as it is framed on its own, moved back by no more
    /// than `standInWingScale` allows and aside until the stand-in's drawn part lies inside the uncovered part
    /// of the view, so nothing of it is under the Duo's status area and its faded end, not the screen's edge,
    /// is where it stops. Where the active wing's own framing already has room for it, nothing moves.
    static func overview(with standIn: StandIn, layout: SceneLayout, aspect: Float, covered: Covered,
                         wing: WingID?) -> CameraShot {
        let (boxes, yaw, pitch, fov) = composition(for: .overview, layout: layout, wing: wing)
        let own = frame(boxes, yaw: radians(yaw), pitch: radians(pitch), fov: fov, aspect: aspect, covered: covered)
        let aspect = max(aspect, 0.05)
        let rect = visibleRect(covered)
        let half = (rect.max.x - rect.min.x) / 2
        let rotation = orientation(yaw: own.yaw, pitch: own.pitch)
        let right = rotation.act([1, 0, 0])
        let tanH = tan(radians(fov) / 2) * aspect
        let wingCorners = boxes.flatMap(corners), standInCorners = corners(standIn.box)
        let centre = union(boxes).center
        // Sliding the camera `s` to the right moves a point at depth `z` by -s / (z tanH) on screen. `fits`
        // gives the range of `s` that keeps the wing inside its outer margin and everything inside the
        // uncovered part of the view, when there is one.
        func slide(at distance: Float) -> (shot: CameraShot, range: ClosedRange<Float>?) {
            let shot = CameraShot(target: own.target + (centre - own.target) * (1 - distance / own.distance),
                                  yaw: own.yaw, pitch: own.pitch, distance: distance, fieldOfViewDegrees: fov)
            let camera = cameraPosition(shot)
            func span(_ point: SIMD3<Float>) -> (x: Float, reach: Float)? {
                let local = rotation.inverse.act(point - camera)
                guard local.z < -0.001 else { return nil }
                return (local.x, -local.z * tanH)
            }
            var low = -Float.infinity, high = Float.infinity
            for (points, isWing) in [(wingCorners, true), (standInCorners, false)] {
                for point in points {
                    guard let p = span(point) else { return (shot, nil) }
                    if standIn.isTrailing {
                        low = max(low, p.x - rect.max.x * p.reach)
                        if isWing { high = min(high, p.x - (rect.min.x + half * standInOuterMargin) * p.reach) }
                    } else {
                        high = min(high, p.x - rect.min.x * p.reach)
                        if isWing { low = max(low, p.x - (rect.max.x - half * standInOuterMargin) * p.reach) }
                    }
                }
            }
            return (shot, low <= high ? low...high : nil)
        }
        func moved(_ shot: CameraShot, by s: Float) -> CameraShot {
            var out = shot
            out.target += right * s
            return out
        }
        // The farthest the camera may stand: the nearest corner of the wing, which is where it is drawn largest,
        // still at `standInWingScale` of its size.
        let eye = cameraPosition(own)
        let forward = rotation.act([0, 0, -1])
        let nearest = max(wingCorners.map { simd_dot($0 - eye, forward) }.min() ?? own.distance, 0.1)
        let farthest = own.distance + nearest * (1 / standInWingScale - 1)
        var distance = own.distance
        while true {
            let (shot, range) = slide(at: distance)
            if let range { return moved(shot, by: min(max(0, range.lowerBound), range.upperBound)) }
            if distance >= farthest { break }
            distance = min(distance * 1.01, farthest)
        }
        // No room even at the smallest the wing may be: the wing keeps its outer margin and the stand-in's
        // faded end runs on past the uncovered part.
        let (shot, _) = slide(at: farthest)
        let camera = cameraPosition(shot)
        var s: Float = standIn.isTrailing ? .infinity : -.infinity
        for point in wingCorners {
            let local = rotation.inverse.act(point - camera)
            guard local.z < -0.001 else { continue }
            let reach = -local.z * tanH
            if standIn.isTrailing {
                s = min(s, local.x - (rect.min.x + half * standInOuterMargin) * reach)
            } else {
                s = max(s, local.x - (rect.max.x - half * standInOuterMargin) * reach)
            }
        }
        return moved(shot, by: s.isFinite ? s : 0)
    }

    // MARK: The last reveal beat

    /// Whether the last beat of the reveal, the prize back in its home, frames the culprit with it: only when
    /// the culprit stands in the prize's home room or in a room that adjoins it (one wall or one floor between
    /// them). Farther apart, a frame that held both made the prize too small to read.
    static func restoredFramesTheCulprit(_ culprit: SuspectID?, layout: SceneLayout) -> Bool {
        guard let culprit, layout.suspects[culprit] != nil else { return false }
        guard let home = layout.prizeRoom, let room = layout.suspectRoom[culprit],
              let homeBox = layout.rooms[home], let roomBox = layout.rooms[room] else { return true }
        return home == room || RoomAdjacency.touches(homeBox, roomBox)
    }

    /// The last beat of the reveal. The prize's home and the culprit together when they are in the same room
    /// or adjoining rooms; otherwise the home room, framed as a room is, with the prize back in place. With
    /// no culprit to show, the home alone.
    static func restored(culprit: SuspectID?, layout: SceneLayout, aspect: Float, covered: Covered,
                         wing: WingID? = nil) -> CameraShot {
        if let culprit, let figure = layout.suspects[culprit] {
            if restoredFramesTheCulprit(culprit, layout: layout) {
                let home = grown(layout.prizeHome, toAtLeast: [2.4, 2.4, 2.4], keepFloor: true)
                return frame([home, figure], yaw: 0, pitch: radians(10), fov: 32, aspect: aspect, covered: covered)
            }
            if let room = layout.prizeRoom, layout.rooms[room] != nil {
                return shot(for: .room(room), layout: layout, aspect: aspect, covered: covered, wing: wing)
            }
        }
        return shot(for: .reveal(.restored), layout: layout, aspect: aspect, covered: covered, wing: wing)
    }

    /// The suspects a lineup shows: all of them, or with two wings those standing in the active wing.
    static func lineupBoxes(_ layout: SceneLayout, wing: WingID?) -> [SceneLayout.Box] {
        guard layout.wings.count > 1, let w = wing ?? layout.wings.first else { return Array(layout.suspects.values) }
        return layout.suspects.filter { layout.suspectRoom[$0.key].flatMap { layout.roomWing[$0] } == w }.map(\.value)
    }

    /// The boxes and angles (degrees) a focus frames.
    static func composition(for focus: CameraFocus, layout: SceneLayout, wing: WingID? = nil)
        -> (boxes: [SceneLayout.Box], yaw: Float, pitch: Float, fov: Float) {
        let wide = wideBox(layout, wing: wing)
        switch focus {
        case .title:
            return ([aloneBox(layout) ?? wide], 24, 8, 34)
        case .cabinet:
            return ([aloneBox(layout) ?? wide], 0, 12, 34)
        case .overview:
            return ([wide], 0, 12, 34)
        case .container(let id):
            guard let box = layout.containers[id] else { return ([layout.bounds], 0, 12, 34) }
            return ([grown(box, toAtLeast: [0.9, 0.9, 0.9], keepFloor: true)], 0, 24, 30)
        case .faceToFace(let host, let visitor):
            // The two-shot (SF2): the host and the visitor standing at the host's guest spot.
            guard let hostBox = layout.suspects[host] else { return ([layout.bounds], 0, 12, 34) }
            var boxes = [hostBox]
            if let spot = FaceToFaceStaging.guestSpot(for: host, in: layout) {
                let size = layout.suspects[visitor]?.size ?? hostBox.size
                boxes.append(.init(center: spot + [0, size.y / 2, 0], size: size))
            }
            return (boxes, 6, 6, 30)
        case .room(let room):
            return ([layout.rooms[room] ?? layout.bounds], 0, 10, 34)
        case .suspect(let id):
            guard let box = layout.suspects[id] else { return ([layout.bounds], 0, 12, 34) }
            return ([grown(box, toAtLeast: [1.4, 2.0, 1.4], keepFloor: true)], 8, 6, 30)
        case .evidence(let id):
            guard let box = layout.evidence[id] else { return ([layout.bounds], 0, 12, 34) }
            // Grown around the prop, not up from its base: a flat prop on a counter would otherwise sit on
            // the bottom edge of the frame, right where the sheet starts (QA-8).
            return ([grown(box, toAtLeast: [0.7, 0.7, 0.7], keepFloor: false)], 0, 28, 30)
        case .lineup:
            let boxes = lineupBoxes(layout, wing: wing)
            return (boxes.isEmpty ? [wide] : boxes, 0, 8, 34)
        case .reveal(.accused):
            let boxes = lineupBoxes(layout, wing: wing)
            return (boxes.isEmpty ? [wide] : boxes, 0, 8, 30)
        case .reveal(.hidingPlace):
            return ([layout.hidingRoom.flatMap { layout.rooms[$0] } ?? layout.bounds], -10, 10, 32)
        case .reveal(.prizeFound):
            return ([grown(layout.hidingPlace, toAtLeast: [1.2, 1.2, 1.2], keepFloor: true)], 0, 18, 30)
        case .reveal(.restored):
            return ([grown(layout.prizeHome, toAtLeast: [2.4, 2.4, 2.4], keepFloor: true)], 0, 10, 32)
        }
    }

    // MARK: Framing

    /// Frames the union of `boxes` so that it lies inside the uncovered part of the view.
    static func frame(_ boxes: [SceneLayout.Box], yaw: Float, pitch: Float, fov: Float,
                      aspect: Float, covered: Covered, margin: Float = defaultMargin) -> CameraShot {
        let box = union(boxes)
        let aspect = max(aspect, 0.05)
        let rect = visibleRect(covered)
        let rotation = orientation(yaw: yaw, pitch: pitch)
        let right = rotation.act([1, 0, 0])
        let up = rotation.act([0, 1, 0])
        let tanV = tan(radians(fov) / 2)
        let tanH = tanV * aspect
        let visibleHalf = (rect.max - rect.min) / 2
        let visibleCenter = (rect.max + rect.min) / 2
        // Bounding sphere distance for the smaller visible half-angle.
        let radius = max(simd_length(box.size) / 2, 0.05)
        let halfAngle = min(atan(tanH * visibleHalf.x), atan(tanV * visibleHalf.y))
        var distance = radius / max(sin(halfAngle), 0.01) * 0.4
        let corners = self.corners(box)
        let inner = (min: rect.min + visibleHalf * margin, max: rect.max - visibleHalf * margin)
        var shot = CameraShot(target: box.center, yaw: yaw, pitch: pitch, distance: distance, fieldOfViewDegrees: fov)
        for _ in 0..<80 {
            // Put the box centre on the centre of the visible rectangle.
            let shift = right * (visibleCenter.x * tanH * distance) + up * (visibleCenter.y * tanV * distance)
            shot = CameraShot(target: box.center - shift, yaw: yaw, pitch: pitch,
                              distance: distance, fieldOfViewDegrees: fov)
            let fits = corners.allSatisfy { corner in
                guard let p = project(corner, shot: shot, aspect: aspect) else { return false }
                return p.x >= inner.min.x && p.x <= inner.max.x && p.y >= inner.min.y && p.y <= inner.max.y
            }
            if fits { break }
            distance *= 1.04
        }
        return shot
    }

    /// Visible rectangle in NDC after removing covered edges (x: leading = -1, y: bottom = -1).
    static func visibleRect(_ covered: Covered) -> (min: SIMD2<Float>, max: SIMD2<Float>) {
        func clampPair(_ a: Float, _ b: Float) -> (Float, Float) {
            var a = min(max(a, 0), 1), b = min(max(b, 0), 1)
            let excess = a + b - (1 - minimumVisible)
            if excess > 0 {
                let total = a + b
                a -= excess * a / total
                b -= excess * b / total
            }
            return (a, b)
        }
        let (leading, trailing) = clampPair(covered.leading, covered.trailing)
        let (bottom, top) = clampPair(covered.bottom, covered.top)
        return (min: [-1 + 2 * leading, -1 + 2 * bottom], max: [1 - 2 * trailing, 1 - 2 * top])
    }

    // MARK: Camera maths (shared with the stage)

    static func orientation(yaw: Float, pitch: Float) -> simd_quatf {
        simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: -pitch, axis: [1, 0, 0])
    }

    static func forward(_ shot: CameraShot) -> SIMD3<Float> {
        orientation(yaw: shot.yaw, pitch: shot.pitch).act([0, 0, -1])
    }

    static func cameraPosition(_ shot: CameraShot) -> SIMD3<Float> {
        shot.target - forward(shot) * shot.distance
    }

    /// NDC of a world point (vertical field of view), nil when it is behind the camera.
    static func project(_ point: SIMD3<Float>, shot: CameraShot, aspect: Float) -> SIMD2<Float>? {
        let rotation = orientation(yaw: shot.yaw, pitch: shot.pitch)
        let local = rotation.inverse.act(point - cameraPosition(shot))
        guard local.z < -0.001 else { return nil }
        let tanV = tan(radians(shot.fieldOfViewDegrees) / 2)
        let depth = -local.z
        return [local.x / depth / (tanV * aspect), local.y / depth / tanV]
    }

    /// World ray through an NDC point. Inverse of `project`.
    static func ray(throughNDC ndc: SIMD2<Float>, shot: CameraShot, aspect: Float)
        -> (origin: SIMD3<Float>, direction: SIMD3<Float>) {
        let tanV = tan(radians(shot.fieldOfViewDegrees) / 2)
        let local = SIMD3<Float>(ndc.x * tanV * aspect, ndc.y * tanV, -1)
        let rotation = orientation(yaw: shot.yaw, pitch: shot.pitch)
        return (cameraPosition(shot), simd_normalize(rotation.act(local)))
    }

    /// NDC from a point in view coordinates (origin top-left, y down).
    static func ndc(viewPoint: SIMD2<Float>, viewSize: SIMD2<Float>) -> SIMD2<Float> {
        [viewPoint.x / viewSize.x * 2 - 1, 1 - viewPoint.y / viewSize.y * 2]
    }

    static func viewPoint(ndc: SIMD2<Float>, viewSize: SIMD2<Float>) -> SIMD2<Float> {
        [(ndc.x + 1) / 2 * viewSize.x, (1 - ndc.y) / 2 * viewSize.y]
    }

    // MARK: Boxes

    static func union(_ boxes: [SceneLayout.Box]) -> SceneLayout.Box {
        guard let first = boxes.first else { return .init(center: .zero, size: .one) }
        var lo = first.center - first.size / 2, hi = first.center + first.size / 2
        for box in boxes.dropFirst() {
            lo = simd_min(lo, box.center - box.size / 2)
            hi = simd_max(hi, box.center + box.size / 2)
        }
        return .init(center: (lo + hi) / 2, size: hi - lo)
    }

    static func grown(_ box: SceneLayout.Box, toAtLeast minimum: SIMD3<Float>, keepFloor: Bool) -> SceneLayout.Box {
        let size = simd_max(box.size, minimum)
        var center = box.center
        if keepFloor { center.y = box.center.y - box.size.y / 2 + size.y / 2 }
        return .init(center: center, size: size)
    }

    static func corners(_ box: SceneLayout.Box) -> [SIMD3<Float>] {
        let h = box.size / 2
        var result: [SIMD3<Float>] = []
        for x in [-h.x, h.x] { for y in [-h.y, h.y] { for z in [-h.z, h.z] { result.append(box.center + [x, y, z]) } } }
        return result
    }

    static func radians(_ degrees: Float) -> Float { degrees * .pi / 180 }
}
