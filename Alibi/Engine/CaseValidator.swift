import Foundation

/// Checks a case in two layers. `validate` decides whether a case is well formed, fair and solvable:
/// integrity, vocabulary, the hard authoring rules of PLAN-GAME 5.3, reachability and question caps.
/// `audit` adds the rules an author may defer with a waiver: every genuine item used, the setting's
/// length and the campaign's difficulty row (PLAN-GAME 2.2). Shared by the catalog tests and generated cases.
struct CaseValidator: Sendable {
    /// Word and length limits (PLAN-GAME 5.3).
    static let settingWords = 60
    static let narrativeWords = 80
    static let claimWords = 45
    static let confessionWords = 60
    static let taglineCharacters = 60
    /// Torn evidence (D33): pieces per torn item, and torn items per case.
    static let piecesPerItem = 2...4
    static let tornItemsPerCase = 2
    /// Par must leave this much room over the cheapest solution (PLAN-GAME 2.1, rule 3).
    static let parSlack = 1.25

    /// Empty array means valid.
    func validate(_ caseFile: CaseFile) -> [String] {
        validate(caseFile, discoverable: [])
    }

    /// Like `validate(_:)`, but evidence in `discoverable` (found in the 3D scene, at no question cost)
    /// counts as reachable from the start alongside `availableAtStart` items.
    func validate(_ caseFile: CaseFile, discoverable: Set<EvidenceID>) -> [String] {
        var errors: [String] = []
        checkBasics(caseFile, &errors)
        checkIDs(caseFile, &errors)
        checkTopics(caseFile, &errors)
        checkSuspects(caseFile, &errors)
        checkProofReferences(caseFile, &errors)
        checkSolution(caseFile, &errors)
        checkVocabulary(caseFile, &errors)
        checkLengths(caseFile, &errors)
        checkDecoysAndInnocents(caseFile, &errors)
        checkTorn(caseFile, &errors)
        checkGuarded(caseFile, &errors)
        checkPlaces(caseFile, &errors)
        if errors.isEmpty {
            // Reachability and cost only make sense over a well-formed case.
            let reachable = Self.reachable(caseFile, discoverable: discoverable)
            checkReachability(reachable, &errors)
            if errors.isEmpty, let measure = measure(reachable) { checkPar(reachable, measure: measure, &errors) }
        }
        return errors
    }

    /// `validate` plus the authoring rules an author may defer: every genuine item proves something
    /// (`unused:<evidenceID>`), the setting is at most 60 words (`setting-words`), and a campaign case
    /// (a `meta.order` with a row in `DifficultyRow.campaign`) matches that row (`row:<knob>`). Waivers use
    /// the keys of a walkthrough's `pending` list.
    func audit(_ caseFile: CaseFile, discoverable: Set<EvidenceID>, waivers: Set<String> = []) -> [String] {
        var errors = validate(caseFile, discoverable: discoverable)
        let playable = errors.isEmpty
        let setting = Self.words(caseFile.setting)
        if setting > Self.settingWords, !waivers.contains("setting-words") {
            errors.append("Setting is \(setting) words; at most \(Self.settingWords).")
        }
        checkEvidenceUse(caseFile, waivers: waivers, &errors)
        // The row is measured only over a case that validates.
        if playable, let measure = measure(caseFile, discoverable: discoverable) {
            checkRow(caseFile, measure: measure, waivers: waivers, &errors)
        }
        return errors
    }

    /// The case's measured difficulty row, every `discoverable` item counting as found. Nil when the case
    /// cannot be solved.
    func measure(_ caseFile: CaseFile, discoverable: Set<EvidenceID>) -> CaseMeasure? {
        measure(Self.reachable(caseFile, discoverable: discoverable))
    }

