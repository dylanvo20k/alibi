// Voice/VoiceAudioSession.swift
// The shared audio session while the microphone is open (SF7). The game's audio runs `ambient`, which
// cannot record; for the listening window the session becomes `playAndRecord` (mixing, to the speaker,
// so the score keeps playing quietly), then returns to `ambient`. The audio engine's configuration-change
// handler restarts it after each switch. Owned by DEV; see the contract request in docs/specs/DEV.md.
import AVFAudio
import Foundation

@MainActor enum VoiceAudioSession {
    static func beginRecording() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default,
                                options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
    }

    static func endRecording() {
        let session = AVAudioSession.sharedInstance()
        // Back to what the game's audio uses: mixes with other apps and respects the silent switch.
        try? session.setCategory(.ambient, mode: .default, options: [])
        try? session.setActive(true)
    }
}
