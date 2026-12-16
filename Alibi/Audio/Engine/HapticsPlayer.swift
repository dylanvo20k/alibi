// Audio/Engine/HapticsPlayer.swift
// Core Haptics patterns paired with the key sounds. Silent on hardware without haptics.
import CoreHaptics
import Foundation

@MainActor
final class HapticsPlayer {
    private var engine: CHHapticEngine?
    private let supported: Bool

    init() {
        supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    }

    func play(_ pattern: HapticPattern) {
        guard supported else { return }
        do {
            let engine = try ensureEngine()
            let player = try engine.makePlayer(with: try CHHapticPattern(events: Self.events(for: pattern), parameters: []))
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            AudioLog.info("haptics error \(error.localizedDescription)")
            self.engine = nil
        }
    }

    private func ensureEngine() throws -> CHHapticEngine {
        if let engine { return engine }
        let made = try CHHapticEngine()
        made.playsHapticsOnly = true
        made.isAutoShutdownEnabled = true
        made.resetHandler = { [weak made] in try? made?.start() }
        try made.start()
        engine = made
        return made
    }

    private static func tap(_ time: Double, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    private static func hum(_ time: Double, duration: Double, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            CHHapticEventParameter(parameterID: .attackTime, value: 0.02),
            CHHapticEventParameter(parameterID: .releaseTime, value: Float(duration * 0.8)),
            CHHapticEventParameter(parameterID: .decayTime, value: Float(duration)),
            CHHapticEventParameter(parameterID: .sustained, value: 0),
        ], relativeTime: time, duration: duration)
    }

    /// The patterns, as plain event lists (timed to the sounds in `SoundLibrary`).
    static func events(for pattern: HapticPattern) -> [CHHapticEvent] {
        switch pattern {
        case .take:
            [tap(0, intensity: 0.75, sharpness: 0.7), hum(0.01, duration: 0.08, intensity: 0.35, sharpness: 0.3),
             tap(0.17, intensity: 0.45, sharpness: 0.9)]
        case .pin:
            [tap(0, intensity: 0.5, sharpness: 0.95)]
        case .lieBreak:
            [tap(0, intensity: 1, sharpness: 0.85), tap(0.09, intensity: 0.8, sharpness: 0.6),
             hum(0.1, duration: 0.6, intensity: 0.55, sharpness: 0.1)]
        case .verdict(.solved):
            [tap(0.3, intensity: 0.4, sharpness: 0.5), tap(0.45, intensity: 0.55, sharpness: 0.6),
             tap(0.6, intensity: 0.7, sharpness: 0.7), hum(0.65, duration: 0.9, intensity: 0.5, sharpness: 0.3)]
        case .verdict(.rightCulpritWeakCase):
            [tap(0.3, intensity: 0.4, sharpness: 0.4), tap(0.65, intensity: 0.35, sharpness: 0.3)]
        case .verdict(.wrongCulprit):
            [hum(0.3, duration: 0.5, intensity: 0.7, sharpness: 0.05), tap(0.3, intensity: 0.8, sharpness: 0.2)]
        }
    }
}
