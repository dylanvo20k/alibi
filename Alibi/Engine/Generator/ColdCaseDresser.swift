// Engine/Generator/ColdCaseDresser.swift
// Rewords a generated case one string at a time (PLAN-GAME SF5, layer 3). Each rewrite must pass `ProseGuard`,
// and the patched case must still pass `CaseValidator`; otherwise the template string stays. Progress is
// reported after every string so the caller can save it: the case is complete and valid at every step.
import Foundation

struct ColdCaseDresser: Sendable {
    let writer: any CaseWriting

    struct Progress: Sendable {
        var caseFile: CaseFile
        var done: Int                     // slots handled so far
        var total: Int
        var accepted: Int
    }

    /// Rewrites the slots from `start` on. `onProgress` runs after each slot; returning false stops early
    /// (a case start pre-empts the writer). Cancellation also stops between strings.
    func dress(_ caseFile: CaseFile, from start: Int = 0, accepted: Int = 0,
               onProgress: @Sendable (Progress) async -> Bool) async -> Progress {
        let slots = CaseProse.slots(in: caseFile)
        var current = caseFile
        var progress = Progress(caseFile: current, done: min(start, slots.count), total: slots.count, accepted: accepted)
        let validator = CaseValidator()
        let discoverable = Set(caseFile.evidence.map(\.id))
        for index in progress.done..<slots.count {
            if Task.isCancelled { break }
            let slot = slots[index]
            if let original = CaseProse.text(at: slot, in: current) {
                let rewrite = await writer.rewrite(original, kind: slot.kind, facts: CaseProse.facts(for: slot, in: current),
                                                   voice: CaseProse.voice(for: slot, in: current))
                let cleaned = Self.clean(rewrite)
                if cleaned != original, ProseGuard.accepts(cleaned, replacing: original, in: current) {
                    var candidate = current
                    CaseProse.set(cleaned, at: slot, in: &candidate)
                    if validator.validate(candidate, discoverable: discoverable).isEmpty {
                        current = candidate
                        progress.accepted += 1
                    }
                }
            }
            progress.caseFile = current
            progress.done = index + 1
            if !(await onProgress(progress)) { break }
        }
        return progress
    }

    /// Trims whitespace and wrapping quotes the model sometimes adds.
    static func clean(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let quotes: Set<Character> = ["\"", "“", "”", "'"]
        while let first = result.first, let last = result.last, result.count > 1, quotes.contains(first), quotes.contains(last) {
            result = String(result.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }
        return result
    }
}