    /// The case with every `discoverable` item in hand. Finding a piece is as free as finding an item (D33),
    /// so a discoverable torn item counts as whole from the first second.
    private static func reachable(_ caseFile: CaseFile, discoverable: Set<EvidenceID>) -> CaseFile {
        var reachable = caseFile
        for i in reachable.evidence.indices where discoverable.contains(reachable.evidence[i].id) {
            reachable.evidence[i].availableAtStart = true
            reachable.evidence[i].pieces = nil
        }
        return reachable
    }

    // MARK: Structure

    private func checkBasics(_ c: CaseFile, _ errors: inout [String]) {
        if c.id.isEmpty { errors.append("Case id is empty.") }
        if c.title.isEmpty { errors.append("Case title is empty.") }
        if c.briefing.isEmpty { errors.append("Case briefing is empty.") }
        if c.setting.isEmpty { errors.append("Case setting is empty.") }
        if c.questionsPerSuspect <= 0 { errors.append("questionsPerSuspect must be positive.") }
        if c.suspects.isEmpty { errors.append("Case has no suspects.") }
    }

    private func checkIDs(_ c: CaseFile, _ errors: inout [String]) {
        duplicates(c.topics.map(\.id.rawValue)).forEach { errors.append("Duplicate topic id '\($0)'.") }
        duplicates(c.facts.map(\.id.rawValue)).forEach { errors.append("Duplicate fact id '\($0)'.") }
        duplicates(c.suspects.map(\.id.rawValue)).forEach { errors.append("Duplicate suspect id '\($0)'.") }
        duplicates(c.evidence.map(\.id.rawValue)).forEach { errors.append("Duplicate evidence id '\($0)'.") }
        duplicates(c.suspects.flatMap(\.memories).map(\.id.rawValue))
            .forEach { errors.append("Duplicate memory id '\($0)' (memory ids must be unique across suspects).") }
        for memory in c.suspects.flatMap(\.memories) where memory.id.rawValue.contains("/") {
            errors.append("Memory id '\(memory.id.rawValue)' must not contain '/'.")
        }
    }

    private func checkTopics(_ c: CaseFile, _ errors: inout [String]) {
        let topicIDs = Set(c.topics.map(\.id))
        let factIDs = Set(c.facts.map(\.id))
        for topic in c.topics {
            if topic.keywords.isEmpty { errors.append("Topic '\(topic.id.rawValue)' has no keywords.") }
            for keyword in topic.keywords where keyword.isEmpty || keyword != keyword.lowercased()
                || TopicMatcher.tokenize(keyword).isEmpty {
                errors.append("Topic '\(topic.id.rawValue)' keyword '\(keyword)' must be non-empty lowercase.")
            }
        }
        for fact in c.facts {
            for topic in fact.topics where !topicIDs.contains(topic) {
                errors.append("Fact '\(fact.id.rawValue)' references unknown topic '\(topic.rawValue)'.")
            }
        }
        for suspect in c.suspects {
            for memory in suspect.memories {
                if !topicIDs.contains(memory.topic) {
                    errors.append("Memory '\(memory.id.rawValue)' references unknown topic '\(memory.topic.rawValue)'.")
                }
                if let about = memory.about, !factIDs.contains(about) {
                    errors.append("Memory '\(memory.id.rawValue)' references unknown fact '\(about.rawValue)'.")
                }
            }
        }
    }

