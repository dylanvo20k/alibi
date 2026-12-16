// Features/Nemesis/Model/CaseRecordBuilder.swift
// Turns a closed game into a `CaseRecord`. Reads only engine truth: the case file, the transcripts the
// engine recorded, the notebook, and the outcome `VerdictRules` decided.
import Foundation

enum CaseRecordBuilder {
    /// A suspect counts as grilled from this many presentations...
    static let grilledPresentations = 2
    /// ...or from this share of their question allowance.
    static let grilledShare = 0.7

    static func record(
        caseFile: CaseFile,
        state: GameState,
        accusation: Accusation,
        verdict: Verdict,
        id: UUID = UUID(),
        closedAt: Date = Date()
    ) -> CaseRecord {
        let culprit = caseFile.solution.culprit
        var totalBroken = 0
        var liesTotal = 0
        let suspects = caseFile.suspects.map { suspect -> SuspectTreatment in
            let messages = state.transcripts[suspect.id] ?? []
            let questions = messages.filter { $0.author == .player && $0.presented == nil }.count
            let presentations = messages.filter { $0.author == .player && $0.presented != nil }.count
            let broken = Set(messages.flatMap { $0.reply?.brokeMemories ?? [] }).count
            totalBroken += broken
            liesTotal += suspect.memories.filter(isBreakable).count
            let isCulprit = suspect.id == culprit
            let isAccused = suspect.id == accusation.culprit
            return SuspectTreatment(
                id: suspect.id,
                name: suspect.name,
                role: suspect.role,
                questions: questions,
                presentations: presentations,
                liesBroken: broken,
                wasCulprit: isCulprit,
                wasAccused: isAccused,
                treatment: treatment(
                    isCulprit: isCulprit, isAccused: isAccused, broken: broken,
                    presentations: presentations, questions: questions,
                    allowance: caseFile.questionsPerSuspect)
            )
        }
        let cluesFound = state.notebook.filter { if case .evidence = $0.content { true } else { false } }.count
        return CaseRecord(
            id: id,
            caseID: caseFile.id,
            caseTitle: caseFile.title,
            closedAt: closedAt,
            outcome: verdict.rules.outcome,
            accused: accusation.culprit,
            accusedName: name(of: accusation.culprit, in: caseFile),
            culprit: culprit,
            culpritName: name(of: culprit, in: caseFile),
            liesBroken: totalBroken,
            liesTotal: liesTotal,
            cluesFound: cluesFound,
            cluesTotal: caseFile.evidence.count,
            suspects: suspects
        )
    }

    static func treatment(
        isCulprit: Bool, isAccused: Bool, broken: Int, presentations: Int, questions: Int, allowance: Int
    ) -> Treatment {
        if isAccused { return isCulprit ? .caught : .wronglyAccused }
        if isCulprit { return .escaped }
        if broken > 0 { return .cracked }
        let share = allowance > 0 ? Double(questions) / Double(allowance) : 0
        if presentations >= grilledPresentations || share >= grilledShare { return .grilled }
        if questions == 0 && presentations == 0 { return .ignored }
        return .heard
    }

    /// A lie or a held-back fact: something the detective can break.
    static func isBreakable(_ memory: Memory) -> Bool {
        if case .truthful = memory.policy { return false }
        return true
    }

    private static func name(of id: SuspectID, in caseFile: CaseFile) -> String {
        caseFile.suspects.first { $0.id == id }?.name ?? id.rawValue
    }
}
