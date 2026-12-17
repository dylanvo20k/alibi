// Voice/VoicePermissionsLive.swift
// The permissions SF7 needs. `SpeechAnalyzer` transcribes on the device and needs the microphone alone;
// the fallback recogniser (`SFSpeechRecognizer`, used where the analyzer has no model) also needs speech
// recognition. Reading a status never prompts. Owned by DEV.
import AVFAudio
import Foundation
import Speech

@MainActor final class LiveVoicePermissions: VoicePermissions {
    func status(includingSpeech: Bool) -> VoicePermissionStatus {
        let microphone: VoicePermissionStatus = switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        default: .undetermined
        }
        guard includingSpeech, microphone == .granted else { return microphone }
        return switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: .granted
        case .notDetermined: .undetermined
        default: .denied
        }
    }

    /// Shows the system prompts (only from `VoiceModel.setEnabled(true)`): the microphone, then, for the
    /// fallback recogniser, speech recognition.
    func request(includingSpeech: Bool) async -> Bool {
        guard await AVAudioApplication.requestRecordPermission() else { return false }
        guard includingSpeech else { return true }
        return await Self.requestSpeech()
    }

    /// The callback arrives on a background queue, so the continuation is resumed outside the main actor.
    nonisolated private static func requestSpeech() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
}
