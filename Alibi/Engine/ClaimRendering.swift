import Foundation

extension ClaimID {
    /// `"<memoryID>/<kind>"`.
    init(memory: MemoryID, kind: ClaimKind) {
        self.init(rawValue: "\(memory.rawValue)/\(kind.rawValue)")
    }

    var memoryID: MemoryID? {
        guard let slash = rawValue.lastIndex(of: "/") else { return nil }
        return MemoryID(rawValue: String(rawValue[..<slash]))
    }

    var kind: ClaimKind? {
        guard let slash = rawValue.lastIndex(of: "/") else { return nil }
        return ClaimKind(rawValue: String(rawValue[rawValue.index(after: slash)...]))
    }
}

extension Memory {
    var isDisclosable: Bool {
        if case .truthful = policy { return false }
        return true
    }

    /// Proofs that flip this memory to its admission. Empty for truthful memories.
    var breakingProofs: [Proof] {
        switch policy {
        case .truthful: []
        case .lie(_, _, let brokenBy): brokenBy
        case .withhold(_, _, let unlockedBy): unlockedBy
        }
    }

    /// The claim this memory renders to in the given disclosure state.
    func claim(of suspect: SuspectID, disclosed: Bool) -> Claim {
        let (kind, text): (ClaimKind, String) = switch policy {
        case .truthful(let text): (.truth, text)
        case .lie(let cover, let admission, _): disclosed ? (.admission, admission) : (.cover, cover)
        case .withhold(let deflection, let admission, _): disclosed ? (.admission, admission) : (.deflection, deflection)
        }
        return Claim(id: ClaimID(memory: id, kind: kind), suspect: suspect, memory: id,
                     topic: topic, kind: kind, text: text)
    }

    /// Every state this memory can render to (one for truthful, two otherwise).
    func allClaims(of suspect: SuspectID) -> [Claim] {
        isDisclosable
            ? [claim(of: suspect, disclosed: false), claim(of: suspect, disclosed: true)]
            : [claim(of: suspect, disclosed: false)]
    }
}

extension CaseFile {
    /// Every renderable claim of every memory, in case order.
    var allClaims: [Claim] {
        suspects.flatMap { suspect in suspect.memories.flatMap { $0.allClaims(of: suspect.id) } }
    }

    func claim(withID id: ClaimID) -> Claim? {
        allClaims.first { $0.id == id }
    }
}
