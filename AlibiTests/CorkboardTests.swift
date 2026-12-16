// AlibiTests/CorkboardTests.swift
// The deduction corkboard: geometry, string rules, and the desk against the scripted shipped case.
import Foundation
import Testing
import simd
@testable import Alibi

struct CorkboardGeometryTests {
    @Test func boardTakesTheViewShape() {
        let wide = CorkboardGeometry(aspect: 2, cardCount: 4)
        #expect(wide.board == SIMD2(2, 1))
        let tall = CorkboardGeometry(aspect: 0.5, cardCount: 4)
        #expect(tall.board == SIMD2(0.5, 1))
        // Extremes are clamped.
        #expect(CorkboardGeometry(aspect: 0.01, cardCount: 1).board.x == 0.4)
        #expect(CorkboardGeometry(aspect: .nan, cardCount: 1).board.x == 1)
    }

    @Test func narrowBoardsKeepTwoColumns() {
        let tall = CorkboardGeometry(aspect: 0.45, cardCount: 2)
        #expect(tall.card.x <= tall.board.x * 0.44 + 1e-5)
        // Shape is kept.
        #expect(abs(tall.card.x / tall.card.y - CorkboardGeometry.baseCard.x / CorkboardGeometry.baseCard.y) < 1e-4)
    }

    @Test func manyCardsShrinkDownToAFloor() {
        let few = CorkboardGeometry(aspect: 1.5, cardCount: 3)
        let many = CorkboardGeometry(aspect: 1.5, cardCount: 20)
        let lots = CorkboardGeometry(aspect: 1.5, cardCount: 500)
        #expect(few.cardScale == 1)
        #expect(many.cardScale < 1)
        #expect(lots.cardScale == CorkboardGeometry.minimumCardScale)
    }

    @Test(arguments: [0.46, 1.0, 2.1], [1, 5, 9, 16])
    func slotsKeepEveryCardOnTheCork(aspect: Float, count: Int) {
        let g = CorkboardGeometry(aspect: aspect, cardCount: count)
        let slots = g.slots(count: count)
        #expect(slots.count == count)
        for p in slots {
            #expect(abs(p.x) + g.card.x / 2 <= g.board.x / 2 + 1e-4)
            #expect(abs(p.y) + g.card.y / 2 <= g.board.y / 2 + 1e-4)
        }
        // First slot is top-left of the last.
        if count > 1, let first = slots.first, let last = slots.last {
            #expect(first.y >= last.y)
        }
    }

    @Test func slotsAreDistinct() {
        let g = CorkboardGeometry(aspect: 0.5, cardCount: 8)
        let slots = g.slots(count: 8)
        for i in slots.indices {
            for j in slots.indices where j > i {
                #expect(simd_distance(slots[i], slots[j]) > g.card.y * 0.5)
            }
        }
    }

    @Test func clampKeepsCardsInside() {
        let g = CorkboardGeometry(aspect: 1, cardCount: 1)
        let p = g.clamp([5, -5])
        #expect(p.x == g.board.x / 2 - g.card.x / 2)
        #expect(p.y == -(g.board.y / 2 - g.card.y / 2))
    }

    @Test func normalizedRoundTrips() {
        let g = CorkboardGeometry(aspect: 1.3, cardCount: 2)
        let p = SIMD2<Float>(0.1, -0.2)
        let back = g.boardPoint(normalized: g.normalized(p))
        #expect(simd_distance(p, back) < 1e-5)
        #expect(simd_distance(g.normalized(SIMD2(-g.board.x / 2, g.board.y / 2)), .zero) < 1e-5)
    }

    @Test func pickingPrefersTheTopCard() {
        let g = CorkboardGeometry(aspect: 1, cardCount: 2)
        let a = UUID(), b = UUID()
        let positions: [UUID: SIMD2<Float>] = [a: [0, 0], b: [0.05, 0]]
        #expect(g.card(at: [0.02, 0], positions: positions, order: [a, b]) == b)
        #expect(g.card(at: [0.02, 0], positions: positions, order: [b, a]) == a)
        #expect(g.card(at: [-g.card.x / 2 + 0.001, 0], positions: positions, order: [a, b]) == a)
        #expect(g.card(at: [0.45, 0.45], positions: positions, order: [a, b]) == nil)
    }