    private func checkSuspects(_ c: CaseFile, _ errors: inout [String]) {
        for suspect in c.suspects {
            let name = suspect.id.rawValue
            if suspect.name.isEmpty { errors.append("Suspect '\(name)' has no name.") }
            if suspect.memories.isEmpty { errors.append("Suspect '\(name)' has no memories.") }
            // The dontKnow line is the answer path for every topic without a memory.
            if suspect.fallbackLines.dontKnow.isEmpty { errors.append("Suspect '\(name)' has no dontKnow line.") }
            if suspect.fallbackLines.deflect.isEmpty { errors.append("Suspect '\(name)' has no deflect line.") }
            if suspect.fallbackLines.noEffect.isEmpty { errors.append("Suspect '\(name)' has no noEffect line.") }
            if suspect.persona.openers.isEmpty { errors.append("Suspect '\(name)' has no openers.") }
            for memory in suspect.memories {
                switch memory.policy {
                case .truthful(let text):
                    if text.isEmpty { errors.append("Memory '\(memory.id.rawValue)' has empty text.") }
                case .lie(let a, let b, let proofs), .withhold(let a, let b, let proofs):
                    if a.isEmpty || b.isEmpty { errors.append("Memory '\(memory.id.rawValue)' has empty text.") }
                    // A guarded memory may open by rapport alone (SF1).
                    if proofs.isEmpty, memory.guarded == nil {
                        errors.append("Memory '\(memory.id.rawValue)' can never be broken (no proofs).")
                    }
                }
            }
        }
    }

    private func checkProofReferences(_ c: CaseFile, _ errors: inout [String]) {
        let claimIDs = Set(c.allClaims.map(\.id))
        let evidenceIDs = Set(c.evidence.map(\.id))
        func check(_ proof: Proof, _ context: String) {
            switch proof {
            case .evidence(let id) where !evidenceIDs.contains(id):
                errors.append("\(context) references unknown evidence '\(id.rawValue)'.")
            case .claim(let id) where !claimIDs.contains(id):
                errors.append("\(context) references unknown claim '\(id.rawValue)'.")
            default: break
            }
        }
        for memory in c.suspects.flatMap(\.memories) {
            memory.breakingProofs.forEach { check($0, "Memory '\(memory.id.rawValue)'") }
        }
        for group in c.solution.requiredProof {
            group.anyOf.forEach { check($0, "Proof group '\(group.id.rawValue)'") }
        }
        for pair in c.contradictions {
            check(.claim(pair.a), "Contradiction")
            check(.claim(pair.b), "Contradiction")
            if pair.explanation.isEmpty { errors.append("Contradiction \(pair.a.rawValue) / \(pair.b.rawValue) has no explanation.") }
        }
    }

    private func checkSolution(_ c: CaseFile, _ errors: inout [String]) {
        let s = c.solution
        if !c.suspects.contains(where: { $0.id == s.culprit }) {
            errors.append("Solution culprit '\(s.culprit.rawValue)' is not a suspect.")
        }
        duplicates(s.requiredProof.map(\.id.rawValue)).forEach { errors.append("Duplicate proof group '\($0)'.") }
        for group in s.requiredProof where group.anyOf.isEmpty {
            errors.append("Proof group '\(group.id.rawValue)' is empty.")
        }
        if s.groupsNeededToSolve < 1 || s.groupsNeededToSolve > s.requiredProof.count {
            errors.append("groupsNeededToSolve must be between 1 and the number of proof groups.")
        }
        let words = TopicMatcher.tokenize(s.narrative).count
        if words > 80 { errors.append("Solution narrative is \(words) words; at most 80.") }
    }

    private func checkVocabulary(_ c: CaseFile, _ errors: inout [String]) {
        for (label, text) in authoredTexts(c) {
            for word in CaseVocabulary.bannedWords where CaseVocabulary.mentions(text, word) {
                errors.append("Banned word '\(word)' in \(label).")
            }
        }
    }

