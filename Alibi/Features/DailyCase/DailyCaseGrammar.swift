// Features/DailyCase/DailyCaseGrammar.swift
// The word pools a daily case is drawn from. Every entry is written to read well in any combination and
// to keep the case vocabulary rules (no banned words, no clock times outside the fixed timeline).
import Foundation

/// The three figure slots of the diorama. Each has a fixed look (and so a fixed kind of character), but
/// any of them can be the culprit on a given day.
enum DailySlot: String, CaseIterable, Sendable {
    /// Silver bun, glasses, a star chart under her arm: senior staff.
    case scholar = "vance"
    /// Flat cap, keys on his belt, a torch: the person who holds the master key.
    case keeper = "park"
    /// Slick hair and a bow tie: a guest.
    case guest = "bell"

    var suspectID: SuspectID { SuspectID(rawValue: rawValue) }
    var isStaff: Bool { self != .guest }
}

struct Pronouns: Hashable, Sendable {
    var subject: String      // she
    var object: String       // her
    var possessive: String   // her

    static let she = Pronouns(subject: "she", object: "her", possessive: "her")
    static let he = Pronouns(subject: "he", object: "him", possessive: "his")
}

struct DailyPersona: Sendable {
    var voice: String
    var demeanor: String
    var openers: [String]
    var dontKnow: String
    var deflect: String
    var noEffect: String
}

struct DailyObject: Sendable {
    var title: String         // "The Meridian Lens"
    var short: String         // "lens"
    var description: String   // "an antique brass telescope lens"
    var lore: String          // a sentence after the title, for the scholar: "was ground in 1874 ..."
    var keywords: [String]
}

struct DailyEvent: Sendable {
    var name: String          // "donor gala"
    var moment: String        // "toast"
}

struct DailyMotive: Sendable {
    var topicLabel: String
    var keywords: [String]
    var memoTitle: String
    /// `%O` the object, `%C` the culprit's full name.
    var memoDetail: String
    var fact: String
    /// Said by the culprit, truthfully. `%O` the object, `%o` its short name.
    var confession: String
    /// Said by the others. `%O` the object, `%C` how they name the culprit.
    var rumor: String
    /// The solution's motive line. `%C` the culprit's name, `%O` the object.
    var reason: String
    /// Closes the culprit's hiding admission, in the first person.
    var closing: String
    /// "to stop the sale": ends the reveal narrative.
    var purpose: String
}

struct DailyErrand: Sendable {
    var item: String          // "camera bag"
    var verb: String          // "photograph"
    var why: String           // "before it disappeared for good"
}

struct DailyAlibi: Sendable {
    var activity: String      // "counting the till"
    var excuse: String
}

enum DailyGrammar {
    // MARK: People

    static let scholarGiven = ["Harriet", "Eleanor", "Beatrice", "Rosalind", "Winifred", "Margaret", "Agatha", "Cordelia"]
    static let scholarFamily = ["Ashdown", "Whitlock", "Fairbairn", "Lowell", "Marlowe", "Thorne", "Pemberton", "Quayle"]
    static let scholarTitle = ["Dr.", "Prof."]
    static let scholarRoles = ["Curator of Pinecrest Observatory", "Head astronomer at Pinecrest", "Director of Pinecrest Observatory",
                               "Keeper of the observatory collection"]

    static let keeperGiven = ["Ned", "Walter", "Arlo", "Felix", "Gus", "Owen", "Rufus", "Silas"]
    static let keeperFamily = ["Okafor", "Brennan", "Duffy", "Kowalski", "Pryce", "Mendes", "Lindqvist", "Haddock"]
    static let keeperRoles = ["Night caretaker", "Night porter", "Building caretaker", "Groundskeeper and night watch"]

    static let guestGiven = ["Julian", "Rupert", "Sebastian", "Victor", "Edmund", "Laurence", "Oswald", "Percival"]
    static let guestFamily = ["Delacroix", "Ellery", "Ashford", "Montague", "Carrow", "Wexley", "Fairfax", "Lockhart"]
    static let guestRoles = ["Private collector and gala guest", "Wealthy donor and gala guest", "Travel writer and gala guest",
                             "Antique dealer and gala guest"]

