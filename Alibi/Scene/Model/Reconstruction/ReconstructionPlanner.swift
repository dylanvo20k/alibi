// Scene/Model/Reconstruction/ReconstructionPlanner.swift
// Case facts + scene layout -> ReconstructionScript. Pure: Foundation and simd only.
import Foundation
import simd

/// Turns the engine's ground-truth facts into a staged replay. Everything shown comes from the case file:
/// captions are the facts' own text, rooms come from their places, actors are the suspects they name,
/// and the lens follows the verbs of the theft. Nothing is invented and no fact is reordered except by time.
enum ReconstructionPlanner {
    /// Walking speed of the figures in scene metres per second.
    static let walkSpeed: Float = 2.8
    /// Pause after a caption appears before anyone moves.
    static let leadIn: Double = 0.35
    /// Time the scene holds after the last actor arrives.
    static let settle: Double = 1.4
    /// Reading time per caption character, clamped to `readRange`.
    static let readPerCharacter: Double = 0.05
    static let readRange: ClosedRange<Double> = 2.4...5.0
    static let tail: Double = 0.8

    static func script(caseFile: CaseFile, layout: SceneLayout) -> ReconstructionScript? {
        let grounds = Grounds(layout: layout)
        let order = caseFile.suspects.map(\.id)
        var position: [SuspectID: SIMD3<Float>] = [:]
        for id in order {
            guard let box = layout.suspects[id] else { continue }
            position[id] = Grounds.feet(of: box)
        }
        let rest = position

        // Background facts first ("Earlier"), then the evening by minute; ties keep file order.
        let indexed = caseFile.facts.enumerated()
        let background = indexed.filter { $0.element.minute == nil }.map(\.element)
        let timed = indexed.filter { $0.element.minute != nil }
            .sorted { ($0.element.minute!, $0.offset) < ($1.element.minute!, $1.offset) }
            .map(\.element)
        let facts = background + timed
        guard !facts.isEmpty else { return nil }

        var beats: [ReconstructionScript.Beat] = []
        var legs: [SuspectID: [ReconstructionScript.Leg]] = [:]
        var lens = ReconstructionScript.LensState.onDisplay
        var cursor: Double = 0.4

        for (index, fact) in facts.enumerated() {
            let room = fact.place.flatMap(room(forPlace:))
            let actors = self.actors(in: fact.text, suspects: caseFile.suspects).filter { position[$0] != nil }
            let before = lens
            lens = lensState(after: fact.text, actors: actors, current: lens)
            // Whoever takes or hides the lens walks to the case or the box, not to their usual mark.
            let prop: SceneLayout.Box? = switch lens {
            case .carried where lens != before: layout.prizeHome
            case .hidden where lens != before: layout.hidingPlace
            default: nil
            }
            let start = cursor
            var arrival = start
            var framed: [RoomID] = []
            if let room { framed.append(room) }

            if let room, fact.minute != nil {
                let present = order.filter { position[$0] != nil }
                for actor in actors {
                    guard let from = position[actor], let slot = present.firstIndex(of: actor) else { continue }
                    var to = grounds.spot(in: room, slot: slot, of: present.count)
                    if let prop, actor == actors.first { to = grounds.spot(in: room, beside: prop) }
                    guard simd_distance(from, to) > 0.05 else { continue }
                    if let startRoom = grounds.room(at: from), !framed.contains(startRoom) {
                        framed.insert(startRoom, at: 0)
                    }
                    let path = grounds.route(from: from, to: to)
                    let duration = max(Double(ReconstructionScript.length(of: path) / walkSpeed), 0.6)
                    let leg = ReconstructionScript.Leg(start: start + leadIn, duration: duration, path: path)
                    legs[actor, default: []].append(leg)
                    position[actor] = to
                    arrival = max(arrival, leg.end)
                }
            }
            let read = min(max(Double(fact.text.count) * readPerCharacter, readRange.lowerBound), readRange.upperBound)
            let end = max(arrival + settle, start + read)
            let alarm = actors.isEmpty && Self.mentionsLoss(fact.text) && room != nil
            beats.append(.init(id: index, fact: fact.id, minute: fact.minute, caption: fact.text, room: room,
                               actors: actors, lensAfter: lens, alarm: alarm, framedRooms: framed,
                               start: start, arrival: arrival, end: end))
            cursor = end
        }
        return ReconstructionScript(beats: beats, legs: legs, rest: rest, duration: cursor + tail)
    }

