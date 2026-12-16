import Testing
@testable import Alibi

struct ContextLedgerTests {
    @Test func thresholdIsFractionOfContext() {
        let ledger = ContextLedger(contextSize: 8192)
        #expect(ledger.threshold == 5734)
        #expect(!ledger.shouldReset)
    }

    @Test func recordSetsRatherThanAccumulates() {
        var ledger = ContextLedger(contextSize: 1000)
        ledger.record(inputTokens: 300, outputTokens: 40)
        ledger.record(inputTokens: 380, outputTokens: 20)
        #expect(ledger.currentTokens == 400)
        #expect(!ledger.shouldReset)
        ledger.record(inputTokens: 690, outputTokens: 10)
        #expect(ledger.shouldReset)
    }

    @Test func zeroUsageIsIgnored() {
        var ledger = ContextLedger(contextSize: 1000)
        ledger.record(inputTokens: 500, outputTokens: 10)
        ledger.record(inputTokens: 0, outputTokens: 0)
        #expect(ledger.currentTokens == 510)
    }

    @Test func didResetSetsBaselineAndCounts() {
        var ledger = ContextLedger(contextSize: 1000, resetFraction: 0.5)
        ledger.record(inputTokens: 600, outputTokens: 0)
        #expect(ledger.shouldReset)
        ledger.didReset(baselineTokens: 220)
        #expect(ledger.currentTokens == 220)
        #expect(ledger.resetCount == 1)
        #expect(!ledger.shouldReset)
        ledger.didReset(baselineTokens: -5)
        #expect(ledger.currentTokens == 0)
        #expect(ledger.resetCount == 2)
    }

    @Test func nonPositiveContextSizeFallsBack() {
        #expect(ContextLedger(contextSize: 0).contextSize == ContextLedger.fallbackContextSize)
        #expect(ContextLedger(contextSize: -1).contextSize == 4096)
    }

    @Test func fractionIsClamped() {
        #expect(ContextLedger(contextSize: 1000, resetFraction: 5).resetFraction == 1.0)
        #expect(ContextLedger(contextSize: 1000, resetFraction: 0).resetFraction == 0.01)
        #expect(ContextLedger(contextSize: 1000, resetFraction: .nan).resetFraction == 0.7)
    }

    @Test func lowFractionResetsQuickly() {
        var ledger = ContextLedger(contextSize: 4096, resetFraction: 0.05)
        ledger.record(inputTokens: 210, outputTokens: 0)
        #expect(ledger.shouldReset)
    }
}
