// Engine/Generator/LocationTemplate.swift
// A location a cold case can happen in (PLAN-GAME SF5): its rooms, the figures' slots, the places every story
// needs (where the prize stands, where it can be hidden, the alibi rooms, the access item and its log, the
// movement record) and the location's own pools (events, prizes, decoys). Data, in
// `Resources/Templates/template-<id>.json`; the shared pools are in `template-pools.json`.
import Foundation

struct LocationTemplate: Codable, Sendable, Identifiable {
    enum Pronoun: String, Codable, Sendable { case she, he }

    struct Room: Codable, Sendable {
        var id: String
        var title: String                 // "Dome Room"
        var phrase: String                // "the Dome Room", as it reads mid-sentence
        var archetype: String             // the room-module family (`RoomModuleLibrary`)
        var tone: CaseAudio.RoomTone
    }

    /// A clue that lives in a room. `form` is an `EvidenceForm` raw value (Scene); kept as a string here.
    struct Item: Codable, Sendable {
        var id: String
        var title: String
        var room: String
        var form: String
        var detail: String = ""
    }

    /// One figure of the diorama. Its look is fixed by the slot, so its pronoun is too.
    struct Slot: Codable, Sendable {
        var id: String                    // the suspect ID
        var room: String                  // where the figure stands
        var pronoun: Pronoun
        var isStaff: Bool
        var isKeyholder: Bool
        var honorific: String?            // "Dr." for the senior scholar; nil uses the first name or Mr./Ms.
        var roles: [String]
        var voice: CaseAudio.VoiceTag
        var walk: String                  // as a witness: "did my round of the ground floor"
        var wait: String                  // as a herring's cover: "by the front doors, greeting the guests"
    }

    struct Access: Codable, Sendable {
        var item: String                  // "master key"
        var place: String                 // "the key cabinet"
        var label: String                 // topic label
        var keywords: [String]
        var log: Item                     // detail: "{item} signed out at {out} and returned at {back}. Initials: {initials}"
    }

    struct Alibi: Codable, Sendable {
        var room: String
        var label: String                 // topic label
        var keywords: [String]
        var closer: String                // "a volunteer counts the till and closes the gift shop"
        var dark: String                  // what the witness saw: "the lights were off and the shutter was down"
        var activities: [String]          // the culprit's cover: "counting the postcard stock"
        var record: Item                  // detail may use {closed}
    }

    struct Movement: Codable, Sendable {
        var place: String                 // "the coat check"
        var label: String
        var keywords: [String]
        var record: Item                  // detail may use {number}, {herring}, {thing}, {time}
    }

    struct Hiding: Codable, Sendable {
        var room: String
        var container: String             // `OpeningSpec.id` in the generated diorama
        var title: String                 // "the star-chart box"
        var phrase: String                // "in a box of star charts in the archive"
        var keywords: [String]
    }

    struct Event: Codable, Sendable {
        var name: String                  // "Comet Night gala"
        var moment: String                // "toast", the moment everyone gathers at the prize
        var keywords: [String]
    }

    struct Prize: Codable, Sendable {
        var title: String                 // "The Meridian Lens"
        var short: String                 // "lens"
        var description: String           // "a brass telescope lens ground in 1838"
        var lore: String                  // "was ground for the observatory's first telescope"
        var keywords: [String]
    }

    var id: String
    var location: String                  // "Pinecrest Observatory"
    var theme: String                     // a `PaletteTheme` raw value
    /// A hand-built scene that stages this template today ("halley-lens"); nil when it needs the generated diorama.
    var stagedOn: String?
    var clockStart: Int                   // minutes after midnight that `Fact.minute` counts from
    var rooms: [Room]
    var gatheringRoom: String
    var corridorRoom: String
    var prizeRoom: String
    var stand: Item                       // the prize's home, also a clue
    var standLabel: String
    var standKeywords: [String]
    var access: Access
    var alibis: [Alibi]
    var movement: Movement
    var motiveRecord: Item                // title and detail come from the motive
    var hidings: [Hiding]
    var secretRooms: [String]
    var slots: [Slot]
    var events: [Event]
    var prizes: [Prize]
    var decoys: [Item]

    func room(_ id: String) -> Room? { rooms.first { $0.id == id } }