    // MARK: Reading the facts

    /// Maps a fact's free-text place to a diorama room. The board room is not built; its memo sits in the archive.
    static func room(forPlace place: String) -> RoomID? {
        let p = place.lowercased()
        let table: [(String, RoomID)] = [
            ("dome", .domeRoom), ("archive", .archive), ("board", .archive),
            ("gift", .giftShop), ("shop", .giftShop),
            ("key", .keyNook), ("stair", .eastStairs),
            ("reception", .reception), ("coat", .reception), ("front door", .reception), ("hall", .reception),
        ]
        return table.first { p.contains($0.0) }?.1
    }

    /// Suspects named in the text (by surname, whole word), in order of first mention.
    static func actors(in text: String, suspects: [Suspect]) -> [SuspectID] {
        var found: [(SuspectID, String.Index)] = []
        for suspect in suspects {
            guard let surname = suspect.name.split(separator: " ").last.map(String.init),
                  let range = wordRange(of: surname, in: text) else { continue }
            found.append((suspect.id, range.lowerBound))
        }
        return found.sorted { $0.1 < $1.1 }.map(\.0)
    }

    static func wordRange(of word: String, in text: String) -> Range<String.Index>? {
        var searchStart = text.startIndex
        while let range = text.range(of: word, options: [.caseInsensitive], range: searchStart..<text.endIndex) {
            let before = range.lowerBound == text.startIndex ? nil : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? nil : text[range.upperBound]
            let isBoundary: (Character?) -> Bool = { c in c.map { !$0.isLetter && !$0.isNumber } ?? true }
            if isBoundary(before), isBoundary(after) { return range }
            searchStart = range.upperBound
        }
        return nil
    }

    /// The lens follows the verbs of the theft: taking it puts it in the first actor's hands, putting or hiding
    /// it hides it. Other facts leave it where it is.
    static func lensState(after text: String, actors: [SuspectID],
                          current: ReconstructionScript.LensState) -> ReconstructionScript.LensState {
        let t = text.lowercased()
        let taken = ["takes the lens", "took the lens", "takes the halley lens", "steals the lens", "lifts the lens"]
        let hidden = ["puts the lens", "hides the lens", "hid the lens", "put the lens", "stashes the lens"]
        if hidden.contains(where: t.contains) { return .hidden }
        if taken.contains(where: t.contains), let first = actors.first { return .carried(by: first) }
        return current
    }

    static func mentionsLoss(_ text: String) -> Bool {
        let t = text.lowercased()
        return ["gone", "missing", "stolen"].contains { wordRange(of: $0, in: t) != nil }
    }

    // MARK: Grounds

    /// Where figures can stand and how they get between floors. Derived from the layout's room boxes; the
    /// stairs rise from the front of the key nook to the back of the east stairs landing.
    struct Grounds {
        var rooms: [RoomID: SceneLayout.Box]
        /// Walking lane along the open front of each storey.
        var laneZ: Float = 1.5
        /// Marks stand a little forward of each room's middle, clear of the props against the back wall.
        var markZ: Float = 0.9
        var stairFoot: SIMD3<Float>?
        var stairTop: SIMD3<Float>?
        var stairExit: SIMD3<Float>?

        init(layout: SceneLayout) {
            rooms = layout.rooms
            if let nook = layout.rooms[.keyNook], let landing = layout.rooms[.eastStairs] {
                let x = nook.center.x + nook.size.x / 2 - 0.5
                let lower = Self.floor(of: nook), upper = Self.floor(of: landing)
                let back = landing.center.z - landing.size.z / 2
                stairFoot = [x, lower, laneZ + 0.1]
                stairTop = [x, upper, back + 0.2]
                stairExit = [x - 0.85, upper, back + 0.35]
            }
        }

