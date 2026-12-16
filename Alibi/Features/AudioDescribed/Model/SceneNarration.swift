// Features/AudioDescribed/Model/SceneNarration.swift
// Audio description of the current shot. The facts are built from the scene snapshot only (what the
// camera shows), so a narration can never say more than the picture does. A model may phrase them; the
// guard rejects anything that strays, and the scripted narration is always there to fall back on.
import Foundation

/// The visible facts for one moment of the scene, in plain words.
struct SceneNarrationFacts: Hashable, Sendable {
    struct Figure: Hashable, Sendable {
        var name: String
        var role: String
        var room: String
        var spot: String
        var pose: String
        var spotlit: Bool
    }

    struct Prop: Hashable, Sendable {
        var title: String
        var room: String
        var state: String
    }

    /// What the camera frames: "the whole observatory", "the Archive", "Theo Park, up close".
    var shot: String
    /// One line on the light: "Warm gala lamps in every room."
    var lighting: String
    /// Room names in view, in reading order, with their set dressing.
    var rooms: [String: String]
    var roomOrder: [String]
    var figures: [Figure]
    var props: [Prop]
    var presented: String?
    var happening: String?
    var evidenceFound: Int
    var evidenceTotal: Int
    /// A close-up of one person or object: the room around it is not narrated.
    var isCloseUp = false
    /// Every person's name in the case, so a model reply naming anyone else can be rejected.
    var allNames: [String]

    /// The prompt body: one fact per line.
    var factLines: [String] {
        var lines = ["Shot: \(shot).", "Light: \(lighting)"]
        for room in roomOrder { lines.append("Room in view: the \(room), with \(rooms[room] ?? "")") }
        for f in figures {
            lines.append("Person: \(f.name), \(f.role), in the \(f.room), \(f.spot). \(f.pose)"
                         + (f.spotlit ? " Spotlit." : ""))
        }
        for p in props { lines.append("Object: \(p.title), in the \(p.room). \(p.state)") }
        if let presented { lines.append("Action: \(presented)") }
        if let happening { lines.append("Happening: \(happening)") }
        if evidenceTotal > 0 { lines.append("Evidence found so far: \(evidenceFound) of \(evidenceTotal).") }
        return lines
    }
}

struct SceneNarration: Hashable, Sendable {
    enum Origin: String, Sendable { case scripted, model }
    var text: String
    var origin: Origin
}

protocol SceneNarrating: Sendable {
    func narrate(_ facts: SceneNarrationFacts) async -> SceneNarration
}

// MARK: Facts

enum SceneNarrationFactsBuilder {
    static func facts(for scene: DioramaScene) -> SceneNarrationFacts {
        let snapshot = scene.snapshot
        let rooms = roomsInView(scene)
        let figures = scene.people.compactMap { person -> SceneNarrationFacts.Figure? in
            guard let room = scene.layout.suspectRoom[person.id], rooms.contains(room),
                  let box = scene.layout.suspects[person.id], let roomBox = scene.layout.rooms[room]
            else { return nil }
            let visual = snapshot.suspects[person.id] ?? SuspectVisual()
            return .init(name: person.name, role: person.role.lowercasedFirst, room: room.spokenName,
                         spot: DioramaSpatial.spot(of: box.center, in: roomBox),
                         pose: DioramaDescriber.pose(visual), spotlit: visual.isSelected)
        }
        let props = scene.items.compactMap { item -> SceneNarrationFacts.Prop? in
            guard let room = scene.layout.evidenceRoom[item.id], rooms.contains(room) else { return nil }
            let state = switch snapshot.evidence[item.id] ?? .undiscovered {
            case .undiscovered: "It glints, not yet examined."
            case .examining: "It is lifted up, turning slowly for a close look."
            case .collected: "It carries a paper tag: already in the notebook."
            }
            return .init(title: item.title, room: room.spokenName, state: state)
        }
        let presented = snapshot.presented.map { p in
            "\(scene.name(of: p.to)) is shown " + (p.evidence.map { "the \(scene.title(of: $0).lowercasedFirst)" } ?? "a statement card") + "."
        }
        return SceneNarrationFacts(
            shot: shot(scene), lighting: lighting(scene),
            rooms: Dictionary(uniqueKeysWithValues: rooms.map { ($0.spokenName, $0.furnishings) }),
            roomOrder: rooms.map(\.spokenName),
            figures: figures, props: props, presented: presented, happening: happening(scene),
            evidenceFound: scene.phase == .investigation ? scene.evidenceFound : 0,
            evidenceTotal: scene.phase == .investigation ? scene.items.count : 0,
            isCloseUp: isCloseUp(scene.snapshot.focus),
            allNames: scene.people.map(\.name))
    }

