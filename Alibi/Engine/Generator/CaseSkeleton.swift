// Engine/Generator/CaseSkeleton.swift
// A complete, playable `CaseFile` from a seed and a location (PLAN-GAME SF5, layer 1). The plot is chosen
// first (who did it, who saw what, who covers for what); every line is then a template over that plot, so
// each lie and the proof that breaks it are exact. Template prose is a finished case, not a draft: the model
// may later reword single strings (`ColdCaseDresser`), never the plot.
import Foundation

/// Who plays which part. Never shown before the verdict.
struct ColdCasePlot: Codable, Sendable, Hashable {
    var culprit: SuspectID
    var witness: SuspectID
    var herring: SuspectID
    var bystander: SuspectID?
    var keyholder: SuspectID
    /// Innocents with a private matter of their own (every innocent has something to hide).
    var secretHolders: [SuspectID]
    var alibiRoom: String
    var hidingRoom: String
    var hidingContainer: String
    var eventMinute: Int
}

/// A generated case with everything the diorama, the cache and the tests need besides the case file.
struct GeneratedCase: Codable, Sendable {
    /// Bump when the same seed would give a different case; cached files of another version are regenerated.
    static let generatorVersion = 1

    struct Staging: Codable, Sendable, Hashable {
        var evidenceRooms: [String: String]          // evidence ID -> room ID
        var evidenceForms: [String: String]          // evidence ID -> `EvidenceForm` raw value
        var figureRooms: [String: String]            // suspect ID -> room ID
        var pronouns: [String: String]               // suspect ID -> "she" or "he", so the figure matches the text
        var prizeName: String
        var prizeRoom: String
        var hidingRoom: String
        var hidingContainer: String
        var hidingTitle: String
    }

    var seed: UInt64
    var templateID: String
    var theme: String
    var stagedOn: String?
    var difficulty: Int
    var rooms: [LocationTemplate.Room]
    var caseFile: CaseFile
    var plot: ColdCasePlot
    var staging: Staging
}

enum CaseSkeleton {
    /// PLAN-GAME 8.2: complete, template prose.
    static func make(seed: UInt64, template: LocationTemplate) -> CaseFile {
        generate(seed: seed, template: template, pools: .bundled).caseFile
    }

    /// Questions per suspect, by difficulty.
    static func questionCap(difficulty: Int) -> Int { [10, 9, 8][min(max(difficulty, 1), 3) - 1] }

    /// The case for `seed`. Difficulty 1...3; nil derives it from the seed.
    static func generate(seed: UInt64, template: LocationTemplate, pools: ColdCasePools, caseID: String? = nil,
                         difficulty: Int? = nil) -> GeneratedCase {
        var rng = ColdCaseRandom(seed: seed)
        let level = min(max(difficulty ?? Int(seed % 3) + 1, 1), 3)
        let draft = Draft(rng: &rng, template: template, pools: pools, difficulty: level)
        var file = draft.caseFile(id: caseID ?? "cold-seed-\(seed)")
        file.meta.parQuestions = ColdCaseRoute.par(file) ?? 0
        return GeneratedCase(seed: seed, templateID: template.id, theme: template.theme, stagedOn: template.stagedOn,
                             difficulty: level, rooms: template.rooms, caseFile: file, plot: draft.plot,
                             staging: draft.staging)
    }
}

extension ColdCasePools {
    /// The bundled pools; empty pools if the file is missing (every generation then traps in tests, never ships).
    static var bundled: ColdCasePools {
        (try? TemplateLibrary.pools()) ?? ColdCasePools(names: .init(she: [], he: [], family: []), personas: [],
                                                        motives: [], errands: [], secrets: [])
    }
}

// MARK: - Draft

/// One person in the case and how the others refer to them.
private struct Person {
    var slot: LocationTemplate.Slot
    var name: String
    var call: String          // "Dr. Ashdown", "Ned", "Ms. Quarry"
    var first: String
    var initials: String
    var role: String
    var persona: ColdCasePools.PersonaSeed

    var id: SuspectID { SuspectID(rawValue: slot.id) }
    var subject: String { slot.pronoun == .she ? "she" : "he" }
    var object: String { slot.pronoun == .she ? "her" : "him" }
    var possessive: String { slot.pronoun == .she ? "her" : "his" }
}

private struct Draft {
    let template: LocationTemplate
    let difficulty: Int
    let plot: ColdCasePlot
    let people: [Person]
    let event: LocationTemplate.Event
    let prize: LocationTemplate.Prize
    let motive: ColdCasePools.Motive
    let errand: ColdCasePools.Errand
    let alibi: LocationTemplate.Alibi
    let activity: String
    let hiding: LocationTemplate.Hiding
    let secrets: [SuspectID: (ColdCasePools.Secret, LocationTemplate.Room)]
    let decoys: [LocationTemplate.Item]
    let ticket: Int
    let closedBefore: Int