        static func floor(of box: SceneLayout.Box) -> Float { box.center.y - box.size.y / 2 }
        static func feet(of box: SceneLayout.Box) -> SIMD3<Float> { [box.center.x, floor(of: box), box.center.z] }

        /// The room containing a point (by x and storey).
        func room(at p: SIMD3<Float>) -> RoomID? {
            rooms.keys.sorted { $0.rawValue < $1.rawValue }.first { id in
                guard let box = rooms[id] else { return false }
                let lo = box.center - box.size / 2, hi = box.center + box.size / 2
                return p.x >= lo.x - 0.1 && p.x <= hi.x + 0.1 && p.y >= lo.y - 0.3 && p.y < hi.y - 0.3
            }
        }

        /// Mark `slot` of `count` in a room: spread across the room's free width, one mark per suspect.
        func spot(in room: RoomID, slot: Int, of count: Int) -> SIMD3<Float> {
            guard let box = rooms[room] else { return .zero }
            var lo = box.center.x - box.size.x / 2 + 0.6
            var hi = box.center.x + box.size.x / 2 - 0.6
            if room == .keyNook, let foot = stairFoot { hi = min(hi, foot.x - 0.75) }
            if hi < lo { (lo, hi) = (box.center.x, box.center.x) }
            let u = (Float(slot) + 0.5) / Float(max(count, 1))
            return [lo + (hi - lo) * u, Self.floor(of: box), markZ]
        }

        /// A mark just in front of and beside a prop (the display case, the star-chart box), inside its room.
        func spot(in room: RoomID, beside prop: SceneLayout.Box) -> SIMD3<Float> {
            guard let box = rooms[room] else { return .zero }
            let lo = box.center.x - box.size.x / 2 + 0.4, hi = box.center.x + box.size.x / 2 - 0.4
            let left = prop.center.x - prop.size.x / 2 - 0.35
            let x = left >= lo ? left : min(prop.center.x + prop.size.x / 2 + 0.35, hi)
            let z = min(prop.center.z + prop.size.z / 2 + 0.25, markZ + 0.3)
            return [x, Self.floor(of: box), max(z, markZ - 0.3)]
        }

        func isUpper(_ p: SIMD3<Float>) -> Bool {
            guard let foot = stairFoot, let top = stairTop else { return p.y > 1.5 }
            return p.y > (foot.y + top.y) / 2
        }

        /// A walk from one mark to another: straight within a room, along the front lane within a storey,
        /// and up or down the stairs between storeys.
        func route(from a: SIMD3<Float>, to b: SIMD3<Float>) -> [SIMD3<Float>] {
            if let ra = room(at: a), ra == room(at: b) { return [a, b] }
            var path: [SIMD3<Float>] = [a]
            let upperA = isUpper(a), upperB = isUpper(b)
            if upperA == upperB {
                path += [[a.x, a.y, laneZ], [b.x, b.y, laneZ]]
            } else if let foot = stairFoot, let top = stairTop, let exit = stairExit {
                if upperB {
                    path += [[a.x, a.y, laneZ], [foot.x, foot.y, laneZ], foot, top, exit, [exit.x, exit.y, laneZ],
                             [b.x, b.y, laneZ]]
                } else {
                    path += [[a.x, a.y, laneZ], [exit.x, exit.y, laneZ], exit, top, foot, [foot.x, foot.y, laneZ],
                             [b.x, b.y, laneZ]]
                }
            }
            path.append(b)
            return Self.deduplicated(path)
        }

        static func deduplicated(_ path: [SIMD3<Float>]) -> [SIMD3<Float>] {
            var out: [SIMD3<Float>] = []
            for p in path where out.last.map({ simd_distance($0, p) > 0.02 }) ?? true { out.append(p) }
            return out
        }
    }
}
