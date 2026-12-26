import Foundation

/// The whole game in progress. Codable, so a save is this value plus the minds' snapshots.
struct GameState: Codable, Sendable {
    /// Questions `CaseModifiers.shortLeash` takes from every suspect's cap.
    static let shortLeashPenalty = 3

    private(set) var notebook: [NotebookEntry]              // starts with availableAtStart evidence
    private(set) var transcripts: [SuspectID: [ChatMessage]]
    private(set) var questionsLeft: [SuspectID: Int]
    private(set) var verdict: Verdict?
    /// Inner monologue hints taken this case.
    private(set) var hints: MonologueBudget
    /// The replay modifiers this game was started with (PLAN-GAME 1.3).
    private(set) var modifiers: CaseModifiers
    /// Questions each suspect started with, after modifiers.
    private(set) var questionCap: Int
    /// The case's torn items and their pieces, in the case's order (D33). Nil for a case with none, so its
    /// saves are written as they were before torn evidence existed.
    private var torn: [TornItem]?
    /// Pieces found so far, in the order found. Nil until the first is found, and in a save made before torn
    /// evidence existed (which therefore loads with no pieces found).
    private var pieces: [PieceID]?

    init(caseFile: CaseFile, modifiers: CaseModifiers = []) {
        let cap = Self.questionCap(for: caseFile, modifiers: modifiers)
        let torn = caseFile.evidence.compactMap(TornItem.init)
        // A torn item is never in hand at the start: it exists only once its pieces are found.
        notebook = caseFile.evidence.filter { $0.availableAtStart && !$0.isTorn }.map {
            NotebookEntry(id: UUID(), content: .evidence($0.id))
        }
        self.torn = torn.isEmpty ? nil : torn
        transcripts = Dictionary(caseFile.suspects.map { ($0.id, []) }, uniquingKeysWith: { first, _ in first })
        questionsLeft = Dictionary(caseFile.suspects.map { ($0.id, cap) }, uniquingKeysWith: { first, _ in first })
        verdict = nil
        hints = MonologueBudget()
        self.modifiers = modifiers
        questionCap = cap
    }

    /// Questions per suspect for a case under the given modifiers. `shortLeash` takes three, never below one.
    static func questionCap(for caseFile: CaseFile, modifiers: CaseModifiers) -> Int {
        let base = max(0, caseFile.questionsPerSuspect)
        guard modifiers.contains(.shortLeash), base > 0 else { return base }
        return max(1, base - shortLeashPenalty)
    }

    /// Questions asked of one suspect so far (refunded replies excluded).
    func questionsUsed(by suspect: SuspectID) -> Int {
        guard let left = questionsLeft[suspect] else { return 0 }
        return max(0, questionCap - left)
    }

    /// Questions asked across every suspect.
    var questionsUsed: Int {
        questionsLeft.keys.reduce(0) { $0 + questionsUsed(by: $1) }
    }

    /// Records a hint the player took. Nil when none are left, the case is closed, or the game is played
    /// `alone` (no hints).
    mutating func takeHint(_ strength: HintStrength) -> Int? {
        guard verdict == nil, !modifiers.contains(.alone) else { return nil }
        return hints.spend(strength)
    }

    /// True when `reopen()` would reopen the case: the verdict named the wrong culprit and the game is not
    /// played `oneShot`.
    var canReopen: Bool {
        verdict?.rules.outcome == .wrongCulprit && !modifiers.contains(.oneShot)
    }

    /// D4: after a wrong culprit, takes the verdict back so the investigation goes on. The notebook,
    /// transcripts, questions and hints stay as they were. Returns false (and changes nothing) otherwise.
    @discardableResult
    mutating func reopen() -> Bool {
        guard canReopen else { return false }
        verdict = nil
        return true
    }

    func hasCollected(_ evidence: EvidenceID) -> Bool {
        notebook.contains { if case .evidence(evidence) = $0.content { true } else { false } }
    }

    /// Adds found evidence to the notebook. Nil when it was already collected, and when the item is torn:
    /// a torn item is collected only by finding its pieces (`collect(piece:)`). A piece's own ID is refused
    /// too, so a piece can never become an entry.
    mutating func collect(_ evidence: EvidenceID) -> NotebookEntry? {
        guard !isTorn(evidence), item(of: PieceID(rawValue: evidence.rawValue)) == nil else { return nil }
        return addToNotebook(evidence)
    }

    // MARK: Torn evidence (D33)

    /// Pieces found so far, in the order found. A found piece is not a notebook entry: it cannot be shown
    /// to a suspect, compared or cited, and it does not count as evidence found.
    var foundPieces: [PieceID] { pieces ?? [] }

    /// True when the item is authored as torn into pieces.
    func isTorn(_ evidence: EvidenceID) -> Bool {
        torn?.contains { $0.item == evidence } ?? false
    }

    /// The pieces the item is torn into, in the case's order. Empty for an item that is not torn.
    func pieces(of evidence: EvidenceID) -> [PieceID] {
        torn?.first { $0.item == evidence }?.pieces ?? []
    }

    /// The torn item a piece belongs to. Nil for an ID that is not a piece of this case.
    func item(of piece: PieceID) -> EvidenceID? {
        torn?.first { $0.pieces.contains(piece) }?.item
    }

    func hasFound(_ piece: PieceID) -> Bool {
        pieces?.contains(piece) ?? false
    }

    /// The item's pieces still to be found, in the case's order.
    func missingPieces(of evidence: EvidenceID) -> [PieceID] {
        pieces(of: evidence).filter { !hasFound($0) }
    }