    private func authoredTexts(_ c: CaseFile) -> [(String, String)] {
        var texts: [(String, String)] = [("title", c.title), ("briefing", c.briefing), ("setting", c.setting)]
        // Topic keywords are matcher input only (never shown or sent to a model), so they may
        // include player words such as "stole"; the label is checked.
        texts += c.topics.map { ("topic \($0.id.rawValue)", $0.label) }
        texts += c.facts.map { ("fact \($0.id.rawValue)", ($0.place ?? "") + " " + $0.text) }
        texts += c.evidence.map { ("evidence \($0.id.rawValue)", $0.title + " " + $0.detail) }
        texts += c.evidence.flatMap { $0.pieces ?? [] }.map { ("piece \($0.id.rawValue)", $0.title + " " + $0.detail) }
        texts += c.contradictions.map { ("contradiction \($0.a.rawValue)", $0.explanation) }
        texts += [("solution", [c.solution.motive, c.solution.method, c.solution.narrative].joined(separator: " "))]
        texts += [("confession", c.solution.confession), ("non-confession", c.solution.nonConfession)]
        texts += [("location", c.meta.location), ("tagline", c.meta.tagline)]
        for s in c.suspects {
            let lines = [s.name, s.role, s.persona.voice, s.persona.demeanor] + s.persona.openers
                + [s.fallbackLines.dontKnow, s.fallbackLines.deflect, s.fallbackLines.noEffect]
            texts.append(("suspect \(s.id.rawValue)", lines.joined(separator: " ")))
        }
        texts += c.allClaims.map { ("claim \($0.id.rawValue)", $0.text) }
        return texts
    }

    // MARK: Authoring rules (PLAN-GAME 5.3)

    private static func words(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }

