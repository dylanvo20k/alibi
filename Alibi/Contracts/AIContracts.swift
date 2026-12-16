// Contracts/AIContracts.swift
import Foundation

enum ScriptedReason: String, Codable, Sendable {
    case deviceNotEligible, intelligenceOff, modelDownloading, unsupportedLanguage, forced
}

enum AIMode: Codable, Sendable, Hashable {
    case live
    case scripted(ScriptedReason)
}

/// One per suspect per game. Implementations never throw for recoverable model errors;
/// they emit `.final` with a fallback origin. The stream throws only on cancellation.
protocol Interrogating: Sendable {
    func prewarm() async
    func ask(_ move: PlayerMove) -> AsyncThrowingStream<InterrogationEvent, Error>
}

protocol Judging: Sendable {
    func prewarm() async
    /// Never throws; falls back to templated output.
    func verdict(for accusation: Accusation, rules: RulesResult) async -> Verdict
    func compare(_ a: Statement, _ b: Statement) async -> ContradictionFinding
}

protocol AIProvider: Sendable {
    var mode: AIMode { get }
    func makeInterrogator(for suspect: Suspect, mind: SuspectMind, in caseFile: CaseFile) -> any Interrogating
    func makeJudge(for caseFile: CaseFile) -> any Judging
}