    /// Minutes after `clockStart`.
    var t0: Int { plot.eventMinute }
    var tOut: Int { t0 + 5 }
    var tTaken: Int { t0 + 8 }
    var tHidden: Int { t0 + 13 }
    var tPass: Int { t0 + 15 }
    var tErrand: Int { t0 + 18 }
    var tHerringUp: Int { t0 + 20 }
    var tSecret: Int { t0 + 22 }
    var tSighting: Int { t0 + 25 }
    var tGather: Int { t0 + 30 }
    var tBack: Int { t0 + 28 }
    var tFound: Int { t0 + 45 }
    var tClosed: Int { t0 - closedBefore }

    init(rng: inout ColdCaseRandom, template: LocationTemplate, pools: ColdCasePools, difficulty: Int) {
        self.template = template
        self.difficulty = difficulty
        let slots = template.slots
        let keyholder = slots.first(where: \.isKeyholder) ?? slots[0]
        let culprit = rng.pick(slots)
        let innocents = slots.filter { $0.id != culprit.id }
        let witness: LocationTemplate.Slot, herring: LocationTemplate.Slot
        if culprit.id == keyholder.id {
            witness = rng.pick(innocents)
            herring = rng.pick(innocents.filter { $0.id != witness.id })
        } else {
            herring = rng.pick(innocents.filter { $0.id != keyholder.id })
            witness = rng.pick(innocents.filter { $0.id != herring.id })
        }
        let bystander = innocents.first { $0.id != witness.id && $0.id != herring.id }
        // Every innocent hides something: the herring its errand, a lending keyholder the loan; the rest a secret.
        let lender = culprit.id == keyholder.id ? nil : keyholder.id
        let holders = innocents.filter { $0.id != herring.id && $0.id != lender }.map { SuspectID(rawValue: $0.id) }

        event = rng.pick(template.events)
        prize = rng.pick(template.prizes)
        motive = rng.pick(pools.motives)
        errand = rng.pick(pools.errands)
        let alibi = rng.pick(template.alibis)
        self.alibi = alibi
        activity = rng.pick(alibi.activities)
        let hidings = template.hidings.filter { $0.room != alibi.room }
        let hiding = rng.pick(hidings.isEmpty ? template.hidings : hidings)
        self.hiding = hiding
        ticket = 100 + rng.index(below: 380)
        closedBefore = rng.pick([10, 15, 20])
        let eventMinute = rng.pick([75, 80, 85, 90, 95, 100])

        let secretPool = rng.pick(pools.secrets, count: holders.count)
        let secretIDs = template.secretRooms.filter { $0 != alibi.room && $0 != hiding.room }
        let secretRooms = rng.shuffled((secretIDs.isEmpty ? [template.corridorRoom] : secretIDs).compactMap(template.room))
        var secrets: [SuspectID: (ColdCasePools.Secret, LocationTemplate.Room)] = [:]
        for (index, holder) in holders.enumerated() where index < secretPool.count && !secretRooms.isEmpty {
            secrets[holder] = (secretPool[index], secretRooms[index % secretRooms.count])
        }
        self.secrets = secrets
        let decoyCount = min([0, 1, 2][difficulty - 1], template.decoys.count)
        decoys = rng.pick(template.decoys, count: decoyCount)

        // People: distinct family names and personas.
        let families = rng.pick(pools.names.family, count: slots.count)
        let personas = rng.pick(pools.personas, count: slots.count)
        var usedGiven = Set<String>()
        var people: [Person] = []
        for (index, slot) in slots.enumerated() {
            let pool = (slot.pronoun == .she ? pools.names.she : pools.names.he).filter { !usedGiven.contains($0) }
            let given = rng.pick(pool)
            usedGiven.insert(given)
            let family = families[index]
            let name = [slot.honorific, given, family].compactMap { $0 }.joined(separator: " ")
            let call: String = if let honorific = slot.honorific {
                "\(honorific) \(family)"
            } else if slot.isStaff {
                given
            } else {
                (slot.pronoun == .she ? "Ms. " : "Mr. ") + family
            }
            people.append(Person(slot: slot, name: name, call: call, first: given,
                                 initials: "\(given.prefix(1)).\(family.prefix(1)).", role: rng.pick(slot.roles),
                                 persona: personas[index % personas.count]))
        }
        self.people = people
        plot = ColdCasePlot(culprit: SuspectID(rawValue: culprit.id), witness: SuspectID(rawValue: witness.id),
                            herring: SuspectID(rawValue: herring.id), bystander: bystander.map { SuspectID(rawValue: $0.id) },
                            keyholder: SuspectID(rawValue: keyholder.id), secretHolders: holders.filter { secrets[$0] != nil },
                            alibiRoom: alibi.room, hidingRoom: hiding.room, hidingContainer: hiding.container,
                            eventMinute: eventMinute)
    }

    // MARK: Lookups

    func person(_ id: SuspectID) -> Person { people.first { $0.id == id } ?? people[0] }
    var culprit: Person { person(plot.culprit) }
    var witness: Person { person(plot.witness) }
    var herring: Person { person(plot.herring) }
    var keyholder: Person { person(plot.keyholder) }
    var keyholderDidIt: Bool { plot.culprit == plot.keyholder }

    func room(_ id: String) -> LocationTemplate.Room {
        template.room(id) ?? LocationTemplate.Room(id: id, title: id, phrase: id, archetype: "hall", tone: .hall)
    }
    var prizeRoom: LocationTemplate.Room { room(template.prizeRoom) }
    var gathering: LocationTemplate.Room { room(template.gatheringRoom) }
    var corridor: LocationTemplate.Room { room(template.corridorRoom) }
    var alibiRoom: LocationTemplate.Room { room(alibi.room) }
    var hidingRoom: LocationTemplate.Room { room(hiding.room) }