    @Test(arguments: [0.5, 1.0, 1.9])
    func viewPointsLandOnTheBoardWhereTheyAreDrawn(aspect: Float) {
        let g = CorkboardGeometry(aspect: aspect, cardCount: 1)
        let viewSize = SIMD2<Float>(400 * aspect, 400)
        let shot = g.cameraShot(aspect: aspect)
        for target in [SIMD2<Float>(0, 0), [0.1, 0.2], [-0.15, -0.3]] {
            guard let ndc = ShotPlanner.project(SIMD3(target.x, target.y, 0), shot: shot, aspect: aspect) else {
                Issue.record("Board point behind the camera")
                continue
            }
            let view = ShotPlanner.viewPoint(ndc: ndc, viewSize: viewSize)
            let back = g.boardPoint(viewPoint: view, viewSize: viewSize, shot: shot)
            #expect(back.map { simd_distance($0, target) < 1e-3 } == true)
        }
    }

    @Test(arguments: [0.45, 1.0, 2.2])
    func cameraSeesTheWholeBoard(aspect: Float) {
        let g = CorkboardGeometry(aspect: aspect, cardCount: 1)
        let shot = g.cameraShot(aspect: aspect)
        let h = g.halfBoard
        for corner in [SIMD3<Float>(-h.x, -h.y, 0), [h.x, -h.y, 0], [-h.x, h.y, 0], [h.x, h.y, 0]] {
            let ndc = ShotPlanner.project(corner, shot: shot, aspect: aspect)
            #expect(ndc.map { abs($0.x) <= 1 && abs($0.y) <= 1 } == true)
        }
    }

    @Test func threadSagsAtTheMiddleAndMeetsBothPins() {
        let a = SIMD2<Float>(-0.4, 0.1), b = SIMD2<Float>(0.4, 0.1)
        let points = CorkboardGeometry.threadPoints(from: a, to: b, sag: 0.1, lift: 0.02, segments: 10)
        #expect(points.count == 11)
        #expect(points.first == SIMD3(a.x, a.y, 0.02))
        #expect(points.last == SIMD3(b.x, b.y, 0.02))
        #expect(abs(points[5].y - (0.1 - 0.1 * 0.8)) < 1e-5)
        #expect(points.allSatisfy { $0.z == 0.02 })
    }

    @Test func glowingStringsAreTautAndClearedOnesSlack() {
        #expect(CorkboardGeometry.sag(for: .contradiction) < CorkboardGeometry.sag(for: .note))
        #expect(CorkboardGeometry.sag(for: .cleared) > CorkboardGeometry.sag(for: .note))
    }
}

struct CorkboardRulesTests {
    @Test func threadIdentityIgnoresOrder() {
        let a = UUID(), b = UUID()
        #expect(CorkThread(a, b, state: .note).id == CorkThread(b, a, state: .note).id)
        #expect(CorkThread(a, b, state: .note) == CorkThread(b, a, state: .note))
        #expect(CorkThread.key(a, b) == CorkThread.key(b, a))
    }

    @Test func tyingRules() {
        #expect(CorkboardRules.tie(.statement, .statement, existing: nil) == .check)
        #expect(CorkboardRules.tie(.statement, .statement, existing: .cleared) == .check)
        #expect(CorkboardRules.tie(.evidence, .statement, existing: nil) == .note)
        #expect(CorkboardRules.tie(.evidence, .evidence, existing: nil) == .note)
        #expect(CorkboardRules.tie(.statement, .statement, existing: .note) == .untie)
        #expect(CorkboardRules.tie(.evidence, .statement, existing: .note) == .untie)
        #expect(CorkboardRules.tie(.statement, .statement, existing: .contradiction) == .explain)
        #expect(CorkboardRules.tie(.statement, .statement, existing: .checking) == .wait)
    }

    private func statement(_ suspect: String, id: UUID = UUID()) -> (NotebookEntry, UUID) {
        let statementID = UUID()
        let entry = NotebookEntry(id: id, content: .statement(Statement(id: statementID, suspect: SuspectID(rawValue: suspect),
                                                                        text: "x", claims: [])))
        return (entry, statementID)
    }

