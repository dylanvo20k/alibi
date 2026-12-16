// Features/Nemesis/UI/NemesisSamples.swift
// Debug only: a believable past for `-AlibiNemesisSeed YES` and previews. Two earlier nights at the same case:
// the first named the wrong guest, the second was solved.
#if DEBUG
import Foundation

enum NemesisSamples {
    static func profile(for caseFile: CaseFile, now: Date = Date()) -> DetectiveProfile {
        let culprit = caseFile.solution.culprit
        let others = caseFile.suspects.map(\.id).filter { $0 != culprit }
        guard let wrong = others.last else { return DetectiveProfile() }

        func record(daysAgo: Double, accused: SuspectID, broken: [SuspectID: Int], questions: [SuspectID: Int],
                    presentations: [SuspectID: Int], clues: Int, epilogue: [String: String]) -> CaseRecord {
            let suspects = caseFile.suspects.map { s in
                let isCulprit = s.id == culprit, isAccused = s.id == accused
                let q = questions[s.id] ?? 0, p = presentations[s.id] ?? 0, b = broken[s.id] ?? 0
                return SuspectTreatment(
                    id: s.id, name: s.name, role: s.role, questions: q, presentations: p, liesBroken: b,
                    wasCulprit: isCulprit, wasAccused: isAccused,
                    treatment: CaseRecordBuilder.treatment(isCulprit: isCulprit, isAccused: isAccused, broken: b,
                                                           presentations: p, questions: q,
                                                           allowance: caseFile.questionsPerSuspect))
            }
            let outcome: Outcome = accused == culprit ? .solved : .wrongCulprit
            let nameOf = { (id: SuspectID) in caseFile.suspects.first { $0.id == id }?.name ?? id.rawValue }
            return CaseRecord(
                id: UUID(), caseID: caseFile.id, caseTitle: caseFile.title,
                closedAt: now.addingTimeInterval(-daysAgo * 86_400), outcome: outcome,
                accused: accused, accusedName: nameOf(accused), culprit: culprit, culpritName: nameOf(culprit),
                liesBroken: broken.values.reduce(0, +),
                liesTotal: caseFile.suspects.flatMap(\.memories).filter(CaseRecordBuilder.isBreakable).count,
                cluesFound: clues, cluesTotal: caseFile.evidence.count, suspects: suspects, epilogue: epilogue)
        }

        let first = record(
            daysAgo: 3, accused: wrong, broken: [:],
            questions: [wrong: 9, culprit: 2], presentations: [wrong: 3], clues: 3,
            epilogue: [
                "rival": "\(name(wrong, caseFile))? Really? \(name(culprit, caseFile)) did it, and you handed them the door.",
                "fixer": "\(name(wrong, caseFile)) will want an apology, friend. I'll see what a favour can buy. You'll owe me.",
            ])
        var brokenSecond: [SuspectID: Int] = [culprit: 1]
        if let middle = others.first { brokenSecond[middle] = 1 }
        let second = record(
            daysAgo: 1, accused: culprit, broken: brokenSecond,
            questions: [culprit: 6, wrong: 8], presentations: [culprit: 2, wrong: 2], clues: caseFile.evidence.count,
            epilogue: [
                "rival": "\(name(culprit, caseFile)), with the proof to back it. I'd have got there first, but well done.",
                "fixer": "\(name(culprit, caseFile)) asked me to make a few calls. I'm afraid this one's beyond even me.",
            ])
        var profile = DetectiveProfile()
        profile.append(first)
        profile.append(second)
        return profile
    }

    private static func name(_ id: SuspectID, _ caseFile: CaseFile) -> String {
        caseFile.suspects.first { $0.id == id }?.name ?? id.rawValue
    }
}
#endif
