import Foundation

/// Timing for tests that hold a build to a time limit (decision D29): the processor time the calling thread
/// used, never the wall clock, so a busy machine cannot fail a test that says nothing about the code.
enum BuildClock {
    /// Processor time the calling thread has used so far, in seconds.
    static func threadSeconds() -> Double {
        var time = timespec()
        guard clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time) == 0 else { return .infinity }
        return Double(time.tv_sec) + Double(time.tv_nsec) / 1_000_000_000
    }

    /// The least processor time `body` took over `runs` runs, in seconds.
    static func best(of runs: Int = 3, _ body: () throws -> Void) rethrows -> Double {
        var best = Double.infinity
        for _ in 0..<max(runs, 1) {
            let start = threadSeconds()
            try body()
            best = min(best, threadSeconds() - start)
        }
        return best
    }
}