    static let scholarPersonas = [
        DailyPersona(voice: "Precise and a little formal, like someone who has given a thousand tours. She speaks about the collection with obvious love.",
                     demeanor: "Composed and polite, with little patience for small talk.",
                     openers: ["Detective,", "As I said,", "Let me be precise.", "Very well."],
                     dontKnow: "I'm afraid I can't help you there. I didn't see anything about that.",
                     deflect: "I'd rather keep to the evening itself, Detective. Ask me about the gala.",
                     noEffect: "I don't see what that has to do with me."),
        DailyPersona(voice: "Brisk and clipped, a scientist who measures every word. She corrects small mistakes without meaning to.",
                     demeanor: "Impatient but scrupulously courteous.",
                     openers: ["Strictly speaking,", "Detective,", "To be exact,", "Well."],
                     dontKnow: "I have no data on that, I'm afraid.",
                     deflect: "That is beside the point, Detective. Keep to tonight.",
                     noEffect: "I fail to see the relevance."),
        DailyPersona(voice: "Warm and a little dreamy, quick to drift into stories about the night sky. She chooses her words with care.",
                     demeanor: "Gentle, distracted, and harder to rattle than she looks.",
                     openers: ["Oh, Detective,", "You see,", "Well now,", "Let me think."],
                     dontKnow: "I'm sorry, I simply wasn't paying attention to that.",
                     deflect: "Let's not wander off, Detective. Ask me about the evening.",
                     noEffect: "How curious. It means nothing to me, though."),
    ]

    static let keeperPersonas = [
        DailyPersona(voice: "Plain-spoken and practical, with short sentences and the odd dry joke. He knows every door and light switch in the building.",
                     demeanor: "Friendly and eager to help, a little nervous around important guests.",
                     openers: ["Well,", "Honestly,", "Right,", "Thing is,"],
                     dontKnow: "Couldn't tell you. I wasn't around for that part.",
                     deflect: "I'd rather stick to what happened tonight, if it's all the same.",
                     noEffect: "Doesn't ring any bells for me, sorry."),
        DailyPersona(voice: "Slow and careful, a man who has walked the same corridors for twenty years. He tells things in the order they happened.",
                     demeanor: "Steady and unhurried, wary of being blamed.",
                     openers: ["Now then,", "Let me see,", "Right you are,", "Way I remember it,"],
                     dontKnow: "That's not something I'd know about, sorry.",
                     deflect: "I keep to my own business, Detective. Ask me about my rounds.",
                     noEffect: "Can't say that means much to me."),
    ]

    static let guestPersonas = [
        DailyPersona(voice: "Smooth and talkative, fond of dropping the names of famous instruments. He sounds like a man used to getting his way at auctions.",
                     demeanor: "Charming and confident, and fond of talking about himself.",
                     openers: ["My dear detective,", "Look,", "Frankly,", "I assure you,"],
                     dontKnow: "I'm sure I couldn't say. I don't keep track of such things.",
                     deflect: "Let's not go down that road. Ask me something about the evening.",
                     noEffect: "Interesting, I'm sure, but it means nothing to me."),
        DailyPersona(voice: "Theatrical and quick-witted, with a story for every occasion. He laughs at his own jokes a beat too early.",
                     demeanor: "Jovial on the surface, defensive underneath.",
                     openers: ["Ha, Detective,", "Between us,", "Honestly now,", "Picture this:"],
                     dontKnow: "Not a clue, old friend. Not a clue.",
                     deflect: "Dull, dull. Ask me something about the party instead.",
                     noEffect: "Charming. Means nothing to me."),
    ]

    // MARK: Setting

    static let events = [
        DailyEvent(name: "donor gala", moment: "toast"),
        DailyEvent(name: "members' night", moment: "speech"),
        DailyEvent(name: "comet-watch fundraiser", moment: "toast"),
        DailyEvent(name: "winter star party", moment: "speech"),
        DailyEvent(name: "centenary dinner", moment: "unveiling"),
    ]

    static let objects = [
        DailyObject(title: "The Meridian Lens", short: "lens", description: "an antique brass telescope lens",
                    lore: "was ground in 1874 to watch the transit of Venus",
                    keywords: ["meridian", "lens", "telescope"]),
        DailyObject(title: "The Kepler Eyepiece", short: "eyepiece", description: "a jewelled brass eyepiece",
                    lore: "was made for the observatory's first great telescope",
                    keywords: ["kepler", "eyepiece", "jewel", "jewelled"]),
        DailyObject(title: "The Aurora Astrolabe", short: "astrolabe", description: "a gilded brass astrolabe",
                    lore: "was carried by sailors for two hundred years before it came to us",
                    keywords: ["aurora", "astrolabe", "gilded"]),
        DailyObject(title: "The Lyra Sextant", short: "sextant", description: "a polished brass sextant",
                    lore: "charted half the southern coast before it was given to the observatory",
                    keywords: ["lyra", "sextant", "polished"]),
        DailyObject(title: "The Polaris Compass", short: "compass", description: "an engraved brass compass",
                    lore: "belonged to the observatory's founder and never once pointed false",
                    keywords: ["polaris", "compass", "engraved", "needle"]),
        DailyObject(title: "The Orion Chronometer", short: "chronometer", description: "a brass ship's chronometer",
                    lore: "kept the observatory's time for sixty years",
                    keywords: ["orion", "chronometer", "clock", "timepiece"]),
        DailyObject(title: "The Vesper Medal", short: "medal", description: "a gold and brass astronomy medal",
                    lore: "was awarded to the observatory for its comet survey",
                    keywords: ["vesper", "medal", "gold", "award"]),
    ]

