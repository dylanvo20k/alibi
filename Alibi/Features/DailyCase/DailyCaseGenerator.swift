// Features/DailyCase/DailyCaseGenerator.swift
// Builds a complete `CaseFile` for one day from the grammar. The plot always has the same skeleton, so it
// fits the observatory diorama: something is taken from the Dome Room display case after the 8:30 toast
// and hidden in the archive's star-chart box. What varies is who did it, why, who covers for what, and
// every name, object, motive and errand. The engine's `CaseValidator` must pass before a case is offered.
import Foundation

/// One generated character and how the others refer to them.
struct DailyCharacter: Sendable {
    var slot: DailySlot
    var name: String          // "Dr. Harriet Ashdown"
    var callName: String      // "Dr. Ashdown", "Ned", "Mr. Ellery"
    var first: String
    var initials: String      // "N.O."
    var role: String
    var pronouns: Pronouns
    var persona: DailyPersona

    var id: SuspectID { slot.suspectID }
}

/// The hidden shape of a day's case: who plays which part. Never shown before the verdict.
struct DailyPlot: Sendable {
    var culprit: DailySlot
    var witness: DailySlot
    var herring: DailySlot
    /// The slot that holds the master key. The culprit when the keeper did it.
    var keyholder: DailySlot { .keeper }
}

struct DailyCaseDraft: Sendable {
    var day: DailyCaseDay
    var salt: Int
    var plot: DailyPlot
    var characters: [DailySlot: DailyCharacter]
    var object: DailyObject
    var event: DailyEvent
    var motive: DailyMotive
    var caseFile: CaseFile
}

struct DailyCaseGenerator: Sendable {
    static let idPrefix = "daily-"

    static func caseID(for day: DailyCaseDay) -> String { idPrefix + day.description }

    static func isDaily(_ caseFile: CaseFile) -> Bool { caseFile.id.hasPrefix(idPrefix) }

    /// The draft for `day` and `salt`. Deterministic: same inputs, same case, on every device.
    func draft(for day: DailyCaseDay, salt: Int = 0) -> DailyCaseDraft {
        var rng = SeededGenerator(seed: day.seed(salt: salt))

        let culprit = rng.pick(DailySlot.allCases)
        let innocents = DailySlot.allCases.filter { $0 != culprit }
        let witness: DailySlot
        switch culprit {
        case .keeper: witness = rng.pick(innocents)
        default: witness = .keeper  // the keyholder saw the corridors on the round
        }
        let herring = innocents.first { $0 != witness } ?? .guest
        let plot = DailyPlot(culprit: culprit, witness: witness, herring: herring)

        let event = rng.pick(DailyGrammar.events)
        let object = rng.pick(DailyGrammar.objects)
        let motive = rng.pick(DailyGrammar.motives)
        let characters = makeCharacters(&rng, event: event)
        let alibi = rng.pick(culprit.isStaff ? DailyGrammar.staffAlibis : DailyGrammar.guestAlibis)
        let errand = rng.pick(DailyGrammar.errands)
        let closing = rng.pick(DailyGrammar.shopClosings)
        let ticket = rng.pick(DailyGrammar.ticketNumbers)

        let writer = Writer(day: day, plot: plot, people: characters, object: object, event: event, motive: motive,
                            alibi: alibi, errand: errand, shopClosed: closing, ticket: ticket)
        return DailyCaseDraft(day: day, salt: salt, plot: plot, characters: characters, object: object, event: event,
                              motive: motive, caseFile: writer.caseFile())
    }

    /// Errors from the engine validator, with all evidence treated as findable in the scene.
    func problems(with caseFile: CaseFile) -> [String] {
        CaseValidator().validate(caseFile, discoverable: Set(caseFile.evidence.map(\.id)))
    }

    /// The first draft for `day` that the engine proves solvable, trying a few salts. Nil if none passes.
    func validDraft(for day: DailyCaseDay, attempts: Int = 8) -> DailyCaseDraft? {
        for salt in 0..<attempts {
            let draft = draft(for: day, salt: salt)
            if problems(with: draft.caseFile).isEmpty { return draft }
        }
        return nil
    }

    // MARK: People