    private func checkLengths(_ c: CaseFile, _ errors: inout [String]) {
        for claim in c.allClaims where Self.words(claim.text) > Self.claimWords {
            errors.append("Claim '\(claim.id.rawValue)' is \(Self.words(claim.text)) words; at most \(Self.claimWords).")
        }
        for (label, text) in [("confession", c.solution.confession), ("non-confession", c.solution.nonConfession)] {
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                errors.append("Solution \(label) is empty.")
            } else if Self.words(text) > Self.confessionWords {
                errors.append("Solution \(label) is \(Self.words(text)) words; at most \(Self.confessionWords).")
            }
        }
        if c.meta.tagline.count > Self.taglineCharacters {
            errors.append("Tagline is \(c.meta.tagline.count) characters; at most \(Self.taglineCharacters).")
        }
    }

    private static func usedProofs(_ c: CaseFile) -> Set<Proof> {
        var used = Set<Proof>()
        for memory in c.suspects.flatMap(\.memories) { used.formUnion(memory.breakingProofs) }
        for group in c.solution.requiredProof { used.formUnion(group.anyOf) }
        return used
    }

    /// Every genuine item proves or breaks something.
    private func checkEvidenceUse(_ c: CaseFile, waivers: Set<String>, _ errors: inout [String]) {
        let used = Self.usedProofs(c)
        for item in c.evidence where !item.isDecoy && !used.contains(.evidence(item.id))
        && !waivers.contains("unused:\(item.id.rawValue)") {
            errors.append("Evidence '\(item.id.rawValue)' is used by no proof or proof group.")
        }
    }

    /// A decoy proves and breaks nothing and records no one. Every innocent suspect has something to hide,
    /// so a lie never singles out the culprit.
    private func checkDecoysAndInnocents(_ c: CaseFile, _ errors: inout [String]) {
        let used = Self.usedProofs(c)
        for item in c.evidence where item.isDecoy {
            if used.contains(.evidence(item.id)) { errors.append("Decoy '\(item.id.rawValue)' is used by a proof.") }
            if !item.whereabouts.isEmpty { errors.append("Decoy '\(item.id.rawValue)' records whereabouts.") }
        }
        for suspect in c.suspects where suspect.id != c.solution.culprit && !suspect.memories.contains(where: \.isDisclosable) {
            errors.append("Innocent suspect '\(suspect.id.rawValue)' has nothing to hide.")
        }
    }

    /// Torn evidence (D33): two to four pieces, each with its own fragment of a description that never gives
    /// away the whole; piece IDs unique in the case and distinct from evidence IDs; a decoy is never torn, a
    /// torn item is never in hand at the start, and a case has at most two.
    private func checkTorn(_ c: CaseFile, _ errors: inout [String]) {
        let torn = c.evidence.filter { $0.pieces != nil }
        if torn.count > Self.tornItemsPerCase {
            errors.append("\(torn.count) items are torn; at most \(Self.tornItemsPerCase).")
        }
        let evidenceIDs = Set(c.evidence.map(\.id.rawValue))
        let pieceIDs = torn.flatMap { $0.pieces ?? [] }.map(\.id.rawValue)
        duplicates(pieceIDs).forEach { errors.append("Duplicate piece id '\($0)'.") }
        for id in Set(pieceIDs).intersection(evidenceIDs).sorted() {
            errors.append("Piece id '\(id)' is also an evidence id.")
        }
        for item in torn {
            let name = item.id.rawValue
            let pieces = item.pieces ?? []
            if !Self.piecesPerItem.contains(pieces.count) {
                errors.append("Torn item '\(name)' has \(pieces.count) pieces; it must have "
                    + "\(Self.piecesPerItem.lowerBound) to \(Self.piecesPerItem.upperBound).")
            }
            if item.isDecoy { errors.append("Decoy '\(name)' is torn; a decoy is never torn.") }
            if item.availableAtStart { errors.append("Torn item '\(name)' is available at the start; its pieces are found.") }
            let whole = Self.folded(item.detail)
            var fragments = Set<String>()
            for piece in pieces {
                let fragment = Self.folded(piece.detail)
                if piece.id.rawValue.isEmpty { errors.append("A piece of '\(name)' has no id.") }
                if Self.folded(piece.title).isEmpty { errors.append("Piece '\(piece.id.rawValue)' has no title.") }
                if fragment.isEmpty {
                    errors.append("Piece '\(piece.id.rawValue)' has no fragment text.")
                } else if !fragments.insert(fragment).inserted {
                    errors.append("Piece '\(piece.id.rawValue)' repeats another piece's fragment text.")
                } else if !whole.isEmpty, fragment.contains(whole) {
                    errors.append("Piece '\(piece.id.rawValue)' contains the whole detail of '\(name)'.")
                }
            }
        }
    }

    /// Lowercased words joined by single spaces, for comparing a fragment with the whole.
    private static func folded(_ text: String) -> String {
        TopicMatcher.tokenize(text).joined(separator: " ")
    }

    private func checkGuarded(_ c: CaseFile, _ errors: inout [String]) {
        for memory in c.suspects.flatMap(\.memories) {
            guard let opensAt = memory.opensAt else { continue }
            if !(1...Rapport.cap).contains(opensAt) {
                errors.append("Guarded memory '\(memory.id.rawValue)' opens at \(opensAt); it must be 1...\(Rapport.cap).")
            }
            if !memory.isDisclosable { errors.append("Guarded memory '\(memory.id.rawValue)' has nothing to admit.") }
        }
    }

    /// Whereabouts and fact rooms name suspects and rooms that exist and sit on the case's clock; the truth
    /// never puts one person in two rooms.
    private func checkPlaces(_ c: CaseFile, _ errors: inout [String]) {
        let suspects = Set(c.suspects.map(\.id))
        let rooms = Set(c.meta.audio.rooms.keys)
        let span = c.meta.clockEnd - c.meta.clockStart
        if span <= 0 { errors.append("The clock ends before it starts.") }
        func check(_ place: Whereabouts, _ context: String) {
            if !suspects.contains(place.who) { errors.append("\(context) places unknown suspect '\(place.who.rawValue)'.") }
            if !rooms.isEmpty, !rooms.contains(place.room) { errors.append("\(context) names unknown room '\(place.room)'.") }
            if place.from < 0 || place.from > place.to || place.to > span {
                errors.append("\(context) runs \(place.from)...\(place.to), off the clock (0...\(span)).")
            }
        }
        for memory in c.suspects.flatMap(\.memories) {
            (memory.coverPlaces + memory.truthPlaces).forEach { check($0, "Memory '\(memory.id.rawValue)'") }
        }
        for item in c.evidence { item.whereabouts.forEach { check($0, "Evidence '\(item.id.rawValue)'") } }
        for fact in c.facts {
            for who in fact.who where !suspects.contains(who) {
                errors.append("Fact '\(fact.id.rawValue)' names unknown suspect '\(who.rawValue)'.")
            }
            if let room = fact.room, !rooms.isEmpty, !rooms.contains(room) {
                errors.append("Fact '\(fact.id.rawValue)' happens in unknown room '\(room)'.")
            }
            if let minute = fact.minute, minute < 0 || minute > span {
                errors.append("Fact '\(fact.id.rawValue)' at minute \(minute) is off the clock (0...\(span)).")
            }
        }
        let truth = Timeline.truth(caseFile: c)
        for (i, a) in truth.enumerated() {
            for b in truth[(i + 1)...] where a.who == b.who && a.room != b.room && a.minutes.overlaps(b.minutes) {
                errors.append("The truth puts '\(a.who.rawValue)' in '\(a.room)' and '\(b.room)' at minute \(max(a.from, b.from)).")
            }
        }
    }

    // MARK: Reachability and cost

    private func checkReachability(_ c: CaseFile, _ errors: inout [String]) {
        let model = PlannerModel(caseFile: c)
        let start = PlannerStart.fresh(caseFile: c, findable: [])
        let costs = model.costs(from: start)
        for suspect in c.suspects {
            for memory in suspect.memories where memory.isDisclosable {
                if costs[.claim(ClaimID(memory: memory.id, kind: .admission))] == nil {
                    errors.append("Memory '\(memory.id.rawValue)' can never be broken from the starting evidence.")
                }
            }
        }
        var reachableGroups = 0
        for group in c.solution.requiredProof {
            if group.anyOf.contains(where: { costs[$0] != nil }) {
                reachableGroups += 1
            } else {
                errors.append("Proof group '\(group.id.rawValue)' has no reachable proof.")
            }
        }
        for pair in c.contradictions {
            for id in [pair.a, pair.b] where costs[.claim(id)] == nil {
                errors.append("Contradiction claim '\(id.rawValue)' is unreachable.")
            }
        }
        let needed = c.solution.groupsNeededToSolve
        guard reachableGroups >= needed, needed > 0 else {
            errors.append("Not enough reachable proof groups to solve the case.")
            return
        }
        if SolutionPlanner.plan(caseFile: c, evidenceRooms: [:]) == nil {
            errors.append("The solution cannot be reached within \(c.questionsPerSuspect) questions per suspect.")
        }
        if c.meta.difficulty <= 3 {
            for memory in c.suspects.flatMap(\.memories) where memory.opensAt != nil
            && !model.isSolvable(from: start, unopenable: [memory.id]) {
                errors.append("Guarded memory '\(memory.id.rawValue)' is the only route to the solution; "
                    + "at difficulty \(c.meta.difficulty) a guarded memory must be optional.")
            }
        }
    }

    private func checkPar(_ c: CaseFile, measure: CaseMeasure, _ errors: inout [String]) {
        let par = c.meta.parQuestions
        guard par > 0, let cheapest = measure.cheapest else { return }
        if Double(par) < Self.parSlack * Double(cheapest) {
            errors.append("Par \(par) is below \(Self.parSlack) times the cheapest solution (\(cheapest) questions).")
        }
        if par > c.questionsPerSuspect * c.suspects.count {
            errors.append("Par \(par) is above the question cap (\(c.questionsPerSuspect * c.suspects.count)).")
        }
    }

    /// Campaign cases match their row of PLAN-GAME 2.2, pips included (a case's difficulty is its row's,
    /// not its place in the order). `concealed` is diorama data and is checked where the staging lives.
    private func checkRow(_ c: CaseFile, measure m: CaseMeasure, waivers: Set<String>, _ errors: inout [String]) {
        guard let row = DifficultyRow.campaign[c.meta.order] else { return }
        func check<T: Equatable>(_ knob: String, _ got: T, _ want: T) {
            guard got != want, !waivers.contains("row:\(knob)") else { return }
            errors.append("Difficulty: \(knob) is \(got), row \(c.meta.order) says \(want).")
        }
        check("difficulty", c.meta.difficulty, row.difficulty)
        check("suspects", m.suspects, row.suspects)
        check("rooms", m.rooms, row.rooms)
        check("genuine", m.genuine, row.genuine)
        check("decoys", m.decoys, row.decoys)
        check("redHerrings", m.redHerrings, row.redHerrings)
        check("chainDepth", m.chainDepth, row.chainDepth)
        if let deep = row.deepGroups { check("deepGroups", m.deepGroups, deep) }
        check("questions", c.questionsPerSuspect, row.questions)
        check("groupsNeeded", c.solution.groupsNeededToSolve, row.groupsNeeded)
        check("tell", c.meta.tellAllowed, row.tell)
        check("tutorial", c.meta.isTutorial, row.tutorial)
        check("par", c.meta.parQuestions, row.par)
        check("guarded", m.guarded, row.guarded)
        check("guardedRequired", m.guardedRequired, row.guardedRequired)
        check("freeConflicts", m.freeConflicts, row.freeConflicts)
    }

    // MARK: Measuring

    /// Measures a case whose findable items are already `availableAtStart`.
    private func measure(_ c: CaseFile) -> CaseMeasure? {
        let model = PlannerModel(caseFile: c)
        guard let chain = model.chainProfile() else { return nil }
        let start = PlannerStart.fresh(caseFile: c, findable: [])
        let guarded = c.suspects.flatMap(\.memories).filter { $0.opensAt != nil }.map(\.id)
        let plan = SolutionPlanner.plan(caseFile: c, evidenceRooms: [:])
        return CaseMeasure(
            suspects: c.suspects.count,
            rooms: c.meta.audio.rooms.count,
            genuine: c.evidence.filter { !$0.isDecoy }.count,
            decoys: c.evidence.filter(\.isDecoy).count,
            redHerrings: c.suspects.filter { suspect in
                suspect.id != c.solution.culprit
                    && suspect.memories.contains { if case .lie = $0.policy { true } else { false } }
            }.count,
            chainDepth: chain.depth,
            deepGroups: chain.deepGroups,
            guarded: guarded.count,
            guardedRequired: guarded.filter { !model.isSolvable(from: start, unopenable: [$0]) }.count,
            freeConflicts: Self.freeMarks(c).count,
            cheapest: plan.map(SolutionPlanner.cost(of:)))
    }

    /// The Evening Clock's marks over everything collectable without an admission: every item and every
    /// claim as first heard.
    static func freeMarks(_ c: CaseFile) -> [TimelineMark] {
        var notebook = c.evidence.map { NotebookEntry(id: UUID(), content: .evidence($0.id)) }
        for suspect in c.suspects {
            for memory in suspect.memories {
                let claim = memory.claim(of: suspect.id, disclosed: false)
                let statement = Statement(id: UUID(), suspect: suspect.id, text: claim.text, claims: [claim.id])
                notebook.append(NotebookEntry(id: UUID(), content: .statement(statement)))
            }
        }
        let spans = Timeline.spans(notebook: notebook, caseFile: c)
        return Timeline.marks(in: Timeline.conflicts(in: spans, caseFile: c))
    }

    private func duplicates(_ values: [String]) -> [String] {
        var seen = Set<String>(), dupes: [String] = []
        for value in values where !seen.insert(value).inserted && !dupes.contains(value) { dupes.append(value) }
        return dupes
    }
}

