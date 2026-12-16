// Features/Nemesis/Model/DetectiveProfile.swift
// The detective's persistent record across cases: every closed case, how each suspect was treated, and the
// lines the recurring characters said about it. Pure Foundation and Codable, so it saves as one JSON file.
import Foundation

/// How the detective treated one suspect in one case. Derived from the engine's transcripts and the
/// rules' verdict only, never from model text.
enum Treatment: String, Codable, Sendable, CaseIterable {
    /// Accused, and they did it.
    case caught
    /// Accused, and they were innocent.
    case wronglyAccused
    /// The culprit, and the detective named someone else.
    case escaped
    /// At least one of their lies or held-back facts was broken.
    case cracked
    /// Pressed hard: two or more presentations, or most of their questions.
    case grilled
    /// Never asked a single question.
    case ignored
    /// Questioned politely, nothing broken.
    case heard
}

/// One suspect's part in one closed case.
struct SuspectTreatment: Codable, Sendable, Hashable, Identifiable {
    var id: SuspectID
    var name: String
    var role: String
    var questions: Int
    var presentations: Int
    var liesBroken: Int
    var wasCulprit: Bool
    var wasAccused: Bool
    var treatment: Treatment
}

/// One closed case, as the profile remembers it.
struct CaseRecord: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var caseID: String
    var caseTitle: String
    var closedAt: Date
    var outcome: Outcome
    var accused: SuspectID
    var accusedName: String
    var culprit: SuspectID
    var culpritName: String
    var liesBroken: Int
    var liesTotal: Int
    var cluesFound: Int
    var cluesTotal: Int
    var suspects: [SuspectTreatment]
    /// Lines the recurring characters said when the case closed, keyed by `CallbackRequest.id`'s slot
    /// (`rival`, `fixer`). Filled in after the record is saved, so it may be empty.
    var epilogue: [String: String] = [:]

    func treatment(of suspect: SuspectID) -> SuspectTreatment? {
        suspects.first { $0.id == suspect }
    }
}

/// Everything remembered between cases.
struct DetectiveProfile: Codable, Sendable, Hashable {
    static let currentVersion = 1
    /// Older records are dropped past this many, oldest first.
    static let recordLimit = 40

    var version: Int = Self.currentVersion
    var records: [CaseRecord] = []

    var isEmpty: Bool { records.isEmpty }
    var last: CaseRecord? { records.last }
    var solvedCount: Int { records.filter { $0.outcome == .solved }.count }
    var wrongCount: Int { records.filter { $0.outcome == .wrongCulprit }.count }

    /// Consecutive solved cases, counting back from the latest.
    var solvedStreak: Int {
        records.reversed().prefix { $0.outcome == .solved }.count
    }

    mutating func append(_ record: CaseRecord) {
        records.append(record)
        if records.count > Self.recordLimit { records.removeFirst(records.count - Self.recordLimit) }
    }

    /// Stores what a recurring character said about a record.
    mutating func setEpilogue(_ line: String, slot: String, for recordID: UUID) {
        guard let index = records.firstIndex(where: { $0.id == recordID }) else { return }
        records[index].epilogue[slot] = line
    }

    /// Every past meeting with a suspect, oldest first.
    func history(of suspect: SuspectID) -> [SuspectTreatment] {
        records.compactMap { $0.treatment(of: suspect) }
    }

    /// The rival's view of the detective, from the whole record.
    var standing: RivalStanding { RivalStanding(profile: self) }
}

/// How the rival detective regards the player. A score from solved (+2), weak (0) and wrong (-2) verdicts,
/// weighted towards recent cases.
enum RivalStanding: String, Codable, Sendable, Hashable {
    case stranger, contemptuous, needling, wary, respectful

    init(profile: DetectiveProfile) {
        guard !profile.records.isEmpty else { self = .stranger; return }
        let recent = profile.records.suffix(5)
        let score = recent.reduce(0) { total, record in
            switch record.outcome {
            case .solved: total + 2
            case .rightCulpritWeakCase: total
            case .wrongCulprit: total - 2
            }
        }
        switch score {
        case ..<(-2): self = .contemptuous
        case -2...0: self = .needling
        case 1...3: self = .wary
        default: self = .respectful
        }
    }

    var label: String {
        switch self {
        case .stranger: "Hasn't met you"
        case .contemptuous: "Contemptuous"
        case .needling: "Needling"
        case .wary: "Wary"
        case .respectful: "Grudging respect"
        }
    }
}
