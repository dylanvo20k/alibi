// Scene/Stage/TrophyShelfStage.swift
// Shows earned trophies on the plinth shelf and frames the shelf for the trophy room. Takes plain keys.
import Foundation
import RealityKit
import simd

@MainActor enum TrophyShelfStage {
    /// Keys shown last time, so a newly earned trophy can rise into place.
    private static var shown: Set<String>?

    /// Enables the trophy nodes whose keys are earned and hides the rest. Returns false until the stage exists.
    @discardableResult
    static func apply(earned: Set<String>, allKeys: [String], animated: Bool) -> Bool {
        guard let coordinator = StageCache.coordinator else { return false }
        let root = coordinator.realized.root
        let previous = shown
        let reduceMotion = coordinator.options.reduceMotion || coordinator.options.frozen
        for key in allKeys {
            guard let entity = root.findEntity(named: TrophyShelf.nodeName(key)) else { continue }
            let isEarned = earned.contains(key)
            let isNew = isEarned && previous != nil && previous?.contains(key) == false
            entity.isEnabled = isEarned
            guard isEarned else { continue }
            var rest = entity.transform
            rest.scale = .one
            rest.translation.y = TrophyShelf.trophyBaseY
            if isNew, animated, !reduceMotion {
                // Rise from the pedestal, small, then settle at full size.
                var start = rest
                start.scale = .init(repeating: 0.05)
                start.translation.y = TrophyShelf.trophyBaseY - 0.02
                entity.transform = start
                entity.move(to: rest, relativeTo: entity.parent, duration: 0.9, timingFunction: .easeOut)
            } else {
                entity.transform = rest
            }
        }
        shown = earned
        return true
    }

    /// Frames the shelf (true) or returns the camera to the game's shot (false).
    @discardableResult
    static func focus(_ on: Bool, slotCount: Int, coveredBottom: Float) -> Bool {
        guard let coordinator = StageCache.coordinator, let snapshot = coordinator.snapshot else { return false }
        if on {
            let box = TrophyShelf.bounds(slotCount: slotCount)
            coordinator.shotOverride = { aspect, covered in
                var c = covered
                c.bottom = max(c.bottom, coveredBottom)
                return ShotPlanner.frame([box], yaw: ShotPlanner.radians(-12), pitch: ShotPlanner.radians(9), fov: 30,
                                         aspect: aspect, covered: c)
            }
        } else {
            guard coordinator.shotOverride != nil else { return true }
            coordinator.shotOverride = nil
        }
        coordinator.camera.go(to: coordinator.shot(for: snapshot), cut: coordinator.options.frozen)
        return true
    }
}