    /// Cross-reference problems; empty means the template is usable.
    func problems() -> [String] {
        var problems: [String] = []
        let ids = Set(rooms.map(\.id))
        func need(_ room: String, _ what: String) {
            if !ids.contains(room) { problems.append("\(id): \(what) room '\(room)' is not a room") }
        }
        if rooms.isEmpty || rooms.count > 6 { problems.append("\(id): needs 1 to 6 rooms, has \(rooms.count)") }
        if Set(rooms.map(\.id)).count != rooms.count { problems.append("\(id): duplicate room ids") }
        need(gatheringRoom, "gathering")
        need(corridorRoom, "corridor")
        need(prizeRoom, "prize")
        need(stand.room, "stand")
        need(access.log.room, "access log")
        need(movement.record.room, "movement record")
        need(motiveRecord.room, "motive record")
        alibis.forEach { need($0.room, "alibi"); need($0.record.room, "alibi record") }
        hidings.forEach { need($0.room, "hiding") }
        secretRooms.forEach { need($0, "secret") }
        slots.forEach { need($0.room, "slot \($0.id)") }
        decoys.forEach { need($0.room, "decoy \($0.id)") }
        if !(3...4).contains(slots.count) { problems.append("\(id): needs 3 or 4 slots") }
        if slots.filter(\.isKeyholder).count != 1 { problems.append("\(id): needs exactly one keyholder") }
        if alibis.isEmpty || hidings.isEmpty || events.isEmpty || prizes.isEmpty || secretRooms.isEmpty {
            problems.append("\(id): every pool needs at least one entry")
        }
        for alibi in alibis where alibi.activities.isEmpty { problems.append("\(id): alibi \(alibi.room) has no activities") }
        let itemIDs = [stand.id, access.log.id, movement.record.id, motiveRecord.id] + alibis.map(\.record.id) + decoys.map(\.id)
        let fixed = [stand.id, access.log.id, movement.record.id, motiveRecord.id] + decoys.map(\.id)
        if Set(fixed).count != fixed.count { problems.append("\(id): duplicate item ids") }
        if alibis.contains(where: { fixed.contains($0.record.id) }) { problems.append("\(id): an alibi record reuses an item id") }
        if itemIDs.contains(where: \.isEmpty) { problems.append("\(id): empty item id") }
        if secretRooms.contains(prizeRoom) { problems.append("\(id): the prize room cannot be a secret room") }
        return problems
    }
}

/// Text shared by every location: names, personas, motives, errands, secrets.
struct ColdCasePools: Codable, Sendable {
    struct Names: Codable, Sendable {
        var she: [String]
        var he: [String]
        var family: [String]
    }

    struct PersonaSeed: Codable, Sendable {
        var voice: String
        var demeanor: String
        var openers: [String]
        var dontKnow: String
        var deflect: String
        var noEffect: String
        var temperament: Temperament
    }

    /// Placeholders: {prize} ("the Meridian Lens"), {Prize}, {short}, {location}, {culprit}, {call}.
    struct Motive: Codable, Sendable {
        var label: String                 // topic label
        var keywords: [String]
        var fact: String                  // ground truth
        var recordTitle: String
        var recordDetail: String
        var reason: String                // the solution's motive line
        var view: String                  // the culprit's own truthful statement
        var rumor: String                 // what the others heard
        var purpose: String               // "to keep it from the sale", ends the narrative
        var closing: String               // the culprit's last words in the hiding admission
    }

    struct Errand: Codable, Sendable {
        var verb: String                  // "sketch"
        var thing: String                 // "sketchbook"
        var why: String                   // "for a catalogue drawing"
    }

    /// Placeholders: {room} (the secret room's phrase), {name}, {time}.
    struct Secret: Codable, Sendable {
        var label: String
        var keywords: [String]
        var activity: String              // "making a private telephone call"
        var deflection: String
        var admission: String
        var sighting: String              // "{name} on the telephone in {room}"
    }

    var names: Names
    var personas: [PersonaSeed]
    var motives: [Motive]
    var errands: [Errand]
    var secrets: [Secret]
}

/// Loads the bundled templates and pools. XcodeGen flattens resources into the bundle root, hence the prefix.
enum TemplateLibrary {
    static let filePrefix = "template-"
    static let poolsName = "pools"
    /// The five locations, in campaign order.
    static let ids = ["observatory", "sleeper", "theatre", "glasshouse", "auction"]

    enum LoadError: Error, Equatable { case missing(String) }

    static func url(_ name: String, in bundle: Bundle) -> URL? {
        bundle.url(forResource: filePrefix + name, withExtension: "json", subdirectory: "Templates")
            ?? bundle.url(forResource: filePrefix + name, withExtension: "json")
    }

    static func template(_ id: String, bundle: Bundle = .main) throws -> LocationTemplate {
        guard let url = url(id, in: bundle) else { throw LoadError.missing(id) }
        return try JSONDecoder().decode(LocationTemplate.self, from: Data(contentsOf: url))
    }

    static func templates(bundle: Bundle = .main) throws -> [LocationTemplate] {
        try ids.map { try template($0, bundle: bundle) }
    }

    static func pools(bundle: Bundle = .main) throws -> ColdCasePools {
        guard let url = url(poolsName, in: bundle) else { throw LoadError.missing(poolsName) }
        return try JSONDecoder().decode(ColdCasePools.self, from: Data(contentsOf: url))
    }
}