    /// "the Meridian Lens" mid-sentence; "The Meridian Lens" opens a sentence.
    var thePrize: String { Prose.lowerArticle(prize.title) }
    var short: String { prize.short }
    var theStand: String { "the " + template.stand.title.lowercased() }
    var theItem: String { "the " + template.access.item }
    var moment: String { event.moment }

    func clock(_ minute: Int) -> String { Prose.clock(template.clockStart + minute) }

    func fill(_ text: String) -> String {
        Prose.fill(text, [
            "prize": thePrize, "Prize": Prose.capitalizedFirst(thePrize), "short": short,
            "location": Prose.lowerArticle(template.location), "culprit": culprit.name, "call": culprit.call,
        ])
    }

    // MARK: IDs

    func t(_ s: String) -> TopicID { TopicID(rawValue: s) }
    func f(_ s: String) -> FactID { FactID(rawValue: s) }
    func e(_ s: String) -> EvidenceID { EvidenceID(rawValue: s) }
    func mid(_ who: SuspectID, _ topic: String) -> MemoryID { MemoryID(rawValue: "\(who.rawValue)-\(topic)") }
    func claim(_ who: SuspectID, _ topic: String, _ kind: ClaimKind) -> ClaimID { ClaimID(memory: mid(who, topic), kind: kind) }
    func secretTopic(_ who: SuspectID) -> String { "private-\(who.rawValue)" }

    // MARK: Case

    func caseFile(id: String) -> CaseFile {
        CaseFile(id: id, title: prize.title, briefing: briefing, setting: setting, topics: topics, facts: facts,
                 suspects: people.map(suspect), evidence: evidence, contradictions: contradictions, solution: solution,
                 questionsPerSuspect: CaseSkeleton.questionCap(difficulty: difficulty), meta: meta)
    }

    var meta: CaseMeta {
        var rooms: [String: CaseAudio.RoomTone] = [:]
        for room in template.rooms { rooms[room.id] = room.tone }
        var voices: [String: CaseAudio.VoiceTag] = [:]
        for person in people { voices[person.slot.id] = person.slot.voice }
        return CaseMeta(order: 0, revision: GeneratedCase.generatorVersion, location: template.location, tagline: tagline,
                        difficulty: difficulty, tellAllowed: difficulty < 3, parQuestions: 0, isTutorial: false,
                        clockStart: template.clockStart, clockEnd: template.clockStart + 180,
                        audio: CaseAudio(rooms: rooms, voices: voices))
    }

    var tagline: String {
        let options = [
            "\(Prose.capitalizedFirst(thePrize)) vanishes during the \(event.name).",
            "\(Prose.capitalizedFirst(thePrize)) vanishes at \(Prose.lowerArticle(template.location)).",
            "A prized \(short) vanishes during the \(event.name).",
            "A prized \(short) vanishes on a busy evening.",
        ]
        return options.first { $0.count <= 60 } ?? "Something precious vanishes."
    }

    var briefing: String {
        "Tonight \(Prose.lowerArticle(template.location)) held its \(event.name). \(Prose.capitalizedFirst(thePrize)), \(prize.description), "
            + "sat in \(theStand) in \(prizeRoom.phrase) during the \(clock(t0)) \(moment). At \(clock(tFound)) a guest found "
            + "\(theStand) open and the \(short) gone. No one was hurt and nothing was broken. \(Prose.number(people.count)) "
            + "people had the chance to take it. Question them, collect their statements, and show who took the "
            + "\(short) and how."
    }

    var setting: String {
        "\(template.location) is holding its \(event.name) this evening. The \(moment) took place in \(prizeRoom.phrase) at "
            + "\(clock(t0)), beside \(thePrize), which stood in \(theStand). At \(clock(tFound)) a guest found \(theStand) "
            + "open and the \(short) gone. A detective is now asking everyone about the evening."
    }

    // MARK: Topics

