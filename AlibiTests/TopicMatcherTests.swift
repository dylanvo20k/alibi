import Foundation
import Testing
@testable import Alibi

@Suite struct TopicMatcherTests {
    static func topic(_ id: String, _ keywords: [String]) -> Topic {
        Topic(id: TopicID(rawValue: id), label: id, keywords: keywords)
    }

    let matcher = TopicMatcher(topics: [
        topic("keys", ["key", "master key", "lent"]),
        topic("shop", ["gift shop", "shop", "till"]),
        topic("where", ["where were you", "where"]),
        topic("time", ["8:30"]),
        topic("bell", ["bell"]),
    ])

    private func ids(_ text: String, limit: Int = 3) -> [String] {
        matcher.topics(in: text, limit: limit).map(\.rawValue)
    }

    @Test func matchesOnWordBoundariesOnly() {
        #expect(ids("Is that a keyboard?") == [])
        #expect(ids("Where's the monkey?") == ["where"])
        #expect(ids("Show me the key.") == ["keys"])
    }

    @Test func caseInsensitive() {
        #expect(ids("THE MASTER KEY") == ["keys"])
    }

    @Test func pluralsMatch() {
        #expect(ids("Who has the keys?") == ["keys"])
        #expect(ids("Any shops open?") == ["shop"])
    }

    @Test func possessiveAndPunctuationSplit() {
        #expect(ids("Was it Bell's idea?") == ["bell"])
        #expect(ids("till—then what?") == ["shop"])
        #expect(ids("Was it Bell’s idea?") == ["bell"])
    }

    @Test func phrasesOutrankSingleWords() {
        // "where were you" (3) + "where" (1) beats "master key" (2) + "key" (1).
        #expect(ids("Where were you when the master key went missing?") == ["where", "keys"])
        // "gift shop" (2) + "shop" (1) = 3 beats "key" (1).
        #expect(ids("The key to the gift shop") == ["shop", "keys"])
    }

    @Test func tiesKeepCaseOrder() {
        #expect(ids("bell key") == ["keys", "bell"])
    }

    @Test func clockTimesMatchAsTokenSequences() {
        #expect(ids("What happened at 8:30?") == ["time"])
        #expect(ids("What happened at 8.30?") == ["time"])
        #expect(ids("What happened at 830?") == [])
    }

    @Test func limitIsRespected() {
        let text = "Where were you, what about the key, the shop and Bell at 8:30?"
        #expect(ids(text).count == 3)
        #expect(ids(text, limit: 1) == ["where"])
        #expect(ids(text, limit: 0) == [])
        #expect(ids(text, limit: 10).count == 5)
    }

    @Test func emptyAndUnmatchedText() {
        #expect(ids("") == [])
        #expect(ids("   ?!") == [])
        #expect(ids("Lovely weather tonight.") == [])
    }

    @Test func diacriticsFold() {
        #expect(ids("The kéy") == ["keys"])
    }

    @Test func tokenizer() {
        #expect(TopicMatcher.tokenize("Theo's 8:30 GIFT-shop") == ["theo", "s", "8", "30", "gift", "shop"])
    }

    @Test func shippedCaseCoversCommonQuestions() throws {
        let c = try EngineFixtures.halley()
        let m = TopicMatcher(topics: c.topics)
        func first(_ q: String) -> String? { m.topics(in: q).first?.rawValue }
        #expect(first("Where were you after the toast?") == "whereabouts")
        #expect(first("Who stole the lens?") == "lens")
        #expect(first("Did you borrow the master key?") == "keys")
        #expect(first("Were you in the gift shop?") == "gift-shop")
        #expect(first("Did you see anyone on the stairs?") == "stairs")
        #expect(first("What's in the archive?") == "archive")
        #expect(first("Why did you collect your camera bag from the coat check?") == "coat-check")
        #expect(first("Tell me about the sale memo") == "sale")
        #expect(first("Was the display case forced open?") == "display-case")
        #expect(first("What happened at the toast?") == "toast")
    }
}
