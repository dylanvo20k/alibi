import Foundation

/// One authored lie or withheld fact, for the reveal after the verdict.
struct LieRevealItem: Identifiable, Hashable, Sendable {
    var id: MemoryID
    var suspect: SuspectID
    var suspectName: String
    var kind: ClaimKind              // .cover for a lie, .deflection for a withheld fact
    var told: String                 // what the suspect said at first
    var truth: String                // the admission
    var heard: Bool                  // the player heard the cover or deflection
    var broken: Bool                 // the player drew out the admission
}

/// A piece of a torn item in hand (D33), for the notebook's Pieces strip. It is not a notebook entry: there
/// is nothing here to show a suspect, compare or cite.
struct PieceInHand: Identifiable, Hashable, Sendable {
    var id: PieceID
    /// The torn item the piece belongs to.
    var item: EvidenceID
    var title: String
    /// What this piece shows by itself.
    var fragment: String
}

/// How much of a torn item is in hand.
struct TornProgress: Identifiable, Hashable, Sendable {
    /// The torn item.
    var id: EvidenceID
    var found: Int
    var total: Int
    var isWhole: Bool { found == total }
}

/// Read-only helpers for views. Everything here is derived from `caseFile` and `state`.
extension GameStore {
    var suspects: [Suspect] { caseFile?.suspects ?? [] }
    var notebook: [NotebookEntry] { state?.notebook ?? [] }

    func suspect(_ id: SuspectID?) -> Suspect? {
        guard let id else { return nil }
        return caseFile?.suspects.first { $0.id == id }
    }

    func name(of id: SuspectID) -> String { suspect(id)?.name ?? id.rawValue }

    func evidence(_ id: EvidenceID) -> Evidence? {
        caseFile?.evidence.first { $0.id == id }
    }

    func transcript(for suspect: SuspectID) -> [ChatMessage] {
        state?.transcripts[suspect] ?? []
    }

    func questionsLeft(for suspect: SuspectID) -> Int {
        state?.questionsLeft[suspect] ?? 0
    }

    var questionsPerSuspect: Int { caseFile?.questionsPerSuspect ?? 0 }

    func entry(id: UUID) -> NotebookEntry? { notebook.first { $0.id == id } }

    var statementEntries: [NotebookEntry] {
        notebook.filter { if case .statement = $0.content { true } else { false } }
    }

    // MARK: Torn evidence (D33, D38)

    /// The pieces in hand, in the order found. A piece stays here once its item is whole.
    var piecesInHand: [PieceInHand] {
        guard let state, let caseFile else { return [] }
        return state.foundPieces.compactMap { id in
            guard let item = state.item(of: id),
                  let piece = caseFile.evidence.first(where: { $0.id == item })?.pieces?.first(where: { $0.id == id })
            else { return nil }
            return PieceInHand(id: id, item: item, title: piece.title, fragment: piece.detail)
        }
    }

    /// Every torn item of the case, in the case's order, with how many of its pieces are in hand.
    var tornProgress: [TornProgress] {
        guard let state, let caseFile else { return [] }
        return caseFile.evidence.filter { state.isTorn($0.id) }.map { item in
            let pieces = state.pieces(of: item.id)
            return TornProgress(id: item.id, found: pieces.filter(state.hasFound).count, total: pieces.count)
        }
    }

    func hasTaken(piece: PieceID) -> Bool { state?.hasFound(piece) ?? false }

    /// True while the piece is inside a container that has not been opened.
    func isConcealed(_ piece: PieceID) -> Bool {
        guard let container = sceneLayout?.pieceContainer[piece] else { return false }
        return !opened.contains(container)
    }

    /// Where the pieces of torn items lie, in the words the Sergeant uses (D38): the room of each piece still
    /// to be found, the container of a concealed one, and the room again when it is still dark.
    var pieceSites: PieceSites {
        guard let state, let layout = sceneLayout else { return PieceSites() }
        var sites = PieceSites()
        let dark = features.darkRooms.dark(in: self)
        for (piece, room) in layout.pieceRoom where !state.hasFound(piece) {
            let title = DetectiveMonologue.roomTitle(room, layout: layout)
            sites.rooms[piece] = title
            if dark.contains(room) { sites.dark[piece] = title }
            if let container = layout.pieceContainer[piece] {
                sites.containers[piece] = layout.containerTitles[container] ?? "something that opens"
            }
        }
        return sites
    }

    // MARK: Notebook text

