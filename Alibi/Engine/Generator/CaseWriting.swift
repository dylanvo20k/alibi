// Engine/Generator/CaseWriting.swift
// The model's part in a cold case (PLAN-GAME SF5, layer 3): reword one string at a time from structured facts.
// The protocol is the PLAN-GAME 8.2 `CaseWriting`; it lives here because `Contracts/` is frozen (see the GEN
// spec's contract requests). The live writer is `AI/Live/CaseWriter.swift`.
import Foundation

enum ProseKind: String, Codable, Sendable { case name, role, personaVoice, claim, evidenceDetail, briefing, narrative }

protocol CaseWriting: Sendable {
    /// One string at a time. Returns `original` when the model is unavailable or the rewrite is rejected.
    func rewrite(_ original: String, kind: ProseKind, facts: [String], voice: String?) async -> String
}

/// The scripted edition and every failure path: the template is the text.
struct TemplateCaseWriter: CaseWriting {
    func rewrite(_ original: String, kind: ProseKind, facts: [String], voice: String?) async -> String { original }
}

/// One rewritable string in a case file, addressed by position so it can be read and replaced.
enum ProseSlot: Codable, Sendable, Hashable {
    case briefing
    case personaVoice(suspect: Int)
    case claim(suspect: Int, memory: Int, admission: Bool)
    case evidenceDetail(Int)

    var kind: ProseKind {
        switch self {
        case .briefing: .briefing
        case .personaVoice: .personaVoice
        case .claim: .claim
        case .evidenceDetail: .evidenceDetail
        }
    }
}

/// Reading, writing and describing the rewritable strings of a case.
enum CaseProse {
    static let maxSlots = 40

    /// The strings worth rewording, in a fixed order: the briefing, each voice, every claim (first-heard and
    /// admission), then item details, at most `maxSlots`.
    static func slots(in caseFile: CaseFile) -> [ProseSlot] {
        var slots: [ProseSlot] = [.briefing]
        for s in caseFile.suspects.indices { slots.append(.personaVoice(suspect: s)) }
        for (s, suspect) in caseFile.suspects.enumerated() {
            for (m, memory) in suspect.memories.enumerated() {
                slots.append(.claim(suspect: s, memory: m, admission: false))
                if memory.isDisclosable { slots.append(.claim(suspect: s, memory: m, admission: true)) }
            }
        }
        for index in caseFile.evidence.indices { slots.append(.evidenceDetail(index)) }
        return Array(slots.prefix(maxSlots))
    }

    static func text(at slot: ProseSlot, in caseFile: CaseFile) -> String? {
        switch slot {
        case .briefing:
            return caseFile.briefing
        case .personaVoice(let s):
            return caseFile.suspects[safe: s]?.persona.voice
        case .claim(let s, let m, let admission):
            guard let memory = caseFile.suspects[safe: s]?.memories[safe: m] else { return nil }
            switch memory.policy {
            case .truthful(let text): return admission ? nil : text
            case .lie(let cover, let confessed, _): return admission ? confessed : cover
            case .withhold(let deflection, let confessed, _): return admission ? confessed : deflection
            }
        case .evidenceDetail(let index):
            return caseFile.evidence[safe: index]?.detail
        }
    }

    static func set(_ text: String, at slot: ProseSlot, in caseFile: inout CaseFile) {
        switch slot {
        case .briefing:
            caseFile.briefing = text
        case .personaVoice(let s):
            guard caseFile.suspects.indices.contains(s) else { return }
            caseFile.suspects[s].persona.voice = text
        case .claim(let s, let m, let admission):
            guard caseFile.suspects.indices.contains(s), caseFile.suspects[s].memories.indices.contains(m) else { return }
            let policy = caseFile.suspects[s].memories[m].policy
            caseFile.suspects[s].memories[m].policy = switch policy {
            case .truthful: admission ? policy : .truthful(text: text)
            case .lie(let cover, let confessed, let proofs):
                admission ? .lie(cover: cover, admission: text, brokenBy: proofs) : .lie(cover: text, admission: confessed, brokenBy: proofs)
            case .withhold(let deflection, let confessed, let proofs):
                admission ? .withhold(deflection: deflection, admission: text, unlockedBy: proofs)
                          : .withhold(deflection: text, admission: confessed, unlockedBy: proofs)
            }
        case .evidenceDetail(let index):
            guard caseFile.evidence.indices.contains(index) else { return }
            caseFile.evidence[index].detail = text
        }
    }

    /// What the writer is told: who speaks and about what, never the culprit, the plot or another suspect's lines.
    static func facts(for slot: ProseSlot, in caseFile: CaseFile) -> [String] {
        switch slot {
        case .briefing:
            return ["The detective's case briefing for \(caseFile.title) at \(caseFile.meta.location).",
                    "Keep every name, place, item and time exactly as written."]
        case .personaVoice(let s):
            guard let suspect = caseFile.suspects[safe: s] else { return [] }
            return ["How \(suspect.name), \(suspect.role.lowercased()), speaks.", "One or two sentences describing a voice."]
        case .claim(let s, let m, _):
            guard let suspect = caseFile.suspects[safe: s], let memory = suspect.memories[safe: m] else { return [] }
            let topic = caseFile.topics.first { $0.id == memory.topic }?.label ?? memory.topic.rawValue
            return ["Spoken by \(suspect.name), \(suspect.role.lowercased()), in the first person.",
                    "Topic: \(topic).", "Keep every name, place, item and time exactly as written."]
        case .evidenceDetail(let index):
            guard let item = caseFile.evidence[safe: index] else { return [] }
            return ["What a detective reads on the item \"\(item.title)\".", "Plain, factual, like a label or a log entry."]
        }
    }

    /// The speaker's voice description, for claims.
    static func voice(for slot: ProseSlot, in caseFile: CaseFile) -> String? {
        if case .claim(let s, _, _) = slot { return caseFile.suspects[safe: s]?.persona.voice }
        return nil
    }
}

fileprivate extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