    @Test func engineThreadsResolveStatementIDsToCards() {
        let (a, aStatement) = statement("a")
        let (b, _) = statement("b")
        let (c, _) = statement("c")
        let notebook = [
            a, b, c,
            NotebookEntry(id: UUID(), content: .contradiction(a: aStatement, b: b.id, explanation: "one")),
            NotebookEntry(id: UUID(), content: .contradiction(a: b.id, b: a.id, explanation: "dupe")),
            NotebookEntry(id: UUID(), content: .contradiction(a: c.id, b: UUID(), explanation: "dangling")),
        ]
        let threads = CorkboardRules.engineThreads(in: notebook)
        #expect(threads == [CorkThread(a.id, b.id, state: .contradiction)])
        #expect(CorkboardRules.explanation(for: b.id, a.id, in: notebook) == "one")
        #expect(CorkboardRules.explanation(for: a.id, c.id, in: notebook) == nil)
    }

    @Test func engineWinsOverLocalStrings() {
        let a = UUID(), b = UUID(), c = UUID()
        let engine = [CorkThread(a, b, state: .contradiction)]
        let local = [CorkThread(b, a, state: .checking), CorkThread(a, c, state: .note), CorkThread(a, UUID(), state: .note)]
        let merged = CorkboardRules.threads(engine: engine, local: local, cards: [a, b, c])
        #expect(merged == [CorkThread(a, b, state: .contradiction), CorkThread(a, c, state: .note)])
    }

    @Test func orderKeepsRememberedAndAddsNewOnTop() {
        let a = UUID(), b = UUID(), c = UUID(), gone = UUID()
        #expect(CorkboardRules.order(remembered: [b, gone, a], cards: [a, b, c]) == [b, a, c])
        #expect(CorkboardRules.raise(b, in: [b, a, c]) == [a, c, b])
    }

    @Test func contradictionEntriesAreNotCards() {
        let (a, _) = statement("a")
        let ev = NotebookEntry(id: UUID(), content: .evidence(EvidenceID(rawValue: "e")))
        let note = NotebookEntry(id: UUID(), content: .contradiction(a: a.id, b: ev.id, explanation: ""))
        let cards = CorkboardRules.cards(from: [a, ev, note]) { entry in
            CorkCard(id: entry.id, kind: .evidence, label: "", title: "", body: "", accent: .brass)
        }
        #expect(cards.map(\.id) == [a.id, ev.id])
    }
}

