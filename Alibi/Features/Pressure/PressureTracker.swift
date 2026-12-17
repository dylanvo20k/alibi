// Features/Pressure/PressureTracker.swift
// The game store's companion for pressure and rapport. The store calls `read` and `begin` before a move is sent
// (reads the tone, sets the interrogator's voice) and `commit` when the reply lands; cancelled turns are
// dropped with `discard`, so only answered moves change a suspect's temper.
import Foundation
import Observation

@MainActor @Observable
final class PressureTracker {
    struct Pending: Hashable, Sendable {
        var suspect: SuspectID
        var tone: QuestionTone?
        var stance: PressureStance
    }

    let isEnabled: Bool
    private(set) var ledger = PressureLedger()
    /// The move being answered: its tone and the stance it put the suspect in.
    private(set) var pending: Pending?
    /// Face to Face: the next presentation to `host` is staged with `visitor` beside them (SF2).
    private(set) var confrontation: (host: SuspectID, visitor: SuspectID)?

    @ObservationIgnored private let classifier: any ToneClassifying

    init(classifier: any ToneClassifying, isEnabled: Bool = PressureFeature.isEnabled) {
        self.classifier = classifier
        self.isEnabled = isEnabled
    }

    convenience init(provider: any AIProvider, isEnabled: Bool = PressureFeature.isEnabled) {
        let classifier = (provider as? any ToneClassifierProviding)?.makeToneClassifier() ?? HeuristicToneClassifier()
        self.init(classifier: classifier, isEnabled: isEnabled)
    }

    func reset() {
        ledger = PressureLedger()
        pending = nil
        confrontation = nil
    }

    // MARK: Face to Face

    /// Marks the next presentation to `host` as a confrontation with `visitor`. Cleared when that move is
    /// committed or discarded, or by `cancelConfrontation`.
    func stageConfrontation(host: SuspectID, visitor: SuspectID) {
        confrontation = (host, visitor)
    }

    func cancelConfrontation() {
        confrontation = nil
    }

    private func visitor(for move: PlayerMove, to suspect: SuspectID) -> SuspectID? {
        guard case .present = move, let confrontation, confrontation.host == suspect else { return nil }
        return confrontation.visitor
    }

    func prewarm() {
        guard isEnabled else { return }
        let classifier = classifier
        Task { await classifier.prewarm() }
    }

    // MARK: Reading

    func temper(for suspect: SuspectID) -> Temper { ledger.temper(for: suspect) }

    /// The stance the suspect is in right now, including a move still being answered.
    func stance(for suspect: SuspectID) -> PressureStance {
        guard isEnabled else { return .steady }
        if let pending, pending.suspect == suspect { return pending.stance }
        return ledger.stance(for: suspect)
    }

    /// The tone of the move being answered, or of the last answered question.
    func lastTone(for suspect: SuspectID) -> QuestionTone? {
        if let pending, pending.suspect == suspect, let tone = pending.tone { return tone }
        return ledger.temper(for: suspect).lastTone
    }

    var stances: [SuspectID: PressureStance] {
        guard isEnabled else { return [:] }
        var out: [SuspectID: PressureStance] = [:]
        for id in ledger.tempers.keys { out[id] = ledger.stance(for: id) }
        if let pending { out[pending.suspect] = pending.stance }
        return out
    }

    // MARK: Turn hooks

    /// Reads the move's tone and works out the stance it would leave the suspect in. Changes nothing.
    func read(_ move: PlayerMove, for suspect: SuspectID) async -> Pending? {
        guard isEnabled else { return nil }
        let text: String? = switch move {
        case .question(let text): text
        case .present(_, _, let comment): comment
        }
        var tone: QuestionTone?
        if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            tone = await classifier.classify(text)
        }
        let stance = ledger.projected(move, tone: tone, for: suspect,
                                      confrontedBy: visitor(for: move, to: suspect)).stance
        return Pending(suspect: suspect, tone: tone, stance: stance)
    }

    /// Marks the reading as the move being answered and sets the interrogator's voice.
    func begin(_ reading: Pending?, interrogator: any Interrogating) async {
        guard isEnabled, let reading else { return }
        pending = reading
        await (interrogator as? any StanceReceiving)?.setStance(reading.stance)
    }

    /// Records an answered move.
    func commit(_ move: PlayerMove, reply: SuspectReply, from suspect: SuspectID) {
        guard isEnabled else { return }
        let tone = pending?.suspect == suspect ? pending?.tone : nil
        switch move {
        case .question:
            ledger.record(tone ?? .neutral, for: suspect)
        case .present:
            let broke = !reply.brokeMemories.isEmpty
            if let visitor = visitor(for: move, to: suspect) {
                ledger.recordConfrontation(broke: broke, comment: tone, host: suspect, visitor: visitor)
            } else {
                ledger.recordPresentation(broke: broke, comment: tone, for: suspect)
            }
        }
        pending = nil
        confrontation = nil
    }

    func discard() {
        pending = nil
        confrontation = nil
    }
}
