// UI/DarkRooms/DarkRoomsModel.swift
// Dark rooms (decision D26): which rooms of the open case start unlit, and which of them the player has lit.
// The first comes from the case's diorama and is never saved; the second is this game's state and is saved
// with it as the `darkRooms` blob. A save without the blob means nothing is lit yet.
import Foundation
import Observation

@MainActor @Observable final class DarkRoomsModel: GameFeature {
    static let saveKey = "darkRooms"

    struct Saved: Codable, Equatable {
        var lit: [RoomID]
    }

    /// What the open case's diorama says about darkness: the rooms that start unlit, and where things lie.
    struct Staging: Equatable {
        var rooms: [RoomID] = []
        var evidenceRoom: [EvidenceID: RoomID] = [:]
        var containerRoom: [String: RoomID] = [:]
        /// The room of each piece of a torn item: pieces obey dark rooms exactly as items do (D38).
        var pieceRoom: [PieceID: RoomID] = [:]
    }

    /// The rooms whose lamp the player has lit in this game.
    private(set) var lit: Set<RoomID> = []
    /// Rooms made to start dark whatever the diorama says: the debug switch `-AlibiDarkRooms`, and tests.
    /// A room the diorama does not have, or one without a lamp, is ignored.
    var forced: [RoomID] = [] {
        didSet { if forced != oldValue { memo = nil } }
    }

    @ObservationIgnored private var memo: (caseID: String, revision: Int, staging: Staging)?

    init() {
        #if DEBUG
        forced = DarkRoomsSwitch.requested()
        #endif
    }

    // MARK: Reading

    /// The staging for `caseFile`, read once per case from its built diorama.
    func staging(for caseFile: CaseFile?) -> Staging {
        guard let caseFile else { return Staging() }
        if let memo, memo.caseID == caseFile.id, memo.revision == caseFile.meta.revision { return memo.staging }
        var staging = Staging()
        if let blueprint = DioramaCatalog.blueprint(for: caseFile) {
            var rooms = Set(blueprint.darkRooms)
            if !forced.isEmpty {
                let lamps = blueprint.lampRooms
                rooms.formUnion(forced.filter { blueprint.layout.rooms[$0] != nil && lamps.contains($0) })
            }
            if !rooms.isEmpty {
                staging.rooms = blueprint.layout.orderedRooms.filter(rooms.contains)
                staging.evidenceRoom = blueprint.layout.evidenceRoom
                staging.containerRoom = blueprint.layout.containerRoom
                staging.pieceRoom = blueprint.layout.pieceRoom
            }
        }
        memo = (caseFile.id, caseFile.meta.revision, staging)
        return staging
    }

    /// The rooms of the open case that start unlit, in reading order.
    func startDark(in store: GameStore) -> [RoomID] { staging(for: store.caseFile).rooms }

    /// The rooms still dark. Empty once the case is closed: the reveal shows every room lit.
    func dark(in store: GameStore) -> Set<RoomID> {
        guard store.phase == .briefing || store.phase == .investigation else { return [] }
        let rooms = staging(for: store.caseFile).rooms
        return rooms.isEmpty ? [] : Set(rooms).subtracting(lit)
    }

    func isDark(_ room: RoomID, in store: GameStore) -> Bool { dark(in: store).contains(room) }

    /// The dark room that keeps an item or a container out of reach, if any.
    func darkRoom(of target: SceneTarget, in store: GameStore) -> RoomID? {
        let dark = dark(in: store)
        guard !dark.isEmpty else { return nil }
        let staging = staging(for: store.caseFile)
        return DarkRoomsDirector.darkRoom(of: target, dark: dark, evidenceRoom: staging.evidenceRoom,
                                          containerRoom: staging.containerRoom)
    }

    /// The dark room that keeps a piece of a torn item out of reach, if any.
    func darkRoom(of piece: PieceID, in store: GameStore) -> RoomID? {
        let dark = dark(in: store)
        guard !dark.isEmpty, let room = staging(for: store.caseFile).pieceRoom[piece] else { return nil }
        return dark.contains(room) ? room : nil
    }