    private func makeCharacters(_ rng: inout SeededGenerator, event: DailyEvent) -> [DailySlot: DailyCharacter] {
        let sGiven = rng.pick(DailyGrammar.scholarGiven), sFamily = rng.pick(DailyGrammar.scholarFamily)
        let title = rng.pick(DailyGrammar.scholarTitle)
        let kGiven = rng.pick(DailyGrammar.keeperGiven), kFamily = rng.pick(DailyGrammar.keeperFamily)
        let gGiven = rng.pick(DailyGrammar.guestGiven), gFamily = rng.pick(DailyGrammar.guestFamily)
        func initials(_ a: String, _ b: String) -> String { "\(a.prefix(1)).\(b.prefix(1))." }
        return [
            .scholar: DailyCharacter(slot: .scholar, name: "\(title) \(sGiven) \(sFamily)", callName: "\(title) \(sFamily)",
                                     first: sGiven, initials: initials(sGiven, sFamily),
                                     role: rng.pick(DailyGrammar.scholarRoles), pronouns: .she,
                                     persona: rng.pick(DailyGrammar.scholarPersonas)),
            .keeper: DailyCharacter(slot: .keeper, name: "\(kGiven) \(kFamily)", callName: kGiven,
                                    first: kGiven, initials: initials(kGiven, kFamily),
                                    role: rng.pick(DailyGrammar.keeperRoles), pronouns: .he,
                                    persona: rng.pick(DailyGrammar.keeperPersonas)),
            .guest: DailyCharacter(slot: .guest, name: "\(gGiven) \(gFamily)", callName: "Mr. \(gFamily)",
                                   first: gGiven, initials: initials(gGiven, gFamily),
                                   role: rng.pick(DailyGrammar.guestRoles), pronouns: .he,
                                   persona: rng.pick(DailyGrammar.guestPersonas)),
        ]
    }
}

// MARK: - Writer

/// Turns a plot into case text. Every line is a template over the plot, so the lie chains are exact.
private struct Writer {
    let day: DailyCaseDay
    let plot: DailyPlot
    let people: [DailySlot: DailyCharacter]
    let object: DailyObject
    let event: DailyEvent
    let motive: DailyMotive
    let alibi: DailyAlibi
    let errand: DailyErrand
    let shopClosed: String
    let ticket: Int

    var culprit: DailyCharacter { person(plot.culprit) }
    var witness: DailyCharacter { person(plot.witness) }
    var herring: DailyCharacter { person(plot.herring) }
    var keeper: DailyCharacter { person(.keeper) }
    var keeperDidIt: Bool { plot.culprit == .keeper }

    func person(_ slot: DailySlot) -> DailyCharacter {
        people[slot] ?? DailyCharacter(slot: slot, name: slot.rawValue, callName: slot.rawValue, first: slot.rawValue,
                                       initials: "", role: "", pronouns: .he, persona: DailyGrammar.guestPersonas[0])
    }

    /// "the Meridian Lens" mid-sentence.
    var theObject: String { "the " + object.title.dropFirst(4) }
    var o: String { object.short }
    var m: String { event.moment }

    /// `%O` the object (capitalised at the start of a sentence), `%o` its short name, `%C` the culprit.
    func fill(_ template: String, culprit name: String) -> String {
        var text = template
        if text.hasPrefix("%O") { text = object.title + text.dropFirst(2) }
        return text.replacingOccurrences(of: "%O", with: theObject)
            .replacingOccurrences(of: "%o", with: o)
            .replacingOccurrences(of: "%C", with: name)
    }

    // MARK: IDs

    func t(_ s: String) -> TopicID { TopicID(rawValue: s) }
    func f(_ s: String) -> FactID { FactID(rawValue: s) }
    func e(_ s: String) -> EvidenceID { EvidenceID(rawValue: s) }
    func mid(_ who: DailySlot, _ topic: String) -> MemoryID { MemoryID(rawValue: "\(who.rawValue)-\(topic)") }
    func claim(_ who: DailySlot, _ topic: String, _ kind: ClaimKind) -> ClaimID {
        ClaimID(memory: mid(who, topic), kind: kind)
    }

    // MARK: Case

