#if DEBUG
import Foundation

/// Debug only: `-AlibiCorkboardDemo YES` (with `-AlibiAutoplay notebook` and `-AlibiCorkboardOpen YES`) plays a
/// few board moves for screenshots: pins Vance's first story and Park's word on the gift shop, ties them
/// (the string glows), ties a piece of evidence as a note, and leaves a string in hand.
@MainActor
enum CorkboardDemo {
    static var isRequested: Bool { UserDefaults.standard.bool(forKey: "AlibiCorkboardDemo") }

    static func run(_ desk: CorkboardDesk, store: GameStore) async {
        let vance = SuspectID(rawValue: "vance"), park = SuspectID(rawValue: "park")
        // Vance's first reply (her cover story) from the autoplay question.
        guard let cover = store.transcript(for: vance).first(where: { store.canPin($0) }) else { return }
        store.pin(messageID: cover.id)
        guard let coverEntry = store.notebook.last else { return }
        store.select(park)
        // Selecting switches the panel to Talk, which would close the board that the notebook presents.
        store.boardTab = .notebook
        store.draft = "Did you pass the gift shop?"
        store.send()
        await store.activeTurn?.value
        guard let parkReply = store.transcript(for: park).last, store.canPin(parkReply) else { return }
        store.pin(messageID: parkReply.id)
        guard let parkEntry = store.notebook.last else { return }
        try? await Task.sleep(for: .milliseconds(800))

        let cards = store.corkCards()
        desk.tap(coverEntry.id, cards: cards, store: store)
        desk.tap(parkEntry.id, cards: cards, store: store)
        await desk.pendingCheck?.value
        if let till = store.notebook.first(where: { $0.content == .evidence(EvidenceID(rawValue: "till-log")) }) {
            desk.tap(till.id, cards: cards, store: store)
            desk.tap(coverEntry.id, cards: cards, store: store)
        }
        desk.dismissMessage()
        try? await Task.sleep(for: .milliseconds(300))
        await desk.pendingCheck?.value
        if CorkboardRules.explanation(for: coverEntry.id, parkEntry.id, in: store.notebook) != nil {
            desk.tap(parkEntry.id, cards: cards, store: store)
            desk.tap(coverEntry.id, cards: cards, store: store)
        }
        if let keys = store.notebook.first(where: { $0.content == .evidence(EvidenceID(rawValue: "key-log")) }) {
            desk.tap(keys.id, cards: cards, store: store)
        }
    }
}
#endif