    static func isCloseUp(_ focus: CameraFocus) -> Bool {
        switch focus {
        case .suspect, .evidence, .reveal(.accused), .reveal(.lensFound): true
        default: false
        }
    }

    /// Rooms whose contents the shot shows.
    static func roomsInView(_ scene: DioramaScene) -> [RoomID] {
        let layout = scene.layout
        switch scene.snapshot.focus {
        case .title: return []
        case .overview, .lineup, .reveal(.accused):
            return RoomID.readingOrder.filter { layout.rooms[$0] != nil }
        case .room(let room): return [room]
        case .suspect(let id): return layout.suspectRoom[id].map { [$0] } ?? []
        case .evidence(let id): return layout.evidenceRoom[id].map { [$0] } ?? []
        case .reveal(.archive), .reveal(.lensFound): return [.archive]
        case .reveal(.restored): return [.domeRoom]
        }
    }

    static func shot(_ scene: DioramaScene) -> String {
        switch scene.snapshot.focus {
        case .title: "the observatory from outside, at night, slowly turning on its plinth"
        case .overview: "the whole cutaway observatory from the front, every room open to view"
        case .lineup: "the three figures, each in a separate beam, the rest of the building dark"
        case .room(let room): "the \(room.spokenName), \(DioramaSpatial.roomPlacement(room, layout: scene.layout))"
        case .suspect(let id): "\(scene.name(of: id)), up close"
        case .evidence(let id): "the \(scene.title(of: id).lowercasedFirst), up close"
        case .reveal(.accused): "the accused, under a hard spotlight"
        case .reveal(.archive): "the Archive, where the lid of the star-chart box lifts"
        case .reveal(.lensFound): "the star-chart box in the Archive, up close"
        case .reveal(.restored): "the display case in the Dome Room"
        }
    }

    static func lighting(_ scene: DioramaScene) -> String {
        switch scene.snapshot.lighting {
        case .title: "Moonlight outside, windows glowing warm."
        case .gala: "Warm gala lamps in every room."
        case .lineup: "House lights down; only the beams on the figures."
        case .judging: "House lights down while the case is weighed; the dome slit glows."
        case .interrogation: "A spotlight picks them out; the other rooms are dimmed."
        case .reveal(.solved): "Warm light."
        case .reveal: "Cool light."
        }
    }

    static func happening(_ scene: DioramaScene) -> String? {
        let s = scene.snapshot
        switch s.focus {
        case .reveal(.accused):
            return s.accused.map { "\(scene.name(of: $0)) stands in the hard spotlight as the accused." }
        case .reveal(.archive):
            return "The lid of the star-chart box lifts."
        case .reveal(.lensFound):
            return "The Halley Lens rises out of the box, brass and glass catching a warm light, sparks drifting."
        case .reveal(.restored):
            let back = "The Halley Lens is back on its velvet stand."
            return s.culprit.map { "\(back) \(scene.name(of: $0)) stands in the spotlight." } ?? back
        default:
            return s.lens == .onDisplay ? "The Halley Lens is back on its velvet stand." : nil
        }
    }
}

// MARK: Scripted narration

/// Deterministic narration from the facts. Used without the model, and whenever the model's text is
/// rejected or slow.
struct ScriptedSceneNarrator: SceneNarrating {
    func narrate(_ facts: SceneNarrationFacts) async -> SceneNarration { narration(facts) }

    func narration(_ facts: SceneNarrationFacts) -> SceneNarration {
        var sentences = ["We see \(facts.shot).", facts.lighting]
        if let happening = facts.happening { sentences.append(happening) }
        if !facts.isCloseUp, facts.roomOrder.count == 1, let room = facts.roomOrder.first, let dressing = facts.rooms[room] {
            sentences.append("The \(room) holds \(dressing).")
        }
        for f in facts.figures {
            let place = facts.roomOrder.count > 1 ? "in the \(f.room), \(f.spot)" : f.spot
            sentences.append("\(f.name), the \(f.role), is \(place). \(f.pose)")
        }
        let glinting = facts.props.filter { $0.state.hasPrefix("It glints") }
        if facts.roomOrder.count > 1, !glinting.isEmpty {
            sentences.append("Something glints in the \(DioramaDescriber.listed(Array(Set(glinting.map(\.room))).sorted())).")
        } else {
            for p in facts.props { sentences.append("The \(p.title.lowercasedFirst): \(p.state.lowercasedFirst)") }
        }
        if let presented = facts.presented { sentences.append(presented) }
        if facts.evidenceTotal > 0 {
            sentences.append("Evidence found: \(facts.evidenceFound) of \(facts.evidenceTotal).")
        }
        return SceneNarration(text: sentences.joined(separator: " "), origin: .scripted)
    }
}

