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
        await FaceToFaceDemo.runIfRequested(store, pause: pause)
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

/// Debug only: `-AlibiFaceToFaceDemo <stage>` asks Theo Park about the stairs, pins his answer and brings him
/// face to face with Marcus Bell, then holds the scene at `<stage>` (`crossing`, `facing` or `aside`;
/// `play` runs it through). Use with `-AlibiAutoplay overview` (or later).
@MainActor
enum FaceToFaceDemo {
    static let argument = "-AlibiFaceToFaceDemo"

    static func requestedStage(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.lastIndex(of: argument), index + 1 < arguments.count else { return nil }
        return arguments[index + 1].lowercased()
    }

    static func runIfRequested(_ store: GameStore, pause: Duration) async {
        guard let stage = requestedStage(), store.phase == .investigation else { return }
        let park = SuspectID(rawValue: "park"), bell = SuspectID(rawValue: "bell")
        store.handleSceneTap(.suspect(park))
        try? await Task.sleep(for: pause)
        store.draft = "Did you see anyone on the stairs?"
        store.send()
        await store.activeTurn?.value
        guard let reply = store.transcript(for: park).last(where: { $0.reply?.isPinnable == true }) else { return }
        store.pin(messageID: reply.id)
        guard let entry = store.statementEntries.last else { return }
        try? await Task.sleep(for: pause)
        let model = store.features.faceToFace
        let long = Duration.seconds(600)
        switch stage {
        case "crossing": model.timing.crossing = long
        case "facing": model.timing.caughtBeat = long; model.timing.held = long
        case "aside": model.timing.readBase = long; model.timing.readCap = long
        default: break
        }
        model.confront(bell, with: entry, in: store)
    }
}
#endif