    var topics: [Topic] {
        var list = [
            Topic(id: t("whereabouts"), label: "Where they were", keywords: Prose.unique([
                "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where",
                "after the \(moment)", "all evening", "all night", "the whole time", "movements", "timeline",
                clock(tTaken), clock(tHidden)])),
            Topic(id: t("event"), label: "The \(clock(t0)) \(moment)", keywords: Prose.unique([
                moment, "the \(moment)", clock(t0), "last seen", "last saw", "guests", "party", "celebration"]
                + event.keywords)),
            Topic(id: t("prize"), label: prize.title, keywords: Prose.unique(prize.keywords + [
                short, "missing", "gone", "disappeared", "vanished", "stole", "steal", "stolen", "thief", "theft",
                "took", "taken", "who did it", "who took", clock(tFound), "discovered"])),
            Topic(id: t("stand"), label: template.standLabel, keywords: Prose.unique(template.standKeywords + [
                "opened", "forced", "scratched", "lock", "locked", "glass"])),
            Topic(id: t("alibi"), label: alibi.label, keywords: Prose.unique(alibi.keywords + [alibiRoom.title.lowercased(),
                clock(tClosed), "closed", "closing"])),
            Topic(id: t("access"), label: template.access.label, keywords: Prose.unique(template.access.keywords + [
                template.access.item, "borrow", "borrowed", "lend", "lent", "signed out", "sign out", "unlock", "unlocked",
                "access", clock(tOut), clock(tBack)])),
            Topic(id: t("motive"), label: motive.label, keywords: Prose.unique(motive.keywords + [
                "motive", "why would", "reason", "money", "objection", "objected"])),
            Topic(id: t("corridor"), label: corridor.title, keywords: Prose.unique([
                corridor.title.lowercased(), "see anyone", "saw anyone", "seen anyone", "notice anyone", "anyone",
                "someone", "somebody", "hurry", "hurrying", "in a hurry", clock(tSighting)])),
            Topic(id: t("hiding"), label: hidingRoom.title, keywords: Prose.unique(hiding.keywords + [
                hidingRoom.title.lowercased(), "hide", "hid", "hidden", "hiding", "where is it now",
                "where is the \(short) now"])),
            Topic(id: t("movement"), label: template.movement.label, keywords: Prose.unique(template.movement.keywords + [
                errand.thing, clock(tErrand), "collect", "collected"])),
        ]
        for holder in plot.secretHolders {
            guard let (secret, _) = secrets[holder] else { continue }
            list.append(Topic(id: t(secretTopic(holder)), label: secret.label,
                              keywords: Prose.unique(secret.keywords + [person(holder).first.lowercased() + " " + secret.keywords[0]])))
        }
        return list
    }

    // MARK: Facts

    var facts: [Fact] {
        let c = culprit, k = keyholder
        let out = keyholderDidIt
            ? "\(k.name) signs \(theItem) out of \(template.access.place) for \(k.object)self."
            : "\(k.name) signs \(theItem) out of \(template.access.place) and lends it to \(c.name), against the rules."
        let back = keyholderDidIt
            ? "\(k.name) signs \(theItem) back in."
            : "\(c.name) returns \(theItem) to \(k.name), who signs it back in."
        var list = [
            Fact(id: f("f-closed"), minute: tClosed, place: alibiRoom.title, text: Prose.capitalizedFirst(alibi.closer) + ".",
                 topics: [t("alibi")], room: alibiRoom.id, who: []),
            Fact(id: f("f-event"), minute: t0, place: prizeRoom.title,
                 text: "The \(moment) takes place beside \(thePrize), which stands in \(theStand). Most guests then go to \(gathering.phrase).",
                 topics: [t("event"), t("prize")], room: prizeRoom.id, who: people.map(\.id)),
            Fact(id: f("f-access"), minute: tOut, place: room(template.access.log.room).title, text: out,
                 topics: [t("access")], room: template.access.log.room, who: keyholderDidIt ? [k.id] : [k.id, c.id]),
            Fact(id: f("f-taken"), minute: tTaken, place: prizeRoom.title,
                 text: "\(c.name) opens \(theStand) with \(theItem) and takes the \(short).",
                 topics: [t("prize"), t("stand"), t("whereabouts")], room: prizeRoom.id, who: [c.id]),
            Fact(id: f("f-hidden"), minute: tHidden, place: hidingRoom.title,
                 text: "\(c.name) puts the \(short) \(hiding.phrase).", topics: [t("hiding"), t("prize")],
                 room: hidingRoom.id, who: [c.id]),
            Fact(id: f("f-witness-alibi"), minute: tPass, place: alibiRoom.title,
                 text: "\(witness.name) passes \(alibiRoom.phrase) and finds it closed: \(alibi.dark).",
                 topics: [t("alibi"), t("corridor")], room: alibiRoom.id, who: [witness.id]),
            Fact(id: f("f-errand"), minute: tErrand, place: room(template.movement.record.room).title,
                 text: "\(herring.name) collects a \(errand.thing) from \(template.movement.place).",
                 topics: [t("movement")], room: template.movement.record.room, who: [herring.id]),
            Fact(id: f("f-herring-up"), minute: tHerringUp, place: prizeRoom.title,
                 text: "\(herring.name) slips into \(prizeRoom.phrase) to \(errand.verb) the \(short) and finds \(theStand) already empty.",
                 topics: [t("whereabouts"), t("stand")], room: prizeRoom.id, who: [herring.id]),
            Fact(id: f("f-sighting"), minute: tSighting, place: corridor.title,
                 text: "\(witness.name) sees \(herring.name) hurrying by \(corridor.phrase).",
                 topics: [t("corridor")], room: corridor.id, who: [witness.id, herring.id]),
            Fact(id: f("f-back"), minute: tBack, place: room(template.access.log.room).title, text: back,
                 topics: [t("access")], room: template.access.log.room, who: keyholderDidIt ? [k.id] : [c.id, k.id]),
            Fact(id: f("f-found"), minute: tFound, place: prizeRoom.title,
                 text: "A guest finds \(theStand) open and the \(short) gone.", topics: [t("prize"), t("stand")],
                 room: prizeRoom.id, who: []),
            Fact(id: f("f-motive"), minute: nil, place: nil, text: fill(motive.fact), topics: [t("motive")], room: nil,
                 who: [c.id]),
        ]
        for holder in plot.secretHolders {
            guard let (secret, place) = secrets[holder] else { continue }
            let who = person(holder)
            list.append(Fact(id: f("f-\(secretTopic(holder))"), minute: tSecret, place: place.title,
                             text: "\(who.name) is \(secret.activity) in \(place.phrase); \(herring.name) sees it on the way back.",
                             topics: [t(secretTopic(holder))], room: place.id, who: [holder, herring.id]))
        }
        return list
    }

