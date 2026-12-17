// Scene/Stage/StageDebug.swift
import Foundation
import os

/// Launch-argument scene states for screenshots, readiness and diagnostics log lines.
/// Everything here is inert in Release builds (`Launch.current` is empty, `emit` is silent).
@MainActor enum StageDebug {
    struct Launch: Equatable, Sendable {
        /// `-AlibiScene <state>`
        var scene: String?
        /// `-AlibiSceneFreeze YES`
        var freeze = false
        /// `-AlibiForceLayout split|stacked`
        var forceLayout: String?
        /// `-AlibiTapMode entity` (spike comparison)
        var tapMode: String?
        /// `-AlibiStageIBL NO` turns the generated ambient fill off (spike comparison).
        var imageBasedLight = true

        static let current: Launch = {
            #if DEBUG
            return parse(UserDefaults.standard)
            #else
            return Launch()
            #endif
        }()

        static func parse(_ defaults: UserDefaults) -> Launch {
            var launch = Launch()
            launch.scene = defaults.string(forKey: "AlibiScene").flatMap { $0.isEmpty ? nil : $0 }
            launch.freeze = defaults.bool(forKey: "AlibiSceneFreeze")
            launch.forceLayout = defaults.string(forKey: "AlibiForceLayout")
            launch.tapMode = defaults.string(forKey: "AlibiTapMode")
            if defaults.object(forKey: "AlibiStageIBL") != nil {
                launch.imageBasedLight = defaults.bool(forKey: "AlibiStageIBL")
            }
            return launch
        }
    }

    struct Counters {
        /// Number of stage coordinators built. Stays 1 across phase and fold changes.
        var stageBuilds = 0
        var rootIdentity: ObjectIdentifier?
        var caughtBeats = 0
    }

    static var counters = Counters()
    private static var warned: Set<String> = []
    private static let logger = Logger(subsystem: "com.dylanvo20k.alibi", category: "stage")

    static func emit(_ line: String) {
        #if DEBUG
        print(line)
        fflush(stdout)
        logger.log("\(line, privacy: .public)")
        #endif
    }

    static func warnOnce(_ message: String) {
        guard warned.insert(message).inserted else { return }
        emit("ALIBI_STAGE_WARN \(message)")
    }

    static func describe(_ target: SceneTarget) -> String {
        switch target {
        case .room(let r): return "room:\(r.rawValue)"
        case .suspect(let s): return "suspect:\(s.rawValue)"
        case .evidence(let e): return "evidence:\(e.rawValue)"
        case .background: return "background"
        case .wing(let w): return "wing:\(w.rawValue)"
        case .container(let c): return "container:\(c)"
        case .caseModel(let c): return "caseModel:\(c)"
        case .coldCaseDrawer: return "coldCaseDrawer"
        }
    }

    // MARK: Scene states (PLAN-3D 6.2)

    nonisolated static func allStates() -> [String] {
        var states = ["title", "briefing", "overview"]
        states += RoomID.halleyLens.map { "room-\($0.rawValue)" }
        for s in ["vance", "park", "bell"] {
            states += Mood.allCases.map { "suspect-\(s)-\($0.rawValue)" }
        }
        states += ["display-case", "till-log", "key-log", "coat-ticket", "sale-memo"].map { "examine-\($0)" }
        states += ["present-hit", "lineup"]
        states += RevealBeat.allCases.map { "reveal-\(name(of: $0))" }
        return states
    }

    nonisolated static func name(of beat: RevealBeat) -> String {
        switch beat {
        case .accused: return "accused"
        case .hidingPlace: return "hidingPlace"
        case .prizeFound: return "lensFound"
        case .restored: return "restored"
        }
    }

    /// The snapshot a state name stands for, or nil for an unknown name.
    /// `suspects` and `evidence` default to the shipped case's IDs.
    nonisolated static func snapshot(for state: String, culprit: SuspectID = SuspectID(rawValue: "vance"),
                                     suspects: [SuspectID] = ["vance", "park", "bell"].map(SuspectID.init(rawValue:)),
                                     evidence: [EvidenceID] = ["display-case", "till-log", "key-log", "coat-ticket",
                                                               "sale-memo"].map(EvidenceID.init(rawValue:)))
        -> SceneSnapshot? {
        var s = SceneSnapshot()
        for id in suspects { s.suspects[id] = SuspectVisual() }
        for id in evidence { s.evidence[id] = .undiscovered }
        switch state {
        case "title":
            s.focus = .title
            s.lighting = .title
            return s
        case "briefing":
            s.focus = .evidence(EvidenceID(rawValue: "display-case"))
            s.lighting = .gala
            return s
        case "overview":
            s.focus = .overview
            s.lighting = .gala
            return s
        case "present-hit":
            let who = culprit
            s.focus = .suspect(who)
            s.lighting = .interrogation(who)
            s.suspects[who] = SuspectVisual(mood: .caught, activity: .listening, isSelected: true)
            for id in evidence { s.evidence[id] = .collected }
            s.presented = PresentedProp(to: who, evidence: EvidenceID(rawValue: "sale-memo"),
                                        token: UUID(uuidString: "00000000-0000-0000-0000-00000000A11B")!)
            return s
        case "lineup":
            s.focus = .lineup
            s.lighting = .lineup
            s.accused = culprit
            for id in evidence { s.evidence[id] = .collected }
            return s
        default:
            break
        }
        let parts = state.split(separator: "-", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        let rest = parts[1]
        switch parts[0] {
        case "room":
            let room = RoomID(rest)
            s.focus = .room(room)
            s.lighting = .gala
            return s
        case "suspect":
            // "<id>-<mood>"; IDs have no dashes in the shipped case but allow them anyway.
            guard let dash = rest.lastIndex(of: "-"),
                  let mood = Mood(rawValue: String(rest[rest.index(after: dash)...])) else { return nil }
            let id = SuspectID(rawValue: String(rest[..<dash]))
            s.focus = .suspect(id)
            s.lighting = .interrogation(id)
            s.suspects[id] = SuspectVisual(mood: mood, activity: .listening, isSelected: true,
                                           isSubdued: false, talkPulse: 0)
            return s
        case "examine":
            let id = EvidenceID(rawValue: rest)
            s.focus = .evidence(id)
            s.lighting = .gala
            s.evidence[id] = .examining
            return s
        case "reveal":
            guard let beat = RevealBeat.allCases.first(where: { name(of: $0) == rest }) else { return nil }
            s.focus = .reveal(beat)
            s.lighting = .reveal(.solved)
            s.accused = culprit
            for id in evidence { s.evidence[id] = .collected }
            switch beat {
            case .accused:
                s.suspects[culprit] = SuspectVisual(mood: .caught, activity: .idle, isSelected: false)
            case .hidingPlace:
                s.prize = .hidden
            case .prizeFound:
                s.prize = .risingFromHide
            case .restored:
                s.prize = .onDisplay
                s.culprit = culprit
                s.suspects[culprit] = SuspectVisual(mood: .caught, activity: .idle, isSelected: false, isSubdued: true)
            }
            return s
        default:
            return nil
        }
    }
}