    func caseFile() -> CaseFile {
        CaseFile(
            id: DailyCaseGenerator.caseID(for: day),
            title: object.title,
            briefing: briefing,
            setting: setting,
            topics: topics,
            facts: facts,
            suspects: DailySlot.allCases.map(suspect),
            evidence: evidence,
            contradictions: contradictions,
            solution: solution,
            questionsPerSuspect: 10)
    }

    var briefing: String {
        "Tonight Pinecrest Observatory held its \(event.name), from 7 to 10 pm. \(object.title), \(object.description), "
            + "sat in its display case in the Dome Room during the 8:30 \(m). At 9:15 a guest found the case open and the "
            + "\(o) gone. No one was hurt and nothing was broken. Three people had the chance to take it. Question them, "
            + "collect their statements, and show who took the \(o) and how."
    }

    var setting: String {
        "Pinecrest Observatory is holding its \(event.name) this evening, from 7 to 10 pm. Guests mingle in the reception "
            + "hall, and the \(m) was given in the Dome Room at 8:30, beside \(theObject), \(object.description) on "
            + "display there. At 9:15 a guest found the display case open and the \(o) gone. A detective is now asking "
            + "everyone about the evening."
    }

    // MARK: Topics

    var topics: [Topic] {
        [
            Topic(id: t("whereabouts"), label: "Where they were", keywords: [
                "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where", "were you",
                "after the \(m)", "all evening", "all night", "the whole time", "during", "between", "went", "go", "leave",
                "left", "stay", "stayed", "doing", "timeline", "movements", "8:35", "8:40", "8:45", "8:50", "9:00", "9:05",
                "9:10"]),
            Topic(id: t("toast"), label: "The 8:30 \(m)", keywords: unique([
                m, "toast", "speech", "unveiling", "glass", "raised", "cheers", "champagne", "8:30", "last seen",
                "last saw", "gala", "party", "celebration", "guests", "dinner", "fundraiser"])),
            Topic(id: t("object"), label: object.title, keywords: unique(object.keywords + [
                "brass", "antique", "missing", "gone", "disappeared", "vanished", "stole", "steal", "stolen", "thief",
                "theft", "took", "take", "taken", "who did it", "who took", "culprit", "9:15", "found", "discovered",
                "where is it"])),
            Topic(id: t("display-case"), label: "The display case", keywords: [
                "display case", "case", "display", "cabinet glass", "glass case", "opened", "open", "forced", "broken",
                "scratched", "velvet", "stand", "lock", "locked"]),
            Topic(id: t("gift-shop"), label: "The gift shop", keywords: [
                "gift shop", "shop", "till", "till log", "register", "cash", "counting", "count", "counted", "souvenir",
                "store", "shutter", "closed", "drawer", "receipts", "volunteer", "postcards", "shelves", "stock",
                shopClosed]),
            Topic(id: t("keys"), label: "The master key", keywords: [
                "key", "master key", "key cabinet", "key log", "keyring", "belt", "borrow", "borrowed", "lend", "lent",
                "loan", "signed out", "sign out", "signed", "initials", "unlock", "unlocked", "access"]),
            Topic(id: t("motive"), label: motive.topicLabel, keywords: unique(motive.keywords + [
                "board", "memo", "money", "motive", "objection", "objected", "vote", "voted", "why"])),
            Topic(id: t("stairs"), label: "The stairs and corridors", keywords: [
                "stairs", "staircase", "east stairs", "steps", "upstairs", "landing", "corridor", "hallway", "round",
                "rounds", "patrol", "see anyone", "saw anyone", "seen anyone", "see", "saw", "seen", "notice",
                "noticed", "anyone", "someone", "somebody", "hurry", "8:55"]),
            Topic(id: t("archive"), label: "The archive", keywords: [
                "archive", "archives", "storage", "store room", "storeroom", "basement", "downstairs",
                "service corridor", "hide", "hid", "hidden", "hiding", "box", "star charts", "charts",
                "where is the \(o) now"]),
            Topic(id: t("coat-check"), label: "The coat check", keywords: unique([
                "coat", "coat check", "cloakroom", "ticket", "ticket \(ticket)", "bag", "8:48"]
                + errand.item.split(separator: " ").map(String.init).filter { $0.count > 3 } + [errand.item])),
        ]
    }