    // MARK: Suspects

    func suspect(_ me: Person) -> Suspect {
        var memories = [eventMemory(me), prizeMemory(me)]
        if me.id == plot.culprit {
            memories += culpritMemories()
        } else {
            if me.id == plot.witness { memories += witnessMemories() }
            if me.id == plot.herring { memories += herringMemories() }
            if me.id == plot.bystander { memories += bystanderMemories(me) }
            memories.append(rumorMemory(me))
            memories.append(accessMemory(me))
            if let secret = secretMemory(me) { memories.append(secret) }
        }
        let persona = me.persona
        return Suspect(id: me.id, name: me.name, role: me.role,
                       persona: Persona(voice: persona.voice, demeanor: persona.demeanor, openers: persona.openers,
                                        temperament: persona.temperament),
                       memories: memories,
                       fallbackLines: FallbackLines(dontKnow: persona.dontKnow, deflect: persona.deflect, noEffect: persona.noEffect))
    }

    private func memory(_ who: SuspectID, _ topic: String, about fact: String?, _ policy: LiePolicy,
                        cover: [Whereabouts] = [], truth: [Whereabouts] = []) -> Memory {
        Memory(id: mid(who, topic), topic: t(topic), about: fact.map { f($0) }, policy: policy, coverPlaces: cover,
               truthPlaces: truth)
    }

    private func at(_ who: SuspectID, _ room: String, _ from: Int, _ to: Int) -> Whereabouts {
        Whereabouts(who: who, room: room, from: from, to: to)
    }

    private func eventMemory(_ me: Person) -> Memory {
        // Each person remembers the moment in their own words.
        let index = people.firstIndex { $0.id == me.id } ?? 0
        let spot = ["near the back", "right beside the \(short)", "by the door", "close to the front"][index % 4]
        let seen = ["The \(short) was in \(theStand); I'm certain of it.",
                    "Everyone was looking at the \(short) in \(theStand).",
                    "The \(short) was right there in \(theStand), plain as day.",
                    "I remember the \(short) catching the light in \(theStand)."][(index + Int(t0 / 5)) % 4]
        let text = "I was in \(prizeRoom.phrase) for the \(clock(t0)) \(moment), \(spot). \(seen)"
        return memory(me.id, "event", about: "f-event", .truthful(text: text), truth: [at(me.id, prizeRoom.id, t0, t0 + 2)])
    }

    private func prizeMemory(_ me: Person) -> Memory {
        let text = me.slot.isStaff
            ? "\(Prose.capitalizedFirst(thePrize)) \(prize.lore). I have walked past it every day for years."
            : "\(Prose.capitalizedFirst(thePrize)) is the reason half the guests came tonight. I only ever saw it behind glass."
        return memory(me.id, "prize", about: nil, .truthful(text: text))
    }

    private func culpritMemories() -> [Memory] {
        let c = plot.culprit
        let alibiBreakers: [Proof] = [.evidence(e(alibi.record.id)), .claim(claim(plot.witness, "alibi", .truth))]
        let cover = [at(c, alibiRoom.id, t0 + 3, tFound)]
        let truth = [at(c, prizeRoom.id, tTaken - 1, tTaken + 1), at(c, hidingRoom.id, tHidden - 1, tHidden + 1),
                     at(c, gathering.id, tGather, tFound)]
        var list: [Memory] = [
            memory(c, "motive", about: "f-motive", .truthful(text: fill(motive.view))),
            memory(c, "whereabouts", about: "f-taken", .lie(
                cover: "Right after the \(moment) I went to \(alibiRoom.phrase) and spent my time \(activity). I was there until \(clock(tFound)), when I heard people calling from \(prizeRoom.phrase).",
                admission: "All right, I wasn't in \(alibiRoom.phrase); it had already closed. After the \(moment) I stayed behind in \(prizeRoom.phrase) on my own for a while, and then I went to \(hidingRoom.phrase).",
                brokenBy: alibiBreakers), cover: cover, truth: truth),
            memory(c, "alibi", about: "f-closed", .lie(
                cover: "I was in \(alibiRoom.phrase) from \(clock(t0 + 3)) until \(clock(tFound)), \(activity). Ask anyone.",
                admission: "\(Prose.capitalizedFirst(alibiRoom.phrase)) closed at \(clock(tClosed)), so I was never in there. I said it because I didn't want to talk about where I really was.",
                brokenBy: alibiBreakers), cover: cover, truth: truth),
        ]
        let hideUnlocks: [Proof]
        if keyholderDidIt {
            list.append(memory(c, "access", about: "f-access", .lie(
                cover: "\(Prose.capitalizedFirst(theItem)) stayed in \(template.access.place) all evening. I only sign it out when someone asks for it.",
                admission: "All right, I signed \(theItem) out myself at \(clock(tOut)) and kept it until \(clock(tBack)). Nobody asked me to.",
                brokenBy: [.evidence(e(template.access.log.id)), .evidence(e(template.stand.id))])))
            hideUnlocks = [.claim(claim(c, "access", .admission)), .evidence(e(template.access.log.id))]
        } else {
            list.append(memory(c, "access", about: "f-access", .lie(
                cover: "I never touched \(theItem) tonight. \(keyholder.first) keeps it, and that's where it belongs.",
                admission: "Yes, I asked \(keyholder.call) for \(theItem) at \(clock(tOut)). I said I needed something from \(hidingRoom.phrase), and I gave it back at \(clock(tBack)).",
                brokenBy: [.claim(claim(plot.keyholder, "access", .admission))])))
            hideUnlocks = [.claim(claim(plot.keyholder, "access", .admission)), .claim(claim(c, "access", .admission))]
        }
        list.append(memory(c, "hiding", about: "f-hidden", .withhold(
            deflection: "There's nothing in \(hidingRoom.phrase) but \(hiding.title) and dust. Nothing in there would interest you tonight.",
            admission: "I opened \(theStand) with \(theItem) and carried the \(short) to \(hidingRoom.phrase). It is \(hiding.phrase), perfectly safe. \(fill(motive.closing))",
            unlockedBy: hideUnlocks)))
        return list
    }

