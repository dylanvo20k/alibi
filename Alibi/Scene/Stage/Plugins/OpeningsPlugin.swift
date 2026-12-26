// Scene/Stage/Plugins/OpeningsPlugin.swift
// Lids, drawers and doors (PLAN-GAME 4.6). A container stands open while it is in `SceneSnapshot.opened`; the
// prize's hiding container also opens for the reveal. Evidence concealed in a container is hidden, and cannot be
// tapped, until its container opens. Owned by KIT.
import Foundation
import RealityKit
import simd

@MainActor final class OpeningsPlugin: StagePlugin {
    /// How long a lid takes to swing.
    static let duration: Double = 0.5

    private var openings: [String: Entity] = [:]
    private var rest: [String: Transform] = [:]
    private var open: [String: Transform] = [:]
    private var concealed: [String: [Entity]] = [:]
    private var hidingContainer = ""
    /// The open state last applied, so the replay may move the hiding lid without the plugin fighting it.
    private(set) var applied: [String: Bool] = [:]

    func attach(to scene: RealizedScene, layout: SceneLayout) {
        openings = scene.openings
        hidingContainer = layout.hidingContainer
        for (id, entity) in openings {
            rest[id] = entity.transform
            // The builder leaves the open pose beside the moving part as a marker node.
            let marker = entity.parent?.children.first { $0.name == DioramaBuilder.openPoseName(id) }
            open[id] = marker?.transform ?? Self.fallbackOpen(rest: entity.transform)
        }
        for (evidence, container) in layout.evidenceContainer {
            if let entity = scene.interactables[.evidence(evidence)] { concealed[container, default: []].append(entity) }
        }
        // A concealed piece of a torn item is hidden with its container, exactly as an item is (D38).
        for (piece, container) in layout.pieceContainer {
            if let entity = scene.interactables[.piece(piece)] { concealed[container, default: []].append(entity) }
        }
    }

    func apply(old: SceneSnapshot?, new: SceneSnapshot, options: StageOptions) {
        let cut = old == nil || options.frozen || options.reduceMotion
        for (id, entity) in openings.sorted(by: { $0.key < $1.key }) {
            let isOpen = Self.isOpen(id, in: new, hidingContainer: hidingContainer)
            for item in concealed[id] ?? [] { item.isEnabled = isOpen }
            guard applied[id] != isOpen, let target = isOpen ? open[id] : rest[id] else { continue }
            applied[id] = isOpen
            if cut {
                entity.transform = target
            } else {
                entity.move(to: target, relativeTo: entity.parent, duration: Self.duration, timingFunction: .easeInOut)
            }
        }
    }

    func update(deltaTime: Float) {}

    /// Pure: whether a container stands open in a snapshot.
    nonisolated static func isOpen(_ id: String, in snapshot: SceneSnapshot, hidingContainer: String) -> Bool {
        if snapshot.opened.contains(id) { return true }
        guard id == hidingContainer, !id.isEmpty else { return false }
        if snapshot.prize != .hidden { return true }
        if case .reveal(let beat) = snapshot.focus { return beat.rawValue >= RevealBeat.hidingPlace.rawValue }
        return false
    }

    /// Without a marker (a hand-made blueprint): lift and tip back like a lid.
    nonisolated static func fallbackOpen(rest: Transform) -> Transform {
        var t = rest
        t.translation.y += 0.18
        t.rotation = rest.rotation * simd_quatf(angle: -0.9, axis: [1, 0, 0])
        return t
    }
}
