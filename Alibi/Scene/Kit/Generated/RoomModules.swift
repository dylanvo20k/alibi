// Scene/Kit/Generated/RoomModules.swift
// Room modules for generated dioramas (PLAN-GAME 4.6, SF5): a room's furniture and lamp plus named anchors
// where a figure, items, the prize and a hiding container can go. A generated case picks one module per room
// by archetype; a module harvested from a hand-built diorama (by exact room ID) wins over the archetype.
// Room space as in `RoomBuilder`: x across the room, z from the back wall (-2.35) to the front (2.5).
// Everything here stays inside x -1.3...1.3, so a module fits any column 3 m wide or more.
import Foundation
import simd

struct RoomModule: Sendable {
    /// The room family ("office", "hall" ...) or nil for a module that only fits `roomID`.
    var archetype: String?
    /// An exact room this module was harvested from; wins over the archetype.
    var roomID: String?
    var props: [PropPlacement] = []
    var lamp: LampPlacement?
    var shell = ShellSpec()
    /// "figure", "figure2", "evidence0"..., "prize", "hide".
    var anchors: [String: SIMD3<Float>]

    var evidenceAnchors: [SIMD3<Float>] {
        (0..<8).compactMap { anchors["evidence\($0)"] }
    }

    func room(id: RoomID, title: String, column: Int, storey: Int) -> RoomSpec {
        RoomSpec(id: id, title: title, column: column, storey: storey, shell: shell, props: props, lamp: lamp,
                 anchors: anchors)
    }
}

enum RoomModuleLibrary {
    /// Half the narrowest interior a module may assume.
    static let halfWidth: Float = 1.3
    static let floor: Float = 0
    static let lampIntensity: Float = 9_000

    static let archetypes = ["hall", "gallery", "office", "store", "shop", "corridor", "workshop", "vault", "cabin", "lodge", "van"]

    /// Every archetype module, then any harvested from authored dioramas.
    static func modules(harvestedFrom specs: [DioramaSpec] = []) -> [RoomModule] {
        archetypes.compactMap(archetype) + harvest(specs)
    }

    /// The module for a room: the exact-ID module if one exists, else the archetype's.
    static func module(for room: String, archetype: String, in modules: [RoomModule]) -> RoomModule? {
        modules.first { $0.roomID == room } ?? modules.first { $0.archetype == archetype }
    }

    /// Rooms of authored dioramas that carry the anchors a generated case needs (a figure and two items).
    static func harvest(_ specs: [DioramaSpec]) -> [RoomModule] {
        specs.flatMap(\.wings).flatMap(\.rooms).compactMap { room in
            guard room.anchors["figure"] != nil, room.anchors["evidence0"] != nil, room.anchors["evidence1"] != nil,
                  room.anchors.values.allSatisfy({ abs($0.x) <= halfWidth })
            else { return nil }
            return RoomModule(archetype: nil, roomID: room.id.rawValue, props: room.props, lamp: room.lamp,
                              shell: room.shell, anchors: room.anchors)
        }
    }

    // MARK: Archetypes