    /// Records a found piece. Nil when it is not a piece of this case or was already found. When it is the
    /// last piece of its item, the whole item joins the notebook exactly as `collect(_:)` adds any other, and
    /// the result carries that entry.
    mutating func collect(piece: PieceID) -> PieceFind? {
        guard let item = item(of: piece), !hasFound(piece) else { return nil }
        pieces = foundPieces + [piece]
        let whole = missingPieces(of: item).isEmpty ? addToNotebook(item) : nil
        return PieceFind(piece: piece, item: item, whole: whole)
    }

    private mutating func addToNotebook(_ evidence: EvidenceID) -> NotebookEntry? {
        guard !hasCollected(evidence) else { return nil }
        let entry = NotebookEntry(id: UUID(), content: .evidence(evidence))
        notebook.append(entry)
        return entry
    }

    func canAsk(_ suspect: SuspectID) -> Bool {
        verdict == nil && (questionsLeft[suspect] ?? 0) > 0
    }

    /// Appends the player's message. A presentation's text is its comment, or the title when
    /// there is no comment. Does not decrement; the reply decides.
    mutating func recordPlayerMove(_ move: PlayerMove, to suspect: SuspectID) -> UUID {
        let message: ChatMessage
        switch move {
        case .question(let text):
            message = ChatMessage(id: UUID(), author: .player, text: text, reply: nil, presented: nil)
        case .present(let proof, let title, let comment):
            let trimmed = comment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            message = ChatMessage(id: UUID(), author: .player, text: trimmed.isEmpty ? title : trimmed,
                                  reply: nil, presented: proof)
        }
        transcripts[suspect, default: []].append(message)
        return message.id
    }

    /// Decrements unless refunded.
    mutating func recordReply(_ reply: SuspectReply, from suspect: SuspectID) {
        let message = ChatMessage(id: UUID(), author: .suspect(suspect), text: reply.text, reply: reply, presented: nil)
        transcripts[suspect, default: []].append(message)
        if reply.countsAgainstLimit {
            questionsLeft[suspect] = max(0, (questionsLeft[suspect] ?? 0) - 1)
        }
    }

    /// nil if not pinnable or already pinned. The new statement's ID is the message ID.
    mutating func pin(messageID: UUID) -> NotebookEntry? {
        guard !isPinned(messageID) else { return nil }
        for (suspect, messages) in transcripts {
            guard let message = messages.first(where: { $0.id == messageID }) else { continue }
            guard case .suspect = message.author, let reply = message.reply, reply.isPinnable else { return nil }
            let statement = Statement(id: messageID, suspect: suspect, text: message.text, claims: reply.claims)
            let entry = NotebookEntry(id: UUID(), content: .statement(statement))
            notebook.append(entry)
            return entry
        }
        return nil
    }

    /// Adds a statement heard outside an interview (an overheard conversation). nil if already noted.
    mutating func note(_ statement: Statement) -> NotebookEntry? {
        guard !isPinned(statement.id) else { return nil }
        let entry = NotebookEntry(id: UUID(), content: .statement(statement))
        notebook.append(entry)
        return entry
    }

    /// `a` and `b` are notebook entry IDs (statement IDs also accepted). Only `.contradict`
    /// findings are added, once per unordered pair.
    mutating func addContradiction(_ finding: ContradictionFinding, a: UUID, b: UUID) {
        guard finding.relation == .contradict, a != b else { return }
        let exists = notebook.contains { entry in
            if case .contradiction(let x, let y, _) = entry.content { return Set([x, y]) == Set([a, b]) }
            return false
        }
        guard !exists else { return }
        notebook.append(NotebookEntry(id: UUID(), content: .contradiction(a: a, b: b, explanation: finding.explanation)))
    }

    mutating func close(with verdict: Verdict) {
        self.verdict = verdict
    }

    /// Statement expands to its claims; a contradiction to the claims of both statements.
    func proof(for entry: NotebookEntry) -> [Proof] {
        switch entry.content {
        case .evidence(let id):
            return [.evidence(id)]
        case .statement(let statement):
            return statement.claims.map(Proof.claim)
        case .contradiction(let a, let b, _):
            var result: [Proof] = []
            for id in [a, b] {
                guard let statement = statement(withEntryOrStatementID: id) else { continue }
                for claim in statement.claims where !result.contains(.claim(claim)) {
                    result.append(.claim(claim))
                }
            }
            return result
        }
    }

    // MARK: Private

    private func isPinned(_ messageID: UUID) -> Bool {
        notebook.contains { entry in
            if case .statement(let statement) = entry.content { return statement.id == messageID }
            return false
        }
    }

    private func statement(withEntryOrStatementID id: UUID) -> Statement? {
        for entry in notebook {
            guard case .statement(let statement) = entry.content else { continue }
            if entry.id == id || statement.id == id { return statement }
        }
        return nil
    }
}

/// What taking a piece of a torn item did (D33).
struct PieceFind: Sendable, Hashable {
    var piece: PieceID
    /// The torn item the piece belongs to.
    var item: EvidenceID
    /// The whole item's notebook entry, when this was its last piece.
    var whole: NotebookEntry?
}

/// A torn item and its pieces, as `GameState` keeps them from the case file.
struct TornItem: Codable, Sendable, Hashable {
    var item: EvidenceID
    var pieces: [PieceID]

    /// Nil for an item that is not torn.
    init?(_ evidence: Evidence) {
        guard let pieces = evidence.pieces, !pieces.isEmpty else { return nil }
        item = evidence.id
        self.pieces = pieces.map(\.id)
    }
}

extension Evidence {
    /// True when the item is authored as torn into pieces (D33).
    var isTorn: Bool { !(pieces ?? []).isEmpty }
}
