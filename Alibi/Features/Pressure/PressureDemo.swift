// Features/Pressure/PressureDemo.swift
#if DEBUG
import Foundation

/// Debug only: `-AlibiPressureDemo press` or `-AlibiPressureDemo charm` asks Dr. Vance a few questions in
/// that tone after any `-AlibiAutoplay` steps, so the meter, the voice and the posture can be seen
/// without typing. Use with `-AlibiAutoplay overview` (or later).
@MainActor
enum PressureDemo {
    static let argument = "-AlibiPressureDemo"

    static let press = [
        "Where were you after the toast? And don't lie to me.",
        "You're lying. You took the lens, admit it.",
        "Last chance. Tell me about the gift shop or I'll have you arrested.",
    ]

    static let charm = [
        "Thank you for your time. How was the toast?",
        "That must have been hard tonight. Take your time: where were you after the toast?",
        "I appreciate it. Could you tell me about the sale, please?",
    ]

    static func requestedScript(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> [String]? {
        guard let index = arguments.lastIndex(of: argument), index + 1 < arguments.count else { return nil }
        switch arguments[index + 1].lowercased() {
        case "press": return press
        case "charm": return charm
        default: return nil
        }
    }

    static func runIfRequested(_ store: GameStore, pause: Duration = .milliseconds(700)) async {
        guard let script = requestedScript(), store.phase == .investigation else { return }
        store.handleSceneTap(.suspect(SuspectID(rawValue: "vance")))
        for line in script {
            try? await Task.sleep(for: pause)
            store.draft = line
            store.send()
            await store.activeTurn?.value
        }
    }
}
#endif