    static func archetype(_ name: String) -> RoomModule? {
        let back = RoomBuilder.backFace
        let window = RoomBuilder.Opening(center: 0.6, bottom: 1.15, width: 0.62, height: 1.2)
        switch name {
        case "hall":
            let counter = SIMD3<Float>(-0.85, 0, -1.4)
            return RoomModule(archetype: name, props: [
                PropPlacement(parts: PropBuilder.galaTable(), at: [0.85, 0, -1.0]),
                PropPlacement(parts: PropBuilder.counter(), at: counter),
                PropPlacement(parts: PropBuilder.coatRack(width: 1.1), at: [-0.75, 0, back]),
            ], lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.7, shadeRadius: 0.3),
                                   at: [0.1, 0, -0.2], intensity: lampIntensity),
            shell: ShellSpec(leftWall: true, backOpenings: []),
            anchors: ["figure": [0.25, 0, 0.55], "figure2": [-0.75, 0, 1.15],
                      "evidence0": counter + [0.3, PropBuilder.counterTop, 0.04],
                      "evidence1": counter + [-0.3, PropBuilder.counterTop, 0.02],
                      "evidence2": [1.0, 0, 0.95], "hide": [1.0, 0, 1.25]])
        case "gallery":
            let stand = SIMD3<Float>(0.15, PropBuilder.rugTop, -0.4)
            return RoomModule(archetype: name, props: [
                PropPlacement(parts: PropBuilder.rug(radius: 0.95), at: [stand.x, 0, stand.z]),
                PropPlacement(parts: PropBuilder.velvetRope(radius: 0.8), at: stand),
                PropPlacement(parts: PropBuilder.lectern(), at: [-1.05, 0, -1.5], yawDegrees: 20),
                PropPlacement(parts: PropBuilder.window(width: window.width, height: window.height),
                              at: [-0.7, window.bottom + window.height / 2, back - 0.075]),
            ], lamp: LampPlacement(lamp: PropBuilder.floorLamp(), at: [1.1, 0, -1.9], intensity: lampIntensity),
            shell: ShellSpec(leftWall: true, backOpenings: [RoomBuilder.Opening(center: -0.7, bottom: 1.15, width: 0.62, height: 1.2)]),
            anchors: ["figure": [-0.95, 0, 0.55], "figure2": [0.95, 0, 1.1], "evidence0": stand,
                      "prize": stand + PropBuilder.displayCaseGlass.center,
                      "evidence1": [-1.05, 1.2, -1.45], "evidence2": [0.95, 0, 0.6], "hide": [-1.0, 0, 1.3]])
        case "office", "workshop":
            let desk = SIMD3<Float>(0.35, 0, -0.55)
            var props = [
                PropPlacement(parts: PropBuilder.desk(), at: desk),
                PropPlacement(parts: PropBuilder.chair(), at: desk + [0.05, 0, -0.75], yawDegrees: 8),
            ]
            if name == "office" {
                props.append(PropPlacement(parts: PropBuilder.bookcase(width: 1.2, height: 2.3, seed: 17), at: [-0.65, 0, back]))
            } else {
                props.append(PropPlacement(parts: PropBuilder.chartBin(), at: [-1.0, 0, -1.6]))
                props.append(PropPlacement(parts: PropBuilder.bench(width: 0.9), at: [-0.75, 0, -1.95]))
            }
            return RoomModule(archetype: name, props: props,
                              lamp: LampPlacement(lamp: PropBuilder.deskLamp(), at: desk + [-0.45, PropBuilder.deskTop, 0.05],
                                                  yawDegrees: 30, intensity: lampIntensity),
                              shell: ShellSpec(leftWall: true),
                              anchors: ["figure": [-0.55, 0, 0.6], "figure2": [0.9, 0, 1.2],
                                        "evidence0": desk + [0.22, PropBuilder.deskTop + 0.01, 0.06],
                                        "evidence1": desk + [-0.2, PropBuilder.deskTop + 0.01, 0.1],
                                        "evidence2": [0.95, 0, 0.55], "hide": [-1.0, 0, 0.95]])
        case "store", "van":
            let counter = SIMD3<Float>(0.6, 0, -0.9)
            var props = [
                PropPlacement(parts: PropBuilder.bookcase(width: 1.1, height: 2.2, seed: name == "store" ? 5 : 23), at: [-0.7, 0, back]),
                PropPlacement(parts: PropBuilder.counter(width: 1.1), at: counter),
            ]
            if name == "van" { props.append(PropPlacement(parts: PropBuilder.chartBin(), at: [1.05, 0, 0.9])) }
            return RoomModule(archetype: name, props: props,
                              lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [0.6, 2.05, back], intensity: lampIntensity),
                              shell: ShellSpec(leftWall: true),
                              anchors: ["figure": [-0.35, 0, 0.6], "figure2": [0.95, 0, 1.25],
                                        "evidence0": counter + [0.25, PropBuilder.counterTop, 0.03],
                                        "evidence1": counter + [-0.25, PropBuilder.counterTop, 0.02],
                                        "evidence2": [-0.95, 0, 0.3], "hide": [-1.0, 0, 1.2]])
        case "shop":
            let till = SIMD3<Float>(0.35, 0, -0.35)
            return RoomModule(archetype: name, props: [
                PropPlacement(parts: PropBuilder.shutter(width: 1.6), at: [-0.35, 0, back]),
                PropPlacement(parts: PropBuilder.tillCounter(), at: till),
                PropPlacement(parts: PropBuilder.postcardRack(), at: [-1.0, 0, 0.85]),
            ], lamp: LampPlacement(lamp: PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.75), at: [0.15, 0, -0.2],
                                   intensity: lampIntensity),
            shell: ShellSpec(leftWall: true),
            anchors: ["figure": [-0.45, 0, 0.35], "figure2": [0.9, 0, 1.2],
                      "evidence0": till + [0.3, PropBuilder.counterTop, 0.04],
                      "evidence1": till + [-0.2, PropBuilder.counterTop, 0.03],
                      "evidence2": [1.0, 0, 0.6], "hide": [-0.9, 0, -1.6]])
        case "corridor":
            return RoomModule(archetype: name, props: [
                PropPlacement(parts: PropBuilder.bench(width: 1.0), at: [-0.45, 0, -1.92]),
                PropPlacement(parts: PropBuilder.clock(), at: [0.55, 1.95, back]),
            ], lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [-1.0, 2.05, back], intensity: lampIntensity),
            shell: ShellSpec(leftWall: true),
            anchors: ["figure": [0.3, 0, 0.5], "figure2": [-0.8, 0, 1.15], "evidence0": [-0.45, 0.47, -1.9],
                      "evidence1": [0.95, 0, 0.9], "evidence2": [-1.0, 0, 0.2], "hide": [1.0, 0, -1.6]])
        case "vault", "lodge":
            let cabinet = SIMD3<Float>(-0.75, 0, -1.45)
            var props = [PropPlacement(parts: PropBuilder.keyCabinet(), at: cabinet)]
            if name == "vault" {
                props.append(PropPlacement(parts: PropBuilder.bookcase(width: 1.0, height: 2.2, seed: 41), at: [0.75, 0, back]))
            } else {
                props.append(PropPlacement(parts: PropBuilder.chair(), at: [0.5, 0, -1.1], yawDegrees: -10))
            }
            return RoomModule(archetype: name, props: props,
                              lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [0.1, 2.05, back], intensity: lampIntensity),
                              shell: ShellSpec(leftWall: true),
                              anchors: ["figure": [0.05, 0, 0.75], "figure2": [1.0, 0, 1.25],
                                        "evidence0": cabinet + [0, PropBuilder.cabinetTop, 0],
                                        "evidence1": [0.95, 0, 0.35], "evidence2": [-1.05, 0, 0.6], "hide": [0.9, 0, -0.9]])
        case "cabin":
            let table = SIMD3<Float>(0.6, 0, -1.4)
            return RoomModule(archetype: name, props: [
                PropPlacement(parts: PropBuilder.bench(width: 1.2), at: [-0.6, 0, -1.9]),
                PropPlacement(parts: PropBuilder.counter(width: 1.0, depth: 0.5), at: table),
                PropPlacement(parts: PropBuilder.window(width: 0.62, height: 1.1), at: [0.6, 1.75, back - 0.075]),
            ], lamp: LampPlacement(lamp: PropBuilder.sconce(), at: [-0.6, 2.05, back], intensity: lampIntensity),
            shell: ShellSpec(leftWall: true, backOpenings: [RoomBuilder.Opening(center: 0.6, bottom: 1.2, width: 0.62, height: 1.1)]),
            anchors: ["figure": [-0.3, 0, 0.55], "figure2": [0.95, 0, 1.2],
                      "evidence0": table + [0.2, PropBuilder.counterTop, 0.03],
                      "evidence1": table + [-0.25, PropBuilder.counterTop, 0.02],
                      "evidence2": [-1.0, 0, 0.7], "hide": [-1.0, 0, 1.3]])
        default:
            return nil
        }
    }
}
