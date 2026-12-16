// Features/GameCenter/RunTracker.swift
// Follows one case from the start of the investigation to the verdict and produces a `CaseRunRecord`.
// Pure: the caller feeds it times and engine state; it never reads a clock itself.
import Foundation

struct RunTracker: Sendable, Hashable {
    private(set) var caseID: String?
    private(set) var investigationStartedAt: Double?
    private(set) var allEvidenceAt: Double?
    private(set) var comparesUsed = 0
    private(set) var isFinished = false

    /// A new case was opened (briefing). Clears everything.
    mutating func begin(caseID: String) {
        self = RunTracker()
        self.caseID = caseID
    }

    /// The investigation started. Only the first start counts (reviewing the briefing does not reset it).
    mutating func investigationStarted(at time: Double) {
        guard caseID != nil, investigationStartedAt == nil else { return }
        investigationStartedAt = time
    }

    /// Evidence progress changed. Records the moment the last piece was taken.
    mutating func evidenceChanged(found: Int, total: Int, at time: Double) {
        guard caseID != nil, !isFinished, allEvidenceAt == nil, total > 0, found >= total else { return }
        allEvidenceAt = time
    }

    /// The player asked the judge to compare two statements.
    mutating func compareUsed() {
        guard caseID != nil, !isFinished else { return }
        comparesUsed += 1
    }

    /// The verdict is in. Returns the record once; later calls return nil.
    mutating func finish(caseFile: CaseFile, state: GameState) -> CaseRunRecord? {
        guard !isFinished, caseID == caseFile.id, let verdict = state.verdict else { return nil }
        isFinished = true
        let deceptions = Self.deceptions(in: caseFile)
        let broken = Self.brokenMemories(in: state).intersection(deceptions)
        let allAfter: Double? = {
            guard let end = allEvidenceAt else { return nil }
            return max(0, end - (investigationStartedAt ?? end))
        }()
        return CaseRunRecord(
            caseID: caseFile.id,
            outcome: verdict.rules.outcome,
            questionsAsked: Self.questionsAsked(caseFile: caseFile, state: state),
            deceptionsTotal: deceptions.count,
            deceptionsBroken: broken.count,
            comparesUsed: comparesUsed,
            evidenceTotal: caseFile.evidence.count,
            allEvidenceAfter: allAfter,
            motive: verdict.motive, means: verdict.means, opportunity: verdict.opportunity)
    }

    // MARK: Derivations from engine state

    /// Every memory that is a lie or a withheld fact.
    static func deceptions(in caseFile: CaseFile) -> Set<MemoryID> {
        Set(caseFile.suspects.flatMap { suspect in
            suspect.memories.compactMap { memory -> MemoryID? in
                if case .truthful = memory.policy { return nil }
                return memory.id
            }
        })
    }

    static func brokenMemories(in state: GameState) -> Set<MemoryID> {
        Set(state.transcripts.values.flatMap { $0.compactMap(\.reply).flatMap(\.brokeMemories) })
    }

    /// Moves that cost a question: the limit minus what is left, per suspect.
    static func questionsAsked(caseFile: CaseFile, state: GameState) -> Int {
        let limit = max(0, caseFile.questionsPerSuspect)
        return caseFile.suspects.reduce(0) { sum, suspect in
            sum + max(0, limit - (state.questionsLeft[suspect.id] ?? limit))
        }
    }
}