    private func unique(_ words: [String]) -> [String] {
        var seen = Set<String>()
        return words.map { $0.lowercased() }.filter { seen.insert($0).inserted }
    }

    // MARK: Facts

    var facts: [Fact] {
        let key = keeperDidIt
            ? "\(keeper.name) signs the master key out of the key cabinet for himself."
            : "\(keeper.name) signs the master key out of the key cabinet and lends it to \(culprit.name), against the rules."
        let returned = keeperDidIt
            ? "\(keeper.name) signs the master key back into the cabinet."
            : "\(culprit.name) returns the master key to \(keeper.name), who signs it back in."
        return [
            Fact(id: f("f-gala-opens"), minute: 0, place: "Reception hall", text: "The \(event.name) opens in the reception hall.", topics: [t("toast")]),
            Fact(id: f("f-shop-closes"), minute: minutes(shopClosed), place: "Gift shop",
                 text: "A volunteer counts the till and closes the gift shop for the night.", topics: [t("gift-shop")]),
            Fact(id: f("f-toast"), minute: 90, place: "Dome Room",
                 text: "The \(m) is given beside \(theObject), which is in its display case. Most guests then go down to the reception hall.",
                 topics: [t("toast"), t("object")]),
            Fact(id: f("f-key-lent"), minute: 95, place: "Key cabinet", text: key, topics: [t("keys")]),
            Fact(id: f("f-taken"), minute: 98, place: "Dome Room",
                 text: "\(culprit.name) opens the display case with the master key and takes the \(o).",
                 topics: [t("object"), t("display-case"), t("whereabouts")]),
            Fact(id: f("f-hidden"), minute: 103, place: "Archive",
                 text: "\(culprit.name) puts the \(o) in a box of star charts in the archive.", topics: [t("archive"), t("object")]),
            Fact(id: f("f-witness-shop"), minute: 105, place: "Gift shop",
                 text: "\(witness.name) passes the gift shop and sees it dark with the shutter down.",
                 topics: [t("gift-shop"), t("stairs")]),
            Fact(id: f("f-herring-bag"), minute: 108, place: "Coat check",
                 text: "\(herring.name) collects a \(errand.item) from the coat check.", topics: [t("coat-check")]),
            Fact(id: f("f-herring-dome"), minute: 110, place: "Dome Room",
                 text: "\(herring.name) slips into the Dome Room to \(errand.verb) the \(o) and finds the case already empty.",
                 topics: [t("whereabouts"), t("display-case")]),
            Fact(id: f("f-witness-sees"), minute: 115, place: "East stairs",
                 text: "\(witness.name) sees \(herring.name) hurrying down the east stairs.", topics: [t("stairs")]),
            Fact(id: f("f-key-returned"), minute: 125, place: "Key cabinet", text: returned, topics: [t("keys")]),
            Fact(id: f("f-discovered"), minute: 135, place: "Dome Room",
                 text: "A guest finds the display case open and the \(o) gone.", topics: [t("object"), t("display-case")]),
            Fact(id: f("f-motive"), place: "Board room", text: fill(motive.fact, culprit: culprit.name), topics: [t("motive")]),
        ]
    }

