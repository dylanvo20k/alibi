import Foundation
import Testing
@testable import Alibi

@Suite("Morning paper press")
@MainActor
struct MorningPaperPressTests {
    /// Counts the pages it writes; otherwise writes the template page.
    final class CountingWriter: FrontPageWriting, @unchecked Sendable {
        private let lock = NSLock()
        private var _count = 0
        var count: Int { lock.withLock { _count } }

        func write(_ brief: HeadlineBrief) async -> FrontPage {
            lock.withLock { _count += 1 }
            return await TemplateFrontPageWriter().write(brief)
        }
    }

    /// Never finishes on its own; only cancellation ends it.
    struct SlowWriter: FrontPageWriting {
        func write(_ brief: HeadlineBrief) async -> FrontPage {
            try? await Task.sleep(for: .seconds(60))
            return await TemplateFrontPageWriter().write(brief)
        }
    }

    private func closedCase(accusingCulprit: Bool = true) async throws -> GameStore {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository(),
                              revealBeatDuration: .zero)
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        let caseFile = try #require(store.caseFile)
        let evidence = try #require(caseFile.evidence.first).id
        store.take(evidence)
        let entry = try #require(store.notebook.first { $0.content == .evidence(evidence) })
        let culprit = caseFile.solution.culprit
        let accused = accusingCulprit ? culprit : try #require(caseFile.suspects.first { $0.id != culprit }).id
        await store.accuse(Accusation(culprit: accused, cited: [entry], theory: ""))
        await store.revealTask?.value
        #expect(store.state?.verdict != nil)
        return store
    }

    @Test func writesOncePerVerdictAndCachesThePage() async throws {
        let store = try await closedCase()
        let writer = CountingWriter()
        let press = MorningPaperPress(makeWriter: { _, _ in writer }, render: { _ in nil })
        press.compose(for: store)
        await press.activeWrite?.value
        let first = try #require(press.page)
        press.compose(for: store)          // the sheet opens again
        await press.activeWrite?.value
        #expect(writer.count == 1)
        #expect(press.page == first)
        #expect(!store.generations.isBackgroundBusy)
    }

    @Test func resetForgetsThePage() async throws {
        let store = try await closedCase(accusingCulprit: false)
        let writer = CountingWriter()
        let press = MorningPaperPress(makeWriter: { _, _ in writer }, render: { _ in nil })
        press.compose(for: store)
        await press.activeWrite?.value
        #expect(press.page != nil)
        press.reset()
        #expect(press.page == nil)
        #expect(press.key == nil)
        press.compose(for: store)
        await press.activeWrite?.value
        #expect(writer.count == 2)
    }

    @Test func writesOnTheGenerationLaneAndYieldsWhenPreempted() async throws {
        let store = try await closedCase()
        let press = MorningPaperPress(makeWriter: { _, _ in SlowWriter() }, render: { _ in nil })
        press.compose(for: store)
        #expect(press.isWriting)
        #expect(store.generations.isBackgroundBusy)
        store.generations.preemptBackground()
        #expect(!press.isWriting)
        #expect(press.page == nil)
        #expect(!store.generations.isBackgroundBusy)
    }

    @Test func busyLaneFallsBackToTheTemplate() async throws {
        let store = try await closedCase()
        let held = store.generations.beginBackground(foregroundBusy: false, preempt: {})
        let claim = try #require(held)
        let writer = CountingWriter()
        let press = MorningPaperPress(makeWriter: { _, _ in writer }, render: { _ in nil })
        press.compose(for: store)
        await press.activeWrite?.value
        #expect(writer.count == 0)
        #expect(press.page?.origin == .template)
        store.generations.end(claim)
    }

    @Test func noPageBeforeAVerdict() throws {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository())
        try store.startCase(id: "halley-lens")
        let press = MorningPaperPress(render: { _ in nil })
        press.compose(for: store)
        #expect(!press.isWriting)
        #expect(press.page == nil)
    }

    @Test func paperWaitsForTheReplay() {
        let director = ReconstructionDirector()
        #expect(director.holdsTheStage(outcome: .solved, hasLayout: true) == ReconstructionFeature.isEnabled)
        #expect(!director.holdsTheStage(outcome: .wrongCulprit, hasLayout: true))
        #expect(!director.holdsTheStage(outcome: .solved, hasLayout: false))
        #expect(!director.holdsTheStage(outcome: nil, hasLayout: true))
    }
}
