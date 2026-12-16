// Features/BodyLanguage/BodyLanguageDesk.swift
import Foundation
import Observation

/// Feature switch. On by default; `-AlibiFeaturebodylanguage NO` turns it off.
/// `-AlibiTellLoop YES` (debug) repeats each tell for screenshots.
enum BodyLanguageFeature {
    static let launchKey = "AlibiFeaturebodylanguage"

    static var isEnabled: Bool {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: launchKey) != nil else { return true }
        return defaults.bool(forKey: launchKey)
    }

    static var loopsTells: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "AlibiTellLoop")
        #else
        false
        #endif
    }
}

/// Runs the "read the tells" loop for the current game: holds the close-up while a suspect answers, reads
/// the finished reply's body language, judges the player's taps and keeps the noted tells.
/// It only reads the store; the store never knows it exists.
@MainActor @Observable
final class BodyLanguageDesk {
    struct Feedback: Hashable, Identifiable {
        var id = UUID()
        var text: String
        var symbol: String
        var isPositive: Bool
    }

    /// What the desk needs from the store, as a value so a view can watch it with `onChange`.
    struct Signal: Hashable {
        var isInvestigating = false
        var answering: SuspectID?
        var selected: SuspectID?
        var lastReplyID: UUID?
    }

    /// The suspect answering right now (close-up, nothing to read yet).
    private(set) var watching: SuspectID?
    /// The reply that just landed, open for a tap.
    private(set) var window: TellWindow?
    private(set) var ledger = TellLedger()
    private(set) var feedback: Feedback?
    /// Bumped on every successful note (drives haptics).
    private(set) var notedCount = 0

    @ObservationIgnored private var windowOpenedAt: Date?
    @ObservationIgnored private var seenReplies: Set<UUID> = []
    @ObservationIgnored private var closeTask: Task<Void, Never>?
    @ObservationIgnored private var feedbackTask: Task<Void, Never>?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let loops: Bool

    init(now: @escaping () -> Date = Date.init, loops: Bool = BodyLanguageFeature.loopsTells) {
        self.now = now
        self.loops = loops
    }

    // MARK: Stage

    /// The stage's part: a close-up on the watched suspect, and the tell cue once a reply has landed.
    var stage: BodyLanguageStage {
        if let window {
            let cue = window.reading.kind.map {
                MicroTellCue(kind: $0, delay: window.reading.delay, token: TellEngine.token(for: window.messageID),
                             loops: loops)
            }
            return BodyLanguageStage(closeUp: window.suspect, cue: cue)
        }
        if let watching { return BodyLanguageStage(closeUp: watching, cue: nil) }
        return .off
    }

    /// The suspect a tap on the figure would note a tell on.
    var tappableSuspect: SuspectID? { window?.suspect }

    // MARK: Following the store

    func sync(_ signal: Signal, store: GameStore) {
        guard signal.isInvestigating, let caseFile = store.caseFile, let state = store.state else {
            reset()
            return
        }
        // Leaving the suspect ends the hold.
        if let window, signal.selected != window.suspect { close() }

        if let lastID = signal.lastReplyID, !seenReplies.contains(lastID) {
            seenReplies.insert(lastID)
            if let suspect = watching, let message = state.transcripts[suspect]?.last, message.id == lastID,
               let reply = message.reply, signal.selected == suspect {
                open(reply: reply, messageID: lastID, suspect: suspect, caseFile: caseFile, state: state)
            }
        }

        if let answering = signal.answering, signal.selected == answering {
            // A new question ends the previous reply's window.
            if watching != answering || window != nil {
                close()
                watching = answering
            }
        } else if window == nil {
            watching = nil
        }
    }

    /// Marks every reply already on screen as seen (a new desk must not read old replies).
    func adopt(_ state: GameState?) {
        seenReplies.formUnion(state?.transcripts.values.joined().map(\.id) ?? [])
    }

    private func open(reply: SuspectReply, messageID: UUID, suspect: SuspectID, caseFile: CaseFile, state: GameState) {
        let transcript = state.transcripts[suspect] ?? []
        let pressure = TellEngine.pressure(questionsLeft: state.questionsLeft[suspect] ?? 0,
                                           questionsPerSuspect: caseFile.questionsPerSuspect, transcript: transcript)
        let reading = TellEngine.reading(for: reply, profile: .profile(for: suspect), pressure: pressure, seed: messageID)
        let made = TellWindow(suspect: suspect, messageID: messageID, reading: reading,
                              topics: TellEngine.topics(of: reply, in: caseFile))
        window = made
        watching = suspect
        windowOpenedAt = now()
        closeTask?.cancel()
        guard !loops else { return }
        closeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(made.hold))
            guard let self, !Task.isCancelled, self.window == made else { return }
            self.close()
        }
    }

    private func close() {
        closeTask?.cancel()
        closeTask = nil
        window = nil
        watching = nil
        windowOpenedAt = nil
    }

    private func reset() {
        close()
    }

    // MARK: Taps

    /// The player says they saw something. Returns what it meant.
    @discardableResult
    func noteTell() -> TellWindow.TapResult? {
        guard let window, let opened = windowOpenedAt else { return nil }
        let elapsed = now().timeIntervalSince(opened)
        let result = window.judgeTap(elapsed: elapsed, ledger: ledger)
        switch result {
        case .noted(let kind):
            ledger.note(NotedTell(id: window.messageID, suspect: window.suspect, kind: kind, topics: window.topics,
                                  isGenuine: window.reading.isGenuine))
            notedCount += 1
            show(Feedback(text: "Tell noted: \(Self.phrase(kind))", symbol: Self.symbol(kind), isPositive: true))
        case .tooEarly:
            show(Feedback(text: "Nothing yet. Keep watching.", symbol: "eye", isPositive: false))
        case .nothingSeen:
            show(Feedback(text: "You saw nothing unusual.", symbol: "eye.slash", isPositive: false))
        case .alreadyNoted:
            show(Feedback(text: "Already in your notebook.", symbol: "checkmark", isPositive: false))
        }
        return result
    }

    private func show(_ item: Feedback) {
        feedback = item
        feedbackTask?.cancel()
        feedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard let self, !Task.isCancelled, self.feedback?.id == item.id else { return }
            self.feedback = nil
        }
    }

    // MARK: Words

    static func phrase(_ kind: MicroTellKind) -> String {
        switch kind {
        case .eyeDart: "eyes darted away"
        case .handFidget: "hands fidgeted"
        case .postureShift: "shifted their weight"
        }
    }

    static func title(_ kind: MicroTellKind) -> String {
        switch kind {
        case .eyeDart: "Eyes darted"
        case .handFidget: "Hands fidgeted"
        case .postureShift: "Posture shifted"
        }
    }

    static func symbol(_ kind: MicroTellKind) -> String {
        switch kind {
        case .eyeDart: "eye"
        case .handFidget: "hand.raised"
        case .postureShift: "figure.stand"
        }
    }
}

extension GameStore {
    /// The values the body-language desk follows.
    var bodyLanguageSignal: BodyLanguageDesk.Signal {
        let lastReply = selectedSuspect.flatMap { id in
            transcript(for: id).last { if case .suspect = $0.author { $0.reply != nil } else { false } }
        }
        return BodyLanguageDesk.Signal(isInvestigating: phase == .investigation && state?.verdict == nil,
                                       // Only while a move is in flight: once the reply is recorded the turn
                                       // is over even if the stream has not finished closing.
                                       answering: pendingMove != nil ? answeringSuspect : nil,
                                       selected: selectedSuspect,
                                       lastReplyID: lastReply?.id)
    }
}