    func title(for entry: NotebookEntry) -> String {
        switch entry.content {
        case .evidence(let id): evidence(id)?.title ?? "Evidence"
        case .statement(let s): "\(name(of: s.suspect)) said"
        case .contradiction: "Contradiction"
        }
    }

    func detail(for entry: NotebookEntry) -> String {
        switch entry.content {
        case .evidence(let id): evidence(id)?.detail ?? ""
        case .statement(let s): s.text
        case .contradiction(_, _, let explanation): explanation
        }
    }

    func systemImage(for entry: NotebookEntry) -> String {
        switch entry.content {
        case .evidence: "doc.text"
        case .statement: "quote.bubble"
        case .contradiction: "exclamationmark.triangle"
        }
    }

    /// The title used in a `.present` move.
    func presentationTitle(for entry: NotebookEntry) -> String {
        switch entry.content {
        case .evidence(let id): evidence(id)?.title ?? "a piece of evidence"
        case .statement(let s): "\(name(of: s.suspect))'s statement"
        case .contradiction: "a contradiction"
        }
    }

    func isPinned(_ message: ChatMessage) -> Bool {
        guard case .suspect = message.author else { return false }
        // GameState gives a pinned statement the ID of the message it came from.
        return notebook.contains { entry in
            if case .statement(let s) = entry.content { return s.id == message.id }
            return false
        }
    }

    func canPin(_ message: ChatMessage) -> Bool {
        guard case .suspect = message.author, let reply = message.reply else { return false }
        return reply.isPinnable && !isPinned(message) && state?.verdict == nil
    }

    func presentedTitle(_ proof: Proof) -> String {
        switch proof {
        case .evidence(let id): evidence(id)?.title ?? "evidence"
        case .claim(let claim):
            if let memory = memory(for: claim), let who = suspectOwning(memory) {
                "\(name(of: who))'s statement"
            } else {
                "a statement"
            }
        }
    }

    // MARK: Claims (verdict reveal only)

    /// `ClaimID` is "<memoryID>/<kind>" (Contracts/IDs.swift).
    func claimKind(_ id: ClaimID) -> ClaimKind? {
        guard let slash = id.rawValue.lastIndex(of: "/") else { return nil }
        return ClaimKind(rawValue: String(id.rawValue[id.rawValue.index(after: slash)...]))
    }

    func memoryID(of claim: ClaimID) -> MemoryID? {
        guard let slash = claim.rawValue.lastIndex(of: "/") else { return nil }
        return MemoryID(rawValue: String(claim.rawValue[..<slash]))
    }

    private func memory(for claim: ClaimID) -> Memory? {
        guard let id = memoryID(of: claim) else { return nil }
        return caseFile?.suspects.lazy.flatMap(\.memories).first { $0.id == id }
    }

    private func suspectOwning(_ memory: Memory) -> SuspectID? {
        caseFile?.suspects.first { $0.memories.contains { $0.id == memory.id } }?.id
    }

    /// True when any claim behind this entry was a cover story or a deflection.
    func wasDeceptive(_ entry: NotebookEntry) -> Bool {
        guard case .statement(let s) = entry.content else { return false }
        return s.claims.contains { [.cover, .deflection].contains(claimKind($0)) }
    }

    /// Every claim ID served in any reply so far.
    private var servedClaims: Set<ClaimID> {
        guard let transcripts = state?.transcripts else { return [] }
        return Set(transcripts.values.joined().flatMap { $0.reply?.claims ?? [] })
    }

    func lieReveal() -> [LieRevealItem] {
        guard let caseFile else { return [] }
        let served = servedClaims
        let servedKinds: [MemoryID: Set<ClaimKind>] = served.reduce(into: [:]) { map, claim in
            if let memory = memoryID(of: claim), let kind = claimKind(claim) {
                map[memory, default: []].insert(kind)
            }
        }
        return caseFile.suspects.flatMap { suspect in
            suspect.memories.compactMap { memory -> LieRevealItem? in
                let kinds = servedKinds[memory.id] ?? []
                switch memory.policy {
                case .truthful:
                    return nil
                case .lie(let cover, let admission, _):
                    return LieRevealItem(id: memory.id, suspect: suspect.id, suspectName: suspect.name,
                                         kind: .cover, told: cover, truth: admission,
                                         heard: kinds.contains(.cover), broken: kinds.contains(.admission))
                case .withhold(let deflection, let admission, _):
                    return LieRevealItem(id: memory.id, suspect: suspect.id, suspectName: suspect.name,
                                         kind: .deflection, told: deflection, truth: admission,
                                         heard: kinds.contains(.deflection), broken: kinds.contains(.admission))
                }
            }
        }
    }
}
