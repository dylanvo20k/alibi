import Foundation

/// Decides when two neighbouring suspects talk while the detective is busy with someone else, what they
/// talk about, and exactly which claims each may use. Pure and deterministic.
///
/// Rules:
/// - Only pairs whose rooms touch can talk (`pairs`, worked out from the scene).
/// - A pair talks after the detective has had `repliesBetweenConversations` counted replies from *other*
///   suspects since that pair last talked (or since the start): you have to leave them alone.
/// - Each pair talks at most `conversationsPerPair` times, each time about a topic both have a memory on
///   and that they have not discussed yet. Topics with more memories the player has not heard come first.
/// - Each speaker gets only its own memory on the topic, rendered in its current disclosure state, so a
///   cover stays a cover and an admission appears only once the detective has drawn it out.
struct OverheardPlanner: Sendable {
    static let repliesBetweenConversations = 2
    static let conversationsPerPair = 2

    /// Short reactions that close a conversation. They carry no facts, names or times.
    static let closers = [
        "Keep your voice down. The detective is just over there.",
        "Well. Let's leave it at that for now.",
        "Hm. We should not be seen whispering like this.",
    ]

    let caseFile: CaseFile
    let pairs: [SuspectPair]
    var repliesBetweenConversations = Self.repliesBetweenConversations
    var conversationsPerPair = Self.conversationsPerPair

    init(caseFile: CaseFile, pairs: [SuspectPair]) {
        self.caseFile = caseFile
        let known = Set(caseFile.suspects.map(\.id))
        var unique: [SuspectPair] = []
        for pair in pairs where pair.first != pair.second && known.contains(pair.first) && known.contains(pair.second)
            && !unique.contains(pair) {
            unique.append(pair)
        }
        self.pairs = unique
    }

    // MARK: When

    /// Counted replies (questions spent) per suspect.
    static func replyCounts(_ transcripts: [SuspectID: [ChatMessage]]) -> [SuspectID: Int] {
        transcripts.mapValues { messages in
            messages.filter { message in
                if case .suspect = message.author, message.reply?.countsAgainstLimit == true { return true }
                return false
            }.count
        }
    }

    /// Replies the detective got from suspects outside `pair` since the pair last talked.
    func timeAway(for pair: SuspectPair, counts: [SuspectID: Int], history: [OverheardRecord]) -> Int {
        let since = history.last { $0.plan.cue.pair == pair }?.repliesAtStart ?? [:]
        return caseFile.suspects.map(\.id).filter { !pair.contains($0) }.reduce(0) { total, id in
            total + max(0, (counts[id] ?? 0) - (since[id] ?? 0))
        }
    }

    /// The next conversation that is ready, or nil. When several pairs are ready, the one left alone
    /// longest goes first; ties follow the order of `pairs`. A pair never talks while one of them is
    /// with the detective (`busy`).
    func nextCue(transcripts: [SuspectID: [ChatMessage]], history: [OverheardRecord],
                 busy: SuspectID? = nil) -> OverheardCue? {
        let counts = Self.replyCounts(transcripts)
        let heard = heardMemories(transcripts: transcripts, history: history)
        var best: (cue: OverheardCue, away: Int)?
        for pair in pairs where busy.map({ !pair.contains($0) }) ?? true {
            let past = history.filter { $0.plan.cue.pair == pair }
            guard past.count < conversationsPerPair else { continue }
            let away = timeAway(for: pair, counts: counts, history: history)
            guard away >= repliesBetweenConversations else { continue }
            let discussed = Set(past.map(\.plan.cue.topic))
            guard let cue = cue(for: pair, excluding: discussed, heard: heard) else { continue }
            if best == nil || away > best!.away { best = (cue, away) }
        }
        return best?.cue
    }

    // MARK: What about

    /// Topics both suspects have a memory on, in case order.
    func sharedTopics(_ pair: SuspectPair) -> [TopicID] {
        guard let a = suspect(pair.first), let b = suspect(pair.second) else { return [] }
        let aTopics = Set(a.memories.map(\.topic))
        let bTopics = Set(b.memories.map(\.topic))
        return caseFile.topics.map(\.id).filter { aTopics.contains($0) && bTopics.contains($0) }
    }

    /// Memories whose story the player has already heard, from either the interviews or earlier conversations.
    func heardMemories(transcripts: [SuspectID: [ChatMessage]], history: [OverheardRecord]) -> Set<MemoryID> {
        var claims = transcripts.values.joined().flatMap { $0.reply?.claims ?? [] }
        claims += history.flatMap { $0.lines.flatMap(\.claims) }
        return Set(claims.compactMap(\.memoryID))
    }

    func cue(for pair: SuspectPair, excluding discussed: Set<TopicID>, heard: Set<MemoryID>) -> OverheardCue? {
        var best: (cue: OverheardCue, fresh: Int)?
        for topic in sharedTopics(pair) where !discussed.contains(topic) {
            let freshBy = pair.members.filter { id in
                memories(of: id, on: topic).contains { !heard.contains($0.id) }
            }
            let fresh = pair.members.reduce(0) { total, id in
                total + memories(of: id, on: topic).filter { !heard.contains($0.id) }.count
            }
            let cue = OverheardCue(pair: pair, topic: topic, opener: freshBy.first ?? pair.first)
            if best == nil || fresh > best!.fresh { best = (cue, fresh) }
        }
        return best?.cue
    }

    // MARK: Who says what

    /// The conversation for `cue`: opener, reply, and a closing reaction from the opener.
    /// `disclosed` is the set of memories the detective has already broken or unlocked.
    func plan(for cue: OverheardCue, disclosed: Set<MemoryID>, closerIndex: Int = 0, id: UUID = UUID()) -> OverheardPlan {
        let opener = cue.opener
        let replier = cue.pair.other(than: opener)
        let openerClaims = claims(of: opener, on: cue.topic, disclosed: disclosed)
        let replierClaims = claims(of: replier, on: cue.topic, disclosed: disclosed)
        let closer = Self.closers[((closerIndex % Self.closers.count) + Self.closers.count) % Self.closers.count]
        let beats = [
            OverheardBeat(speaker: opener, listener: replier, claims: openerClaims,
                          fallback: Self.spoken(openerClaims)),
            OverheardBeat(speaker: replier, listener: opener, claims: replierClaims,
                          fallback: Self.spoken(replierClaims)),
            OverheardBeat(speaker: opener, listener: replier, claims: [], fallback: closer),
        ].filter { !$0.fallback.isEmpty }
        let label = caseFile.topics.first { $0.id == cue.topic }?.label ?? cue.topic.rawValue
        return OverheardPlan(id: id, cue: cue, topicLabel: label, beats: beats)
    }

    /// The claims one suspect may use on a topic, at most `SuspectMind.maxClaimsPerRecall`.
    func claims(of id: SuspectID, on topic: TopicID, disclosed: Set<MemoryID>) -> [Claim] {
        Array(memories(of: id, on: topic)
            .map { $0.claim(of: id, disclosed: disclosed.contains($0.id)) }
            .prefix(SuspectMind.maxClaimsPerRecall))
    }

    static func spoken(_ claims: [Claim]) -> String {
        claims.map(\.text).joined(separator: " ")
    }

    // MARK: Private

    private func suspect(_ id: SuspectID) -> Suspect? {
        caseFile.suspects.first { $0.id == id }
    }

    private func memories(of id: SuspectID, on topic: TopicID) -> [Memory] {
        suspect(id)?.memories.filter { $0.topic == topic } ?? []
    }
}