    /// Titles of the dark rooms that hold something still to be found, by item, as the Sergeant says them.
    func darkRoomTitles(in store: GameStore) -> [EvidenceID: String] {
        let dark = dark(in: store)
        guard !dark.isEmpty, let layout = store.sceneLayout ?? store.caseFile.flatMap(DioramaCatalog.blueprint(for:))?.layout
        else { return [:] }
        return staging(for: store.caseFile).evidenceRoom.reduce(into: [:]) { titles, entry in
            if dark.contains(entry.value) { titles[entry.key] = DetectiveMonologue.roomTitle(entry.value, layout: layout) }
        }
    }

    // MARK: Lighting

    /// Lights the lamp of a dark room. True when it was dark; lighting twice changes nothing.
    @discardableResult
    func light(_ room: RoomID, in store: GameStore) -> Bool {
        guard isDark(room, in: store) else { return false }
        lit.insert(room)
        return true
    }

    // MARK: GameFeature

    func contribute(to input: inout SceneInput, store: GameStore) {
        let rooms = staging(for: input.caseFile).rooms
        guard !rooms.isEmpty else { return }
        input.features.darkRooms = DarkRoomsSceneInput(startDark: rooms, lit: lit)
    }

    func encode() -> Data? {
        guard !lit.isEmpty else { return nil }
        return try? JSONEncoder().encode(Saved(lit: lit.sorted { $0.rawValue < $1.rawValue }))
    }

    func restore(from data: Data?) {
        let saved = data.flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        lit = Set(saved?.lit ?? [])
    }
}

extension GameStore {
    /// Lights the lamp of a dark room (D26) and frames the room. It costs nothing, cannot be undone and is
    /// kept in the save. Lighting a room that is not dark does nothing.
    func lightLamp(in room: RoomID) {
        guard phase == .investigation, state?.verdict == nil, features.darkRooms.light(room, in: self) else { return }
        if !settings.lampLit { settings.lampLit = true }
        focusRoom(room)
        autosave()
    }

    /// True when `target` is an item or a container in a room that is still dark.
    func isInTheDark(_ target: SceneTarget) -> Bool {
        features.darkRooms.darkRoom(of: target, in: self) != nil
    }

    /// True when the piece lies in a room that is still dark.
    func isInTheDark(_ piece: PieceID) -> Bool {
        features.darkRooms.darkRoom(of: piece, in: self) != nil
    }

    /// The first-time line about dark rooms: shown while a room is dark and no lamp has ever been lit.
    var showsDarkRoomsTip: Bool {
        phase == .investigation && !accusationOpen && settings.hints && !settings.lampLit
            && !features.darkRooms.dark(in: self).isEmpty
    }
}

#if DEBUG
/// Debug only: `-AlibiDarkRooms room1,room2` makes those rooms of the opened case start dark, so the mechanic
/// can be played and photographed on any case. For screenshots, once any autoplay or walkthrough has run:
/// `-AlibiDarkRoomsLit room1` lights those rooms, and `-AlibiDarkRoomsFocus` frames something without lighting
/// anything: a room (`boathouse`), a suspect (`suspect:tolley`) or the whole house (`overview`). Either one
/// also begins the investigation of a case still at its briefing (`-AlibiWalk <case> -AlibiWalkStop 0`).
@MainActor enum DarkRoomsSwitch {
    static let key = "AlibiDarkRooms"
    static let litKey = "AlibiDarkRoomsLit"
    static let focusKey = "AlibiDarkRoomsFocus"

    static func requested(_ defaults: UserDefaults = .standard) -> [RoomID] { rooms(defaults.string(forKey: key)) }

    static func rooms(_ list: String?) -> [RoomID] {
        (list ?? "").split(separator: ",").map { RoomID(String($0).trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.rawValue.isEmpty }
    }

    /// Applies the two screenshot switches once the investigation is open.
    static func stage(_ store: GameStore, defaults: UserDefaults = .standard) {
        let lit = rooms(defaults.string(forKey: litKey))
        let focus = defaults.string(forKey: focusKey).flatMap { $0.isEmpty ? nil : $0 }
        guard !lit.isEmpty || focus != nil else { return }
        if store.phase == .briefing { store.beginInvestigation() }
        guard store.phase == .investigation else { return }
        for room in lit { store.lightLamp(in: room) }
        guard let focus else { return }
        if focus == "overview" {
            store.handleSceneTap(.background)
            store.handleSceneTap(.background)
        } else if focus.hasPrefix("suspect:") {
            store.select(SuspectID(rawValue: String(focus.dropFirst("suspect:".count))))
        } else {
            store.focusRoom(RoomID(focus))
        }
    }
}
#endif
