// Features/AudioDescribed/Model/DioramaDescriber.swift
// Turns the diorama into VoiceOver elements: one per room, figure and evidence prop, each with a label,
// a spatial value and a hint, in reading order. Pure.
import Foundation
import simd

struct DioramaElement: Identifiable, Hashable, Sendable {
    enum Kind: String, Hashable, Sendable { case room, figure, evidence, building }

    var id: String
    var kind: Kind
    var target: SceneTarget
    var room: RoomID?
    /// Short name read first: "Theo Park, night caretaker".
    var label: String
    /// Where and how it is: "Key Nook, near the front in the middle. Fidgeting, eyes darting."
    var value: String
    /// What a double tap does, or empty when it does nothing in this phase.
    var hint: String
    /// World-space box the element covers, for placing its frame over the stage.
    var box: SceneLayout.Box
    /// True when a double tap does something now.
    var isActionable: Bool
}

enum DioramaDescriber {
    /// Everything the player could point at, in reading order (room, then its figures, then its props).
    static func elements(for scene: DioramaScene) -> [DioramaElement] {
        guard scene.phase != .home else { return [building(scene)] }
        var result: [DioramaElement] = []
        for room in RoomID.readingOrder where scene.layout.rooms[room] != nil {
            result.append(roomElement(room, scene))
            for person in scene.people where scene.layout.suspectRoom[person.id] == room {
                if let e = figureElement(person.id, scene) { result.append(e) }
            }
            for item in scene.items where scene.layout.evidenceRoom[item.id] == room {
                if let e = evidenceElement(item.id, scene) { result.append(e) }
            }
        }
        return result
    }

    // MARK: Building (title shot)

    static func building(_ scene: DioramaScene) -> DioramaElement {
        DioramaElement(
            id: "building", kind: .building, target: .background, room: nil,
            label: "Pinecrest Observatory",
            value: "A cutaway model of the observatory at night on a wooden plinth, its front wall open. "
                + "Six rooms on two floors, lamps lit in the windows, and a dome with its slit open to the stars.",
            hint: "", box: scene.layout.bounds, isActionable: false)
    }

    // MARK: Rooms

    static func roomElement(_ room: RoomID, _ scene: DioramaScene) -> DioramaElement {
        let box = scene.layout.rooms[room]!
        var parts = [DioramaSpatial.roomPlacement(room, layout: scene.layout).capitalizedFirst + "."]
        let neighbours = DioramaSpatial.neighbours(of: room, layout: scene.layout)
        if !neighbours.isEmpty { parts.append(neighbours.joined(separator: ", ").capitalizedFirst + ".") }
        parts.append("Furnished with \(room.furnishings).")
        let people = scene.people.filter { scene.layout.suspectRoom[$0.id] == room }.map(\.name)
        parts.append(people.isEmpty ? "Nobody here." : "\(listed(people)) \(people.count == 1 ? "is" : "are") here.")
        let items = scene.items.filter { scene.layout.evidenceRoom[$0.id] == room }
        let glinting = items.filter { (scene.snapshot.evidence[$0.id] ?? .undiscovered) == .undiscovered }
        if !glinting.isEmpty {
            parts.append("\(glinting.count == 1 ? "Something glints" : "\(glinting.count) things glint") here.")
        }
        let focused = scene.snapshot.focus == .room(room)
        let canEnter = scene.phase == .investigation && !focused && !isLineup(scene)
        return DioramaElement(
            id: "room.\(room.rawValue)", kind: .room, target: .room(room), room: room,
            label: room.spokenName + (focused ? ", in view" : ""),
            value: parts.joined(separator: " "),
            hint: canEnter ? "Moves the camera into the room." : "",
            box: box, isActionable: canEnter)
    }

    // MARK: Figures

    static func figureElement(_ id: SuspectID, _ scene: DioramaScene) -> DioramaElement? {
        guard let person = scene.person(id), let box = scene.layout.suspects[id] else { return nil }
        let visual = scene.snapshot.suspects[id] ?? SuspectVisual()
        var parts: [String] = []
        if let room = scene.layout.suspectRoom[id], let roomBox = scene.layout.rooms[room] {
            parts.append("In the \(room.spokenName), \(DioramaSpatial.spot(of: box.center, in: roomBox)).")
            if let near = nearestItem(to: box.center, in: room, scene) {
                parts.append("Standing \(DioramaSpatial.pacesPhrase(near.paces)) from the \(near.title.lowercasedFirst).")
            }
        }
        parts.append(pose(visual))
        if isLineup(scene) {
            if scene.snapshot.accused == id { parts.append("In the hard beam: your accused.") }
        } else if visual.isSelected {
            parts.append("In the spotlight; you are questioning them.")
        }
        if let presented = scene.snapshot.presented, presented.to == id {
            parts.append(presented.evidence.map { "You hold up the \(scene.title(of: $0).lowercasedFirst)." }
                         ?? "You hold up a statement card.")
        }
        if scene.snapshot.culprit == id { parts.append("Revealed as the thief.") }
        let hint: String
        let actionable: Bool
        switch scene.phase {
        case .investigation where isLineup(scene) && !isJudging(scene):
            hint = "Names them in your accusation."; actionable = true
        case .investigation where !isJudging(scene) && !visual.isSelected:
            hint = "Turns to them to ask questions."; actionable = true
        default:
            hint = ""; actionable = false
        }
        return DioramaElement(
            id: "figure.\(id.rawValue)", kind: .figure, target: .suspect(id),
            room: scene.layout.suspectRoom[id],
            label: "\(person.name), \(person.role.lowercasedFirst)",
            value: parts.joined(separator: " "), hint: hint, box: box, isActionable: actionable)
    }