// MARK: Guard

/// Accepts a model's narration only when it stays inside the facts.
enum NarrationGuard {
    static let maxCharacters = 700
    /// Words that would turn a description into a judgement the picture does not make.
    static let forbidden = ["guilty", "culprit", "thief", "stole", "stolen by", "lying", "liar", "lied",
                            "innocent", "suspicious", "murder", "killed", "blood", "weapon", "secret"]

    static func accepts(_ text: String, for facts: SceneNarrationFacts) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 20, trimmed.count <= maxCharacters else { return false }
        let lower = trimmed.lowercased()
        let allowed = Set(facts.factLines.joined(separator: " ").lowercased().split(whereSeparator: { !$0.isLetter }))
        for word in forbidden where !allowed.contains(Substring(word)) {
            if containsWord(word, in: lower) { return false }
        }
        // Nobody may be named who is not in the facts.
        let factText = facts.factLines.joined(separator: " ")
        for name in facts.allNames where !factText.contains(name) {
            for part in nameParts(name) where containsWord(part.lowercased(), in: lower) { return false }
        }
        // No lists, headings or markup.
        if trimmed.contains("*") || trimmed.contains("#") || trimmed.contains("\n-") { return false }
        return true
    }

    /// Surname and full name ("Vance", "Imogen"): titles like "Dr." are skipped.
    static func nameParts(_ name: String) -> [String] {
        name.split(separator: " ").map(String.init).filter { $0.count > 2 && !$0.hasSuffix(".") }
    }

    static func containsWord(_ word: String, in text: String) -> Bool {
        var searchRange = text.startIndex..<text.endIndex
        while let r = text.range(of: word, range: searchRange) {
            let before = r.lowerBound == text.startIndex ? nil : text[text.index(before: r.lowerBound)]
            let after = r.upperBound == text.endIndex ? nil : text[r.upperBound]
            if !(before?.isLetter ?? false), !(after?.isLetter ?? false) { return true }
            searchRange = r.upperBound..<text.endIndex
        }
        return false
    }
}

// MARK: Change cues

/// Short announcements for what changed on screen, for VoiceOver users who cannot watch the camera move.
enum SceneChangeCues {
    static func cues(from old: SceneNarrationFacts?, to new: SceneNarrationFacts) -> [String] {
        guard let old else { return [] }
        var cues: [String] = []
        if old.shot != new.shot { cues.append("Now showing \(new.shot).") }
        if let happening = new.happening, happening != old.happening { cues.append(happening) }
        let before = Dictionary(old.figures.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        for f in new.figures {
            guard let was = before[f.name] else { continue }
            if moodPart(was.pose) != moodPart(f.pose) { cues.append("\(f.name): \(moodPart(f.pose).lowercasedFirst)") }
        }
        let props = Dictionary(old.props.map { ($0.title, $0.state) }, uniquingKeysWith: { a, _ in a })
        for p in new.props where props[p.title] != nil && props[p.title] != p.state && p.state.contains("tag") {
            cues.append("\(p.title) tagged.")
        }
        if let presented = new.presented, presented != old.presented { cues.append(presented) }
        return cues
    }

    /// The first sentence of a pose: the mood, without the passing activity.
    static func moodPart(_ pose: String) -> String {
        guard let end = pose.firstIndex(of: ".") else { return pose }
        return String(pose[...end])
    }
}

// MARK: Prompt

/// The text a language model gets for a narration. The facts are the whole world it may describe.
enum SceneNarrationPrompt {
    static let instructions = """
        You write audio description for a blind player of a detective game set in a model of an \
        observatory, the way a describer narrates a film. Describe only the facts you are given, in the \
        order a viewer's eye would travel: the shot first, then people, then objects. Use the present \
        tense and plain spoken English. Write two to four short sentences, at most 70 words, with no \
        lists or headings. Never judge anyone: do not say who might be guilty, lying or hiding something. \
        Never add people, objects or events that are not in the facts.
        """

    static let maximumResponseTokens = 160

    static func prompt(for facts: SceneNarrationFacts) -> String {
        "Facts:\n" + facts.factLines.map { "- \($0)" }.joined(separator: "\n") + "\nDescribe this moment."
    }
}