/// A case's measured difficulty (PLAN-GAME 2.1), as `CaseValidator.measure` reports it.
struct CaseMeasure: Sendable, Hashable {
    var suspects: Int
    var rooms: Int
    var genuine: Int
    var decoys: Int
    var redHerrings: Int
    /// The chain depth the easiest solution is forced through, and how many needed groups sit at it.
    var chainDepth: Int
    var deepGroups: Int
    var guarded: Int
    /// Guarded memories without which the case cannot be solved.
    var guardedRequired: Int
    /// Clock marks visible without breaking anyone.
    var freeConflicts: Int
    /// Questions in the planner's cheapest solution. Nil when no route fits the caps.
    var cheapest: Int?
}

/// One column of PLAN-GAME 2.2, the campaign's difficulty ramp (rows 6 and up: docs/DECISIONS.md, D16).
/// `difficulty` is the case's pips, checked against `meta.difficulty`; `rooms` is the diorama's room count,
/// checked against `meta.audio.rooms`; `deepGroups` is set only where the table says "twice".
struct DifficultyRow: Sendable, Hashable {
    var difficulty: Int
    var suspects: Int, rooms: Int, genuine: Int, decoys: Int, redHerrings: Int
    var chainDepth: Int, deepGroups: Int?
    var questions: Int, groupsNeeded: Int, tell: Bool, tutorial: Bool, par: Int
    var guarded: Int, guardedRequired: Int, concealed: Int, freeConflicts: Int