    private func witnessMemories() -> [Memory] {
        let w = plot.witness
        let h = herring
        let truth = [at(w, alibiRoom.id, tPass, tPass + 1), at(w, corridor.id, tSighting, tSighting + 1),
                     at(w, gathering.id, tGather, tFound)]
        return [
            memory(w, "whereabouts", about: "f-witness-alibi", .truthful(
                text: "After the \(moment) I \(witness.slot.walk), past \(alibiRoom.phrase) and then by \(corridor.phrase). From \(clock(tGather)) I stayed in \(gathering.phrase) until the shouting started at \(clock(tFound))."),
                   truth: truth),
            memory(w, "alibi", about: "f-witness-alibi", .truthful(
                text: "I walked past \(alibiRoom.phrase) at about \(clock(tPass)). \(Prose.capitalizedFirst(alibi.dark)), so nobody was in there."),
                   truth: [at(w, alibiRoom.id, tPass, tPass + 1)]),
            memory(w, "corridor", about: "f-sighting", .truthful(
                text: "Around \(clock(tSighting)) I saw \(h.call) by \(corridor.phrase), coming from \(prizeRoom.phrase) in a hurry. Nobody had any reason to be up there after the \(moment)."),
                   truth: [at(w, corridor.id, tSighting, tSighting + 1), at(h.id, corridor.id, tSighting, tSighting + 1)]),
            memory(w, "stand", about: nil, .truthful(
                text: "\(Prose.capitalizedFirst(theStand)) has a proper lock. Whoever opened it tonight used \(theItem), because there isn't a scratch on it.")),
            memory(w, "hiding", about: nil, .truthful(
                text: "\(Prose.capitalizedFirst(hidingRoom.phrase)) stays locked at night. You need \(theItem) to get in, same as for \(theStand).")),
        ]
    }

    private func herringMemories() -> [Memory] {
        let h = plot.herring
        let breakers: [Proof] = [.evidence(e(template.movement.record.id)), .claim(claim(plot.witness, "corridor", .truth))]
        let cover = [at(h, gathering.id, t0 + 3, tFound)]
        let truth = [at(h, template.movement.record.room, tErrand, tErrand + 1), at(h, prizeRoom.id, tHerringUp, tHerringUp + 2),
                     at(h, corridor.id, tSighting, tSighting + 1)]
        // Each private matter the herring saw is told in a different admission, so no line grows too long.
        func seen(by topic: String) -> String {
            plot.secretHolders.filter { sightingTopic(for: $0) == topic }.compactMap { holder -> String? in
                guard let (secret, place) = secrets[holder] else { return nil }
                let sighting = Prose.fill(secret.sighting, ["name": person(holder).call, "room": place.phrase])
                return " On my way I saw \(sighting)."
            }.joined()
        }
        return [
            memory(h, "whereabouts", about: "f-herring-up", .lie(
                cover: "After the \(moment) I went back to \(gathering.phrase) and stayed there all evening. I was \(herring.slot.wait).",
                admission: "Fine, I slipped back to \(prizeRoom.phrase) at about \(clock(tHerringUp)) to \(errand.verb) the \(short). \(Prose.capitalizedFirst(theStand)) was already open and empty, so I left at once.",
                brokenBy: breakers), cover: cover, truth: truth),
            memory(h, "movement", about: "f-errand", .lie(
                cover: "I left my things at \(template.movement.place) when I arrived and I'll collect them when I leave. There's nothing more to it.",
                admission: "I collected my \(errand.thing) from \(template.movement.place) at \(clock(tErrand)). I wanted to \(errand.verb) the \(short) \(errand.why).\(seen(by: "movement"))",
                brokenBy: breakers)),
            memory(h, "corridor", about: "f-sighting", .lie(
                cover: "I never went near \(corridor.phrase) tonight. Why would I?",
                admission: "Yes, that was me by \(corridor.phrase) at \(clock(tSighting)), on my way back from \(prizeRoom.phrase).\(seen(by: "corridor"))",
                brokenBy: breakers)),
        ]
    }

