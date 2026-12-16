import Foundation

/// The whole game in progress. Codable so save and resume is cheap later.
struct GameState: Codable, Sendable {
    private(set) var notebook: [NotebookEntry]              // starts with availableAtStart evidence
    private(set) var transcripts: [SuspectID: [ChatMessage]]
    private(set) var questionsLeft: [SuspectID: Int]
    private(set) var verdict: Verdict?
    /// Inner monologue hints taken this case.
    private(set) var hints: MonologueBudget

    init(caseFile: CaseFile) {
        notebook = caseFile.evidence.filter(\.availableAtStart).map {
            NotebookEntry(id: UUID(), content: .evidence($0.id))
        }
        transcripts = Dictionary(caseFile.suspects.map { ($0.id, []) }, uniquingKeysWith: { first, _ in first })
        questionsLeft = Dictionary(caseFile.suspects.map { ($0.id, max(0, caseFile.questionsPerSuspect)) },
                                   uniquingKeysWith: { first, _ in first })
        verdict = nil
        hints = MonologueBudget()
    }

    /// Records a hint the player took. Nil when none are left or the case is closed.
    mutating func takeHint(_ strength: HintStrength) -> Int? {
        guard verdict == nil else { return nil }
        return hints.spend(strength)
    }

    func hasCollected(_ evidence: EvidenceID) -> Bool {
        notebook.contains { if case .evidence(evidence) = $0.content { true } else { false } }
    }

    /// Adds found evidence to the notebook. Nil when it was already collected.
    mutating func collect(_ evidence: EvidenceID) -> NotebookEntry? {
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