    /// What the figure's body is doing, from the visuals the stage animates. Describes the pose, not the
    /// reason for it, so it tells a listener exactly what it tells a viewer.
    static func pose(_ visual: SuspectVisual) -> String {
        let mood = switch visual.mood {
        case .calm: visual.isSubdued ? "Standing quietly, shoulders a little low." : "Standing calmly."
        case .evasive: "Looking away, arms folded."
        case .nervous: "Fidgeting, eyes darting."
        case .caught: "Recoiling, caught out."
        }
        let activity: String? = switch visual.activity {
        case .idle: nil
        case .listening: "Turned towards you, listening."
        case .thinking: "Hand to chin, thinking."
        case .talking: "Talking."
        }
        return [mood, activity].compactMap { $0 }.joined(separator: " ")
    }

    // MARK: Evidence

    static func evidenceElement(_ id: EvidenceID, _ scene: DioramaScene) -> DioramaElement? {
        guard let item = scene.item(id), let box = scene.layout.evidence[id] else { return nil }
        let state = scene.snapshot.evidence[id] ?? .undiscovered
        var parts: [String] = []
        if let room = scene.layout.evidenceRoom[id], let roomBox = scene.layout.rooms[room] {
            parts.append("In the \(room.spokenName), \(DioramaSpatial.spot(of: box.center, in: roomBox)).")
            if let person = nearestPerson(to: box.center, in: room, scene) {
                parts.append("\(DioramaSpatial.pacesPhrase(person.paces).capitalizedFirst) from \(person.name).")
            }
        }
        let condition = switch state {
        case .undiscovered: "Glinting; not examined yet."
        case .examining: "Lifted up and turning for a close look."
        case .collected: "Tagged; in your notebook."
        }
        parts.append(condition)
        let canExamine = scene.phase == .investigation && !isLineup(scene) && !isJudging(scene) && state != .examining
        return DioramaElement(
            id: "evidence.\(id.rawValue)", kind: .evidence, target: .evidence(id),
            room: scene.layout.evidenceRoom[id],
            label: item.title, value: parts.joined(separator: " "),
            hint: canExamine ? "Opens a close-up." : "",
            box: box, isActionable: canExamine)
    }

    // MARK: Helpers

    static func isLineup(_ scene: DioramaScene) -> Bool { scene.snapshot.focus == .lineup }
    static func isJudging(_ scene: DioramaScene) -> Bool { scene.snapshot.lighting == .judging }

    private static func nearestItem(to point: SIMD3<Float>, in room: RoomID, _ scene: DioramaScene)
        -> (title: String, paces: Int)? {
        scene.items
            .filter { scene.layout.evidenceRoom[$0.id] == room }
            .compactMap { item -> (String, Int)? in
                guard let box = scene.layout.evidence[item.id] else { return nil }
                return (item.title, DioramaSpatial.paces(from: point, to: box.center))
            }
            .filter { $0.1 <= 4 }
            .min { $0.1 < $1.1 }
            .map { (title: $0.0, paces: $0.1) }
    }

    private static func nearestPerson(to point: SIMD3<Float>, in room: RoomID, _ scene: DioramaScene)
        -> (name: String, paces: Int)? {
        scene.people
            .filter { scene.layout.suspectRoom[$0.id] == room }
            .compactMap { person -> (String, Int)? in
                guard let box = scene.layout.suspects[person.id] else { return nil }
                return (person.name, DioramaSpatial.paces(from: point, to: box.center))
            }
            .filter { $0.1 <= 4 }
            .min { $0.1 < $1.1 }
            .map { (name: $0.0, paces: $0.1) }
    }

    static func listed(_ names: [String]) -> String {
        switch names.count {
        case 0: ""
        case 1: names[0]
        case 2: "\(names[0]) and \(names[1])"
        default: names.dropLast().joined(separator: ", ") + " and " + names.last!
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
    /// Lowercases the first letter, except for titles and acronyms ("Board sale memo" -> "board sale
    /// memo"; "Dr. Vance" and "TV" stay).
    var lowercasedFirst: String {
        guard let first = first, first.isUppercase else { return self }
        let word = prefix { $0 != " " }
        if word.hasSuffix(".") || (word.count > 1 && word.allSatisfy { $0.isUppercase || !$0.isLetter }) { return self }
        return first.lowercased() + dropFirst()
    }
}