    private func bystanderMemories(_ me: Person) -> [Memory] {
        [memory(me.id, "whereabouts", about: nil, .truthful(
            text: "After the \(moment) I spent most of the evening in \(gathering.phrase), \(me.slot.wait). I heard the shouting at \(clock(tFound)) like everyone else."))]
    }

    private func rumorMemory(_ me: Person) -> Memory {
        memory(me.id, "motive", about: "f-motive", .truthful(text: fill(motive.rumor)))
    }

    private func accessMemory(_ me: Person) -> Memory {
        if me.id == plot.keyholder, !keyholderDidIt {
            let c = culprit
            return memory(me.id, "access", about: "f-access", .withhold(
                deflection: "Keys and passes are my job, and I keep a close eye on them. Everything was back where it belongs by the end of the night.",
                admission: "All right, I'll own it. \(c.call) asked me for \(theItem) at \(clock(tOut)) and I signed it out for \(c.object); \(c.subject) handed it back at \(clock(tBack)). I know I shouldn't have lent it.",
                unlockedBy: [.evidence(e(template.access.log.id)), .evidence(e(template.stand.id))]),
                          truth: [at(me.id, template.access.log.room, tOut, tOut + 1)])
        }
        return memory(me.id, "access", about: nil, .truthful(
            text: "Only \(keyholder.first) signs \(theItem) out of \(template.access.place). I never asked for it tonight."))
    }

    /// The herring admission that tells of this holder's private matter: the first in the corridor story, the
    /// second in the errand story.
    private func sightingTopic(for holder: SuspectID) -> String {
        (plot.secretHolders.firstIndex(of: holder) ?? 0) == 0 ? "corridor" : "movement"
    }

    private func secretMemory(_ me: Person) -> Memory? {
        guard let (secret, place) = secrets[me.id] else { return nil }
        let values = ["room": place.phrase, "time": clock(tSecret), "name": me.call]
        return memory(me.id, secretTopic(me.id), about: "f-\(secretTopic(me.id))", .withhold(
            deflection: Prose.fill(secret.deflection, values),
            admission: Prose.fill(secret.admission, values),
            unlockedBy: [.claim(claim(plot.herring, sightingTopic(for: me.id), .admission))]),
                      truth: [at(me.id, place.id, tSecret, tSecret + 2)])
    }

    // MARK: Evidence

    var evidence: [Evidence] {
        let k = keyholder
        let log = template.access.log
        let values = [
            "out": clock(tOut), "back": clock(tBack), "initials": k.initials, "closed": clock(tClosed),
            "number": String(ticket), "herring": herring.name, "thing": Prose.capitalizedFirst(errand.thing),
            "time": clock(tErrand), "item": Prose.capitalizedFirst(template.access.item),
        ]
        var list = [
            Evidence(id: e(template.stand.id), title: template.stand.title, detail: Prose.fill(template.stand.detail, values),
                     availableAtStart: false),
            Evidence(id: e(log.id), title: log.title, detail: Prose.fill(log.detail, values), availableAtStart: false,
                     whereabouts: [at(k.id, log.room, tOut, tOut + 1)]),
            Evidence(id: e(alibi.record.id), title: alibi.record.title, detail: Prose.fill(alibi.record.detail, values),
                     availableAtStart: false),
            Evidence(id: e(template.movement.record.id), title: template.movement.record.title,
                     detail: Prose.fill(template.movement.record.detail, values), availableAtStart: false,
                     whereabouts: [at(herring.id, template.movement.record.room, tErrand, tErrand + 1)]),
            Evidence(id: e(template.motiveRecord.id), title: fill(motive.recordTitle), detail: fill(motive.recordDetail),
                     availableAtStart: false),
        ]
        list += decoys.map {
            Evidence(id: e($0.id), title: $0.title, detail: Prose.fill($0.detail, values), availableAtStart: false, isDecoy: true)
        }
        return list
    }

    // MARK: Contradictions

    var contradictions: [AuthoredContradiction] {
        let c = plot.culprit, w = plot.witness, h = plot.herring
        var list = [
            AuthoredContradiction(a: claim(c, "whereabouts", .cover), b: claim(w, "alibi", .truth),
                                  explanation: "\(culprit.call) says \(culprit.subject) was in \(alibiRoom.phrase) after the \(moment), but \(witness.name) found it closed at \(clock(tPass))."),
            AuthoredContradiction(a: claim(c, "alibi", .cover), b: claim(w, "alibi", .truth),
                                  explanation: "\(culprit.call) claims a stay in \(alibiRoom.phrase), but \(witness.name) saw it closed and empty at \(clock(tPass))."),
            AuthoredContradiction(a: claim(h, "whereabouts", .cover), b: claim(w, "corridor", .truth),
                                  explanation: "\(herring.call) says \(herring.subject) stayed in \(gathering.phrase) all evening, but \(witness.name) saw \(herring.object) by \(corridor.phrase) at \(clock(tSighting))."),
            AuthoredContradiction(a: claim(h, "corridor", .cover), b: claim(w, "corridor", .truth),
                                  explanation: "\(herring.call) says \(herring.subject) never went near \(corridor.phrase), but \(witness.name) saw \(herring.object) there at \(clock(tSighting))."),
        ]
        if !keyholderDidIt {
            list.append(AuthoredContradiction(
                a: claim(c, "access", .cover), b: claim(plot.keyholder, "access", .admission),
                explanation: "\(culprit.call) says \(culprit.subject) never touched \(theItem), but \(keyholder.name) lent it to \(culprit.object) from \(clock(tOut)) to \(clock(tBack))."))
        }
        return list
    }