    /// By `CaseMeta.order`.
    static let campaign: [Int: DifficultyRow] = [
        1: .init(difficulty: 1, suspects: 3, rooms: 6, genuine: 5, decoys: 0, redHerrings: 1,
                 chainDepth: 0, deepGroups: nil,
                 questions: 10, groupsNeeded: 2, tell: true, tutorial: true, par: 14,
                 guarded: 1, guardedRequired: 0, concealed: 0, freeConflicts: 2),
        2: .init(difficulty: 2, suspects: 3, rooms: 5, genuine: 6, decoys: 1, redHerrings: 1,
                 chainDepth: 0, deepGroups: nil,
                 questions: 9, groupsNeeded: 2, tell: true, tutorial: false, par: 15,
                 guarded: 2, guardedRequired: 0, concealed: 1, freeConflicts: 2),
        3: .init(difficulty: 3, suspects: 4, rooms: 6, genuine: 7, decoys: 1, redHerrings: 2,
                 chainDepth: 1, deepGroups: nil,
                 questions: 8, groupsNeeded: 2, tell: true, tutorial: false, par: 18,
                 guarded: 2, guardedRequired: 0, concealed: 2, freeConflicts: 1),
        4: .init(difficulty: 4, suspects: 4, rooms: 8, genuine: 8, decoys: 2, redHerrings: 2,
                 chainDepth: 2, deepGroups: nil,
                 questions: 8, groupsNeeded: 3, tell: false, tutorial: false, par: 20,
                 guarded: 3, guardedRequired: 1, concealed: 3, freeConflicts: 1),
        5: .init(difficulty: 5, suspects: 5, rooms: 10, genuine: 9, decoys: 3, redHerrings: 3,
                 chainDepth: 2, deepGroups: 2,
                 questions: 7, groupsNeeded: 3, tell: false, tutorial: false, par: 24,
                 guarded: 4, guardedRequired: 2, concealed: 4, freeConflicts: 0),
        6: .init(difficulty: 4, suspects: 4, rooms: 6, genuine: 8, decoys: 2, redHerrings: 2,
                 chainDepth: 1, deepGroups: nil,
                 questions: 8, groupsNeeded: 3, tell: false, tutorial: false, par: 18,
                 guarded: 3, guardedRequired: 1, concealed: 3, freeConflicts: 1),
        7: .init(difficulty: 4, suspects: 5, rooms: 6, genuine: 9, decoys: 2, redHerrings: 3,
                 chainDepth: 2, deepGroups: 1,
                 questions: 8, groupsNeeded: 3, tell: false, tutorial: false, par: 22,
                 guarded: 3, guardedRequired: 1, concealed: 3, freeConflicts: 1),
    ]
}