    /// Minutes after 19:00 for "8:20".
    private func minutes(_ clock: String) -> Int {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return 80 }
        return (parts[0] + 12 - 19) * 60 + parts[1]
    }

    // MARK: Suspects

    func suspect(_ slot: DailySlot) -> Suspect {
        let me = person(slot)
        var memories: [Memory] = [toastMemory(slot), objectMemory(slot)]
        if slot == plot.culprit {
            memories += culpritMemories()
        } else if slot == plot.witness {
            memories += witnessMemories()
        } else {
            memories += herringMemories()
        }
        let persona = me.persona
        return Suspect(
            id: me.id, name: me.name, role: me.role,
            persona: Persona(voice: persona.voice, demeanor: persona.demeanor, openers: persona.openers),
            memories: memories,
            fallbackLines: FallbackLines(dontKnow: persona.dontKnow, deflect: persona.deflect, noEffect: persona.noEffect))
    }

    private func memory(_ who: DailySlot, _ topic: String, about fact: String?, _ policy: LiePolicy) -> Memory {
        Memory(id: mid(who, topic), topic: t(topic), about: fact.map { f($0) }, policy: policy)
    }

    private func toastMemory(_ slot: DailySlot) -> Memory {
        let text = switch slot {
        case .scholar: "I was in the Dome Room for the 8:30 \(m), right beside the \(o). It was in its case, I'm certain of it."
        case .keeper: "I stood at the back of the Dome Room for the \(m) at 8:30. The \(o) was sitting in its case, plain as day."
        case .guest: "I was in the Dome Room for the \(m) at 8:30, near the back. Everyone was looking at the \(o) in its case."
        }
        return memory(slot, "toast", about: "f-toast", .truthful(text: text))
    }

    private func objectMemory(_ slot: DailySlot) -> Memory {
        let text = switch slot {
        case .scholar: "\(object.title) \(object.lore). I have looked after it for years and would know it anywhere."
        case .keeper: "I dust round that case every morning. Never laid a finger on the \(o) itself, mind."
        case .guest: "\(object.title) is one of very few like it. I asked twice to see it up close and was turned down both times."
        }
        return memory(slot, "object", about: nil, .truthful(text: text))
    }

    private func culpritMemories() -> [Memory] {
        let c = plot.culprit
        let alibiBreakers: [Proof] = [.evidence(e("till-log")), .claim(claim(plot.witness, "gift-shop", .truth))]
        var list: [Memory] = [
            memory(c, "motive", about: "f-motive", .truthful(text: fill(motive.confession, culprit: culprit.name))),
            memory(c, "whereabouts", about: "f-taken", .lie(
                cover: "Right after the \(m) I went down to the gift shop, \(alibi.activity). I was there until 9:15, when I heard people calling from the Dome Room.",
                admission: "All right, I wasn't in the gift shop; it was already closed. After the \(m) I stayed behind in the Dome Room on my own for a while, and then I went downstairs.",
                brokenBy: alibiBreakers)),
            memory(c, "gift-shop", about: "f-shop-closes", .lie(
                cover: "I was in the gift shop from 8:30 until 9:15, \(alibi.activity). \(alibi.excuse)",
                admission: "The gift shop closed at \(shopClosed), so I was never in there. I mentioned it because I didn't want to talk about where I really was.",
                brokenBy: alibiBreakers)),
        ]
        let hideUnlocks: [Proof]
        if keeperDidIt {
            list.append(memory(c, "keys", about: "f-key-lent", .lie(
                cover: "The master key stayed in the key cabinet all evening. I only sign it out when someone asks for it.",
                admission: "All right, I signed the master key out myself at 8:35 and kept it until 9:05. Nobody asked me to.",
                brokenBy: [.evidence(e("key-log"))])))
            hideUnlocks = [.claim(claim(c, "keys", .admission)), .evidence(e("key-log"))]
        } else {
            list.append(memory(c, "keys", about: "f-key-lent", .lie(
                cover: "I never touched the master key tonight. \(keeper.first) keeps it on his belt, and that's where it belongs.",
                admission: "Yes, I asked \(keeper.first) for the master key at 8:35. I told him I needed something from the archive, and I gave it back to him at 9:05.",
                brokenBy: [.claim(claim(.keeper, "keys", .admission))])))
            hideUnlocks = [.claim(claim(.keeper, "keys", .admission)), .claim(claim(c, "keys", .admission))]
        }
        list.append(memory(c, "archive", about: "f-hidden", .withhold(
            deflection: "The archive is just old star charts and dusty boxes. There's nothing down there that would interest you tonight.",
            admission: "I opened the display case with the master key and carried the \(o) down to the archive. It is in a box of star charts, perfectly safe. \(motive.closing)",
            unlockedBy: hideUnlocks)))
        return list
    }

    private func witnessMemories() -> [Memory] {
        let w = plot.witness
        let walk = switch w {
        case .keeper: "did my round of the ground floor"
        case .scholar: "went to fetch my notes from the office"
        case .guest: "went for a breath of air along the ground floor"
        }
        let upThere = herring.slot.isStaff ? "Nobody was meant to be up there after the \(m)."
                                           : "Guests aren't meant to go up there after the \(m)."
        var list: [Memory] = [
            memory(w, "whereabouts", about: nil, .truthful(
                text: "After the \(m) I \(walk), past the gift shop and then by the east stairs. From 9:00 I stood by the front doors until the shouting started at 9:15.")),
            memory(w, "gift-shop", about: "f-witness-shop", .truthful(
                text: "I walked past the gift shop at about 8:45. The lights were off and the shutter was down, so nobody was in there.")),
            memory(w, "stairs", about: "f-witness-sees", .truthful(
                text: "Around 8:55 I saw \(herring.callName) coming down the east stairs from the Dome Room in a hurry. \(upThere)")),
            memory(w, "display-case", about: nil, .truthful(
                text: "That display case has a proper lock, and the glass won't lift without a key. Whoever opened it tonight had a key, because there isn't a scratch on it.")),
            memory(w, "archive", about: nil, .truthful(
                text: "The archive is at the end of the service corridor downstairs. You need the master key to get in, same as for the display case.")),
            memory(w, "motive", about: "f-motive", .truthful(text: fill(motive.rumor, culprit: culprit.callName))),
        ]
        if w == .keeper {
            let pronouns = culprit.pronouns
            list.append(memory(w, "keys", about: "f-key-lent", .withhold(
                deflection: "Keys are my job, and I keep a close eye on them. Every one of them was back where it belongs by the end of the night.",
                admission: "All right, I'll own it. \(culprit.callName) asked me for the master key at 8:35 and I signed it out for \(pronouns.object); \(pronouns.subject) handed it back at 9:05, and I know I shouldn't have lent it.",
                unlockedBy: [.evidence(e("key-log"))])))
        } else {
            list.append(memory(w, "keys", about: nil, .truthful(
                text: "Only \(keeper.first) signs the master key out of the cabinet. I never asked him for it tonight.")))
        }
        return list
    }

    private func herringMemories() -> [Memory] {
        let h = plot.herring
        let breakers: [Proof] = [.evidence(e("coat-ticket")), .claim(claim(plot.witness, "stairs", .truth))]
        let wait = h.isStaff ? "by the front doors, greeting the guests" : "by the dessert table, chatting with the other guests"
        return [
            memory(h, "motive", about: "f-motive", .truthful(text: fill(motive.rumor, culprit: culprit.callName))),
            memory(h, "keys", about: nil, .truthful(
                text: "I never had the master key tonight. \(keeper.first) keeps it on his belt.")),
            memory(h, "whereabouts", about: "f-herring-dome", .lie(
                cover: "After the \(m) I went back down to the reception hall and stayed there all evening. I was \(wait).",
                admission: "Fine, I slipped up to the Dome Room at about 8:50 to \(errand.verb) the \(o). The case was already open and empty, so I left at once, because I knew exactly how it would look.",
                brokenBy: breakers)),
            memory(h, "coat-check", about: "f-herring-bag", .lie(
                cover: "I left my things at the coat check when I arrived and I'll collect them when I leave. There's nothing more to it.",
                admission: "I collected my \(errand.item) from the coat check at 8:48. I wanted to \(errand.verb) the \(o) \(errand.why).",
                brokenBy: breakers)),
            memory(h, "stairs", about: "f-witness-sees", .lie(
                cover: "I never went near the stairs tonight. Why would I?",
                admission: "Yes, that was me on the east stairs just before 9:00. I was coming down from the Dome Room after finding the case empty.",
                brokenBy: breakers)),
        ]
    }

    // MARK: Evidence

    var evidence: [Evidence] {
        [
            Evidence(id: e("display-case"), title: "Display case",
                     detail: "The Dome Room display case was opened with a key. The lock is unmarked, the glass is intact, and the velvet stand is empty.",
                     availableAtStart: false),
            Evidence(id: e("till-log"), title: "Gift shop till log",
                     detail: "The register was counted and closed at \(shopClosed) pm by a volunteer. No entries after that time.",
                     availableAtStart: false),
            Evidence(id: e("key-log"), title: "Key cabinet log",
                     detail: "Master key signed out at 8:35 pm and returned at 9:05 pm. Initials: \(keeper.initials)",
                     availableAtStart: false),
            Evidence(id: e("coat-ticket"), title: "Coat-check ticket",
                     detail: "Ticket \(ticket), \(herring.name). \(errand.item.prefix(1).uppercased() + errand.item.dropFirst()) collected at 8:48 pm.",
                     availableAtStart: false),
            Evidence(id: e("sale-memo"), title: motive.memoTitle,
                     detail: fill(motive.memoDetail, culprit: culprit.name), availableAtStart: false),
        ]
    }

    // MARK: Contradictions

    var contradictions: [AuthoredContradiction] {
        let c = plot.culprit, w = plot.witness, h = plot.herring
        var list = [
            AuthoredContradiction(a: claim(c, "whereabouts", .cover), b: claim(w, "gift-shop", .truth),
                                  explanation: "\(culprit.callName) says \(culprit.pronouns.subject) was in the gift shop after the \(m), but \(witness.name) found the shop dark and shuttered at 8:45."),
            AuthoredContradiction(a: claim(c, "gift-shop", .cover), b: claim(w, "gift-shop", .truth),
                                  explanation: "\(culprit.callName) says \(culprit.pronouns.subject) was in the gift shop from 8:30 to 9:15, but \(witness.name) saw the shop dark and shuttered at 8:45."),
            AuthoredContradiction(a: claim(h, "whereabouts", .cover), b: claim(w, "stairs", .truth),
                                  explanation: "\(herring.callName) says \(herring.pronouns.subject) stayed in the reception hall all evening, but \(witness.name) saw \(herring.pronouns.object) coming down the east stairs from the Dome Room around 8:55."),
            AuthoredContradiction(a: claim(h, "stairs", .cover), b: claim(w, "stairs", .truth),
                                  explanation: "\(herring.callName) says \(herring.pronouns.subject) never went near the stairs, but \(witness.name) saw \(herring.pronouns.object) on the east stairs around 8:55."),
        ]
        if !keeperDidIt {
            list.append(AuthoredContradiction(
                a: claim(c, "keys", .cover), b: claim(.keeper, "keys", .admission),
                explanation: "\(culprit.callName) says \(culprit.pronouns.subject) never touched the master key, but \(keeper.name) says he lent it to \(culprit.pronouns.object) from 8:35 to 9:05."))
        }
        return list
    }

    // MARK: Solution

    var solution: Solution {
        let c = plot.culprit
        let he = culprit.pronouns.subject, His = culprit.pronouns.possessive.capitalized
        let means = keeperDidIt ? "signed the master key out at 8:35" : "borrowed the master key from \(keeper.first) at 8:35"
        let took = keeperDidIt ? "signed out the master key" : "borrowed the master key from \(keeper.first)"
        let narrative = "\(culprit.name) took \(theObject). After the 8:30 \(m) \(he) \(took), opened the display case and "
            + "hid the \(o) among the archive's star charts. \(His) gift shop story fell apart because the shop closed "
            + "at \(shopClosed). \(herring.callName) did sneak up to \(errand.verb) it at 8:50, but the case was already "
            + "empty. \(he.capitalized) did it \(motive.purpose)."
        var meansProofs: [Proof] = [.claim(claim(c, "keys", .admission))]
        // Statements only: two found items alone (the memo and the key log) must never solve the case.
        if !keeperDidIt { meansProofs.insert(.claim(claim(.keeper, "keys", .admission)), at: 0) }
        return Solution(
            culprit: c.suspectID,
            motive: fill(motive.reason, culprit: culprit.callName),
            method: "\(culprit.callName) \(means), opened the display case, and hid the \(o) in a box of star charts in the archive, then said \(he) had been in the gift shop.",
            narrative: narrative,
            requiredProof: [
                ProofGroup(id: .opportunity, anyOf: [.claim(claim(c, "whereabouts", .admission)),
                                                     .claim(claim(c, "gift-shop", .admission)),
                                                     .claim(claim(c, "archive", .admission))]),
                ProofGroup(id: .means, anyOf: meansProofs),
                ProofGroup(id: .motive, anyOf: [.evidence(e("sale-memo")), .claim(claim(c, "motive", .truth)),
                                                .claim(claim(plot.witness, "motive", .truth)),
                                                .claim(claim(plot.herring, "motive", .truth))]),
            ],
            groupsNeededToSolve: 2)
    }
}