    // MARK: Solution

    var solution: Solution {
        let c = plot.culprit
        let he = culprit.subject, his = culprit.possessive
        let took = keyholderDidIt ? "signed out \(theItem)" : "borrowed \(theItem) from \(keyholder.first)"
        let narrative = "\(culprit.name) took \(thePrize). After the \(clock(t0)) \(moment) \(he) \(took), opened "
            + "\(theStand) and put the \(short) \(hiding.phrase). \(Prose.capitalizedFirst(his)) story about "
            + "\(alibiRoom.phrase) fell apart: it closed at \(clock(tClosed)). \(herring.call) did slip back to "
            + "\(errand.verb) it at \(clock(tHerringUp)), but the case was already empty. \(Prose.capitalizedFirst(he)) did it \(fill(motive.purpose))."
        var means: [Proof] = [.claim(claim(c, "access", .admission))]
        if !keyholderDidIt { means.insert(.claim(claim(plot.keyholder, "access", .admission)), at: 0) }
        var motiveProofs: [Proof] = [.evidence(e(template.motiveRecord.id)), .claim(claim(c, "motive", .truth))]
        motiveProofs += people.filter { $0.id != c }.map { .claim(claim($0.id, "motive", .truth)) }
        return Solution(
            culprit: c,
            motive: fill(motive.reason),
            method: "\(culprit.call) \(took), opened \(theStand) and put the \(short) \(hiding.phrase), then claimed to have been in \(alibiRoom.phrase).",
            narrative: narrative,
            requiredProof: [
                ProofGroup(id: .opportunity, anyOf: [.claim(claim(c, "whereabouts", .admission)),
                                                     .claim(claim(c, "alibi", .admission)),
                                                     .claim(claim(c, "hiding", .admission))]),
                ProofGroup(id: .means, anyOf: means),
                ProofGroup(id: .motive, anyOf: motiveProofs),
            ],
            groupsNeededToSolve: difficulty >= 3 ? 3 : 2,
            confession: "Yes. I took \(theItem) at \(clock(tOut)), opened \(theStand) and carried the \(short) to \(hidingRoom.phrase). It is \(hiding.phrase), quite safe. I did it \(fill(motive.purpose)).",
            nonConfession: "You have the right person, but you could not show it. The \(short) stays where it is until somebody can.")
    }

    // MARK: Staging

    var staging: GeneratedCase.Staging {
        var rooms: [String: String] = [:], forms: [String: String] = [:]
        let items = [template.stand, template.access.log, alibi.record, template.movement.record, template.motiveRecord] + decoys
        for item in items {
            rooms[item.id] = item.room
            forms[item.id] = item.form
        }
        var figures: [String: String] = [:], pronouns: [String: String] = [:]
        for person in people {
            figures[person.slot.id] = person.slot.room
            pronouns[person.slot.id] = person.slot.pronoun.rawValue
        }
        return GeneratedCase.Staging(evidenceRooms: rooms, evidenceForms: forms, figureRooms: figures, pronouns: pronouns, prizeName: prize.title,
                                     prizeRoom: template.prizeRoom, hidingRoom: hiding.room, hidingContainer: hiding.container,
                                     hidingTitle: hiding.title)
    }
}

// MARK: - Prose helpers

enum Prose {
    /// "8:35" for minutes after midnight (12-hour clock, no leading zero, no am/pm).
    static func clock(_ minutes: Int) -> String {
        let total = ((minutes % 1440) + 1440) % 1440
        var hour = total / 60 % 12
        if hour == 0 { hour = 12 }
        return String(format: "%d:%02d", hour, total % 60)
    }

    /// Replaces `{key}` with its value.
    static func fill(_ text: String, _ values: [String: String]) -> String {
        var result = text
        for (key, value) in values.sorted(by: { $0.key < $1.key }) {
            result = result.replacingOccurrences(of: "{\(key)}", with: value)
        }
        return result
    }

    static func capitalizedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    /// "The Meridian Lens" -> "the Meridian Lens"; other titles are left alone.
    static func lowerArticle(_ title: String) -> String {
        title.hasPrefix("The ") ? "the " + title.dropFirst(4) : title
    }

    static func number(_ n: Int) -> String {
        ["Zero", "One", "Two", "Three", "Four", "Five", "Six"][min(max(n, 0), 6)]
    }

    /// Lowercased, empty and repeated keywords dropped, order kept.
    static func unique(_ words: [String]) -> [String] {
        var seen = Set<String>()
        return words.map { $0.lowercased() }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