    static let motives = [
        DailyMotive(topicLabel: "The sale", keywords: ["sale", "sell", "selling", "sold", "buyer", "buy", "bought", "offer", "price", "auction", "private collection"],
                    memoTitle: "Board sale memo",
                    memoDetail: "The board approves selling %O to a private buyer next Monday. Minutes note that %C objected and asked for the objection to be recorded.",
                    fact: "The board has voted to sell %O to a private buyer next Monday.",
                    confession: "The board voted to sell the %o to a private buyer next Monday. I argued against it at every meeting, because it belongs here where the public can see it.",
                    rumor: "Word is the board wants to sell %O to some private buyer. %C was upset about it all week.",
                    reason: "%C could not bear to see %O sold to a private buyer and taken away from the observatory.",
                    closing: "No one can sell what no one can find.",
                    purpose: "to stop the sale"),
        DailyMotive(topicLabel: "The loan abroad", keywords: ["loan", "loaned", "abroad", "overseas", "museum", "shipping", "crate", "five years", "export"],
                    memoTitle: "Loan agreement",
                    memoDetail: "%O is to be crated on Friday and lent to a museum overseas for five years. A note in the margin says %C refused to sign.",
                    fact: "The board has agreed to lend %O to a museum overseas for five years, starting this Friday.",
                    confession: "The %o is meant to go overseas on Friday for five years. I refused to sign the papers. Five years is a lifetime for something so fragile.",
                    rumor: "They're shipping %O overseas on Friday. %C has been firmly against it from the start.",
                    reason: "%C would not let %O be crated and sent overseas for five years.",
                    closing: "Nobody can crate what isn't there on Friday.",
                    purpose: "to stop it going overseas"),
        DailyMotive(topicLabel: "The bank vault", keywords: ["vault", "bank", "insurance", "insured", "locked away", "storage", "display", "public"],
                    memoTitle: "Insurance letter",
                    memoDetail: "The insurers require %O to be moved to a bank vault next month and kept off display for good. %C has written twice to protest.",
                    fact: "The insurers have ordered %O to be moved to a bank vault next month, never to be shown again.",
                    confession: "Next month the insurers want the %o locked in a bank vault where nobody will ever see it again. I wrote to them twice. They didn't even reply.",
                    rumor: "Insurers want %O shut away in a bank vault. %C took that news very badly.",
                    reason: "%C could not stand to see %O shut away in a bank vault where no one would see it again.",
                    closing: "Better a box of star charts than a bank vault.",
                    purpose: "to keep it out of the vault"),
        DailyMotive(topicLabel: "The rival study", keywords: ["study", "rival", "university", "research", "team", "refused", "request", "approval", "letter"],
                    memoTitle: "Study approval letter",
                    memoDetail: "A rival university team is approved to take %O away for study, starting tomorrow. An earlier request by %C was turned down.",
                    fact: "A rival university team has been approved to take %O away for study, starting tomorrow.",
                    confession: "Tomorrow a rival team takes the %o away to study it. I asked for that chance for years and was turned down every time.",
                    rumor: "A university team is meant to take %O away tomorrow. %C asked for the same chance and got turned down.",
                    reason: "%C had been refused the chance to study %O and could not bear to hand it to a rival team.",
                    closing: "Let the rival team wait a little longer.",
                    purpose: "to keep it from the rival team"),
    ]

    static let errands = [
        DailyErrand(item: "camera bag", verb: "photograph", why: "up close before it was gone for good"),
        DailyErrand(item: "sketchbook", verb: "sketch", why: "properly, without a crowd around it"),
        DailyErrand(item: "magnifying glass", verb: "examine", why: "closely, just for a minute"),
        DailyErrand(item: "notebook", verb: "copy the engraving on", why: "while the room was quiet"),
    ]

    static let staffAlibis = [
        DailyAlibi(activity: "counting the till", excuse: "The volunteers had gone home and someone had to do it."),
        DailyAlibi(activity: "restocking the shelves", excuse: "Someone has to keep the place tidy."),
        DailyAlibi(activity: "checking the stock list", excuse: "It was a quiet moment to get it done."),
    ]

    static let guestAlibis = [
        DailyAlibi(activity: "looking through the postcards", excuse: "I wanted something to remember the evening by."),
        DailyAlibi(activity: "choosing a gift for my niece", excuse: "She adores anything with stars on it."),
    ]

    static let shopClosings = ["8:10", "8:15", "8:20", "8:25"]
    static let ticketNumbers = [12, 27, 33, 41, 58, 64]
}
