// AlibiTests/Engine/MindSnapshotTests.swift
// Saving and restoring a suspect's mind (PLAN-GAME 1.4, 8.4).
import Foundation
import Testing
@testable import Alibi

@Suite struct MindSnapshotTests {
    typealias M = MiniCase

    @Test func aFreshMindSnapshotsEmpty() async {
        #expect(await M.mind(M.make(), M.bo).snapshot() == MindSnapshot())
    }

    @Test func snapshotCarriesEverythingInOrder() async {
        let c = M.make()
        let bo = M.mind(c, M.bo)
        _ = await bo.recall(matching: "where")
        _ = await bo.register(.pressing)
        _ = await bo.present(M.ev("ticket"))
        _ = await bo.register(.pressing)
        _ = await bo.register(.pressing)
        let snapshot = await bo.snapshot()
        #expect(snapshot.disclosed == [M.memory("bo-where"), M.memory("bo-secret")])
        #expect(snapshot.servedOrder == [M.memory("bo-where")])
        #expect(snapshot.presentedText == ["The ticket. A ticket."])
        #expect(snapshot.rapport == 3)
        #expect(snapshot.shown == [M.ev("ticket")])
    }

    @Test func restoreBehavesExactlyLikeTheOriginal() async throws {
        let c = M.make()
        let original = M.mind(c, M.ada)
        _ = await original.register(.warm)
        _ = await original.present(M.ev("note"))
        _ = await original.recall(matching: "where and secret")
        let data = try JSONEncoder().encode(await original.snapshot())
        let restored = M.mind(c, M.ada, restoring: try JSONDecoder().decode(MindSnapshot.self, from: data))
        #expect(await restored.snapshot() == original.snapshot())
        #expect(await restored.allowedTerms() == original.allowedTerms())
        #expect(await restored.saidSoFar() == original.saidSoFar())
        // The next move opens the same memories on both (the note was shown before the save).
        #expect(await restored.register(.warm) == original.register(.warm))
        for topic in c.topics {
            #expect(await restored.recall(topic: topic.id) == original.recall(topic: topic.id))
        }
    }

    @Test func restoreDropsWhatTheSuspectDoesNotHave() async {
        let c = M.make()
        let snapshot = MindSnapshot(disclosed: [M.memory("bo-where"), M.memory("ada-secret"), M.memory("bo-hall"), M.memory("bo-where")],
                                    servedOrder: [M.memory("nobody"), M.memory("bo-hall")],
                                    presentedText: ["x"], rapport: 11, shown: [M.ev("ticket"), M.ev("ticket")])
        let bo = M.mind(c, M.bo, restoring: snapshot)
        let restored = await bo.snapshot()
        // ada-secret is not Bo's; bo-hall is truthful and cannot change.
        #expect(restored.disclosed == [M.memory("bo-where")])
        #expect(restored.servedOrder == [M.memory("bo-hall")])
        #expect(restored.rapport == 4)
        #expect(restored.shown == [M.ev("ticket")])
        #expect(await bo.rapport == 4)
        #expect(await bo.recall(matching: "secret").map(\.kind) == [.deflection], "restoring does not open anything")
    }

    @Test func oldSavesWithoutNewKeysStillLoad() throws {
        let json = #"{"disclosed":["bo-where"],"servedOrder":[],"presentedText":[],"rapport":2}"#
        let snapshot = try JSONDecoder().decode(MindSnapshot.self, from: Data(json.utf8))
        #expect(snapshot.disclosed == [M.memory("bo-where")] && snapshot.rapport == 2 && snapshot.shown.isEmpty)
        #expect(try JSONDecoder().decode(MindSnapshot.self, from: Data("{}".utf8)) == MindSnapshot())
    }
}
