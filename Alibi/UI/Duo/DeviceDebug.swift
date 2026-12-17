// UI/Duo/DeviceDebug.swift
// Debug launch arguments for SF6 and SF7, so every state can be reached on a simulator, which cannot fold
// and has no microphone of its own. All inert in Release. Owned by DEV; listed in docs/specs/DEV.md.
import Foundation

@MainActor enum DeviceDebug {
    /// `-AlibiHinge closed | half:<degrees> | open`: a pretend hinge reading (real readings are ignored).
    static var pinnedHinge: HingeReading? {
        #if DEBUG
        guard let value = UserDefaults.standard.string(forKey: "AlibiHinge") else { return nil }
        return parseHinge(value)
        #else
        return nil
        #endif
    }

    static var pinsHinge: Bool { pinnedHinge != nil }

    static var voiceSettingsDemo: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "AlibiVoiceSettingsDemo")
        #else
        false
        #endif
    }

    nonisolated static func parseHinge(_ value: String) -> HingeReading? {
        switch value {
        case "closed": return HingeReading(status: .closed, degrees: 0)
        case "open": return HingeReading(status: .fullyOpen, degrees: 180)
        default:
            let parts = value.split(separator: ":")
            guard parts.count == 2, parts[0] == "half", let degrees = Double(parts[1]) else { return nil }
            return HingeReading(status: .partiallyOpen, degrees: degrees)
        }
    }

    #if DEBUG
    static func apply(to device: DeviceModel) {
        let defaults = UserDefaults.standard
        if let hinge = pinnedHinge { device.hingeChanged(hinge) }
        if defaults.object(forKey: "AlibiOpening") != nil {
            device.pinnedOpening = Float(min(max(defaults.double(forKey: "AlibiOpening"), 0), 1))
        }
        if let suspect = defaults.string(forKey: "AlibiDropDemo") {
            device.beginDrag(UUID())
            device.hover(.suspect(SuspectID(rawValue: suspect)))
        }
    }

    /// `-AlibiVoiceDemo YES` (with `-AlibiVoiceQuestions YES` and usually `-AlibiVoiceInput <file>`): once
    /// the investigation is open, questions the first suspect out loud and sends what was heard, through
    /// the same model calls the button makes. Prints `ALIBI_VOICE` lines for scripts.
    static func runVoiceDemo(_ store: GameStore) async {
        guard UserDefaults.standard.bool(forKey: "AlibiVoiceDemo") else { return }
        let voice = store.features.voice
        for _ in 0..<600 where !(store.phase == .investigation && voice.showsButton) {
            try? await Task.sleep(for: .milliseconds(200))
        }
        print("ALIBI_VOICE ready=\(voice.showsButton) availability=\(voice.availability)")
        guard voice.showsButton, let suspect = store.caseFile?.suspects.first?.id else { return }
        if store.selectedSuspect != suspect { store.select(suspect) }
        try? await Task.sleep(for: .seconds(1))
        let started = ContinuousClock.now
        voice.begin(typed: store.draft, vocabulary: VoiceVocabulary.terms(for: store.caseFile), limit: GameStore.draftLimit) {
            store.draft = $0
        }
        // Listen until the words stop changing for a while (the file has ended), like letting go.
        var last = "", quiet = 0
        while quiet < 12, ContinuousClock.now - started < .seconds(20) {
            try? await Task.sleep(for: .milliseconds(250))
            let now = voice.transcript.text
            if now == last, !now.isEmpty { quiet += 1 } else { quiet = 0 }
            last = now
            if voice.state == .idle, voice.failure != nil { break }
        }
        let heard = await voice.finish()
        print("ALIBI_VOICE heard=\"\(heard)\" draft=\"\(store.draft)\" failure=\(String(describing: voice.failure)) "
              + "ms=\((ContinuousClock.now - started).components.seconds * 1000)")
        if UserDefaults.standard.bool(forKey: "AlibiVoiceDemoSend"), !heard.isEmpty { store.send() }
    }
    #endif
}