@MainActor
struct CorkboardDeskTests {
    private func makeStore() throws -> GameStore {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository())
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        return store
    }

    private func askAndPin(_ store: GameStore, _ suspect: String, _ question: String) async throws -> NotebookEntry {
        store.select(SuspectID(rawValue: suspect))
        store.draft = question
        store.send()
        await store.activeTurn?.value
        let reply = try #require(store.transcript(for: SuspectID(rawValue: suspect)).last)
        store.pin(messageID: reply.id)
        return try #require(store.notebook.last)
    }

    private func tap(_ desk: CorkboardDesk, _ a: NotebookEntry, _ b: NotebookEntry, _ store: GameStore) async {
        desk.tap(a.id, cards: store.corkCards(), store: store)
        desk.tap(b.id, cards: store.corkCards(), store: store)
        await desk.pendingCheck?.value
    }

    @Test func tyingAuthoredPairRecordsAContradictionAndGlows() async throws {
        let store = try makeStore()
        let vance = try await askAndPin(store, "vance", "Where were you after the toast?")
        let park = try await askAndPin(store, "park", "Did you pass the gift shop?")
        let desk = CorkboardDesk(caseID: "test")
        desk.aspect = 0.5

        desk.tap(vance.id, cards: store.corkCards(), store: store)
        #expect(desk.selected == vance.id)
        #expect(desk.snapshot(cards: store.corkCards(), notebook: store.notebook).selected == vance.id)
        desk.tap(park.id, cards: store.corkCards(), store: store)
        #expect(desk.selected == nil)
        #expect(desk.snapshot(cards: store.corkCards(), notebook: store.notebook).threads.first?.state == .checking)
        await desk.pendingCheck?.value

        #expect(store.corkContradictionCount == 1)
        let threads = desk.snapshot(cards: store.corkCards(), notebook: store.notebook).threads
        #expect(threads == [CorkThread(vance.id, park.id, state: .contradiction)])
        #expect(desk.message?.tone == .contradiction)

        // Tying it again explains, and records nothing new.
        await tap(desk, park, vance, store)
        #expect(store.corkContradictionCount == 1)
        #expect(desk.message?.tone == .contradiction)
    }

    @Test func unrelatedStatementsGoSlackAndDrop() async throws {
        let store = try makeStore()
        let a = try await askAndPin(store, "vance", "Tell me about the toast.")
        let b = try await askAndPin(store, "bell", "What about the sale?")
        let desk = CorkboardDesk(caseID: "test")
        desk.clearedLinger = .milliseconds(5)
        await tap(desk, a, b, store)
        #expect(store.corkContradictionCount == 0)
        #expect(desk.message?.tone == .cleared)
        #expect(desk.snapshot(cards: store.corkCards(), notebook: store.notebook).threads.first?.state == .cleared)
        await desk.pendingDrop?.value
        #expect(desk.snapshot(cards: store.corkCards(), notebook: store.notebook).threads.isEmpty)
    }

    @Test func evidenceStringsAreNotesThatUntie() async throws {
        let store = try makeStore()
        store.take(EvidenceID(rawValue: "till-log"))
        let evidence = try #require(store.notebook.last)
        let statement = try await askAndPin(store, "vance", "Where were you after the toast?")
        let desk = CorkboardDesk(caseID: "test")
        await tap(desk, evidence, statement, store)
        #expect(desk.pendingCheck == nil)
        #expect(desk.snapshot(cards: store.corkCards(), notebook: store.notebook).threads
            == [CorkThread(evidence.id, statement.id, state: .note)])
        await tap(desk, statement, evidence, store)
        #expect(desk.snapshot(cards: store.corkCards(), notebook: store.notebook).threads.isEmpty)
        #expect(store.corkContradictionCount == 0)
    }

    @Test func tappingTheSameCardTwiceDropsTheString() throws {
        let store = try makeStore()
        store.take(EvidenceID(rawValue: "till-log"))
        let card = try #require(store.notebook.last)
        let desk = CorkboardDesk(caseID: "test")
        desk.tap(card.id, cards: store.corkCards(), store: store)
        desk.tap(card.id, cards: store.corkCards(), store: store)
        #expect(desk.selected == nil)
        #expect(desk.snapshot(cards: store.corkCards(), notebook: store.notebook).threads.isEmpty)
    }

    @Test func draggingMovesACardAndRaisesIt() throws {
        let store = try makeStore()
        store.take(EvidenceID(rawValue: "till-log"))
        store.take(EvidenceID(rawValue: "key-log"))
        let desk = CorkboardDesk(caseID: "test")
        desk.aspect = 1
        let cards = store.corkCards()
        let before = desk.snapshot(cards: cards, notebook: store.notebook)
        let first = cards[0].id
        let start = try #require(before.positions[first])
        desk.handle(.dragBegan(start + [0.01, 0.01]), store: store)
        #expect(desk.lifted == first)
        desk.handle(.dragMoved(start + [0.11, -0.09]), store: store)
        desk.handle(.dragEnded, store: store)
        let after = desk.snapshot(cards: cards, notebook: store.notebook)
        #expect(simd_distance(try #require(after.positions[first]), start + [0.1, -0.1]) < 1e-4)
        #expect(after.order.last == first)
        #expect(desk.lifted == nil)
        // Places survive a reshaped board (rotation): the card keeps its relative spot.
        desk.aspect = 1.6
        let wide = desk.snapshot(cards: cards, notebook: store.notebook)
        let n1 = after.geometry.normalized(try #require(after.positions[first]))
        let n2 = wide.geometry.normalized(try #require(wide.positions[first]))
        #expect(simd_distance(n1, n2) < 1e-4)
    }

    @Test func cardsDescribeTheNotebook() throws {
        let store = try makeStore()
        store.take(EvidenceID(rawValue: "sale-memo"))
        let cards = store.corkCards()
        #expect(cards.count == 1)
        #expect(cards[0].kind == .evidence)
        #expect(cards[0].title == "Board sale memo")
        #expect(store.corkAccent(for: SuspectID(rawValue: "park")) == .parkMustard)
    }

    @Test func featureIsOnByDefault() {
        #expect(CorkboardFeature.isEnabled)
    }
}
