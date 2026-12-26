// AI/Live/ReplyDeadline.swift
// Bounds one model turn in time. No FoundationModels import.
import Foundation

/// Time limits for a suspect reply: the first streamed text must arrive within `firstToken`, and the whole
/// turn (every attempt, including a regeneration) must finish within `total`.
struct ReplyDeadline: Sendable, Hashable {
    var firstToken: Duration
    var total: Duration

    static let standard = ReplyDeadline(firstToken: LiveTuning.firstTokenTimeout, total: LiveTuning.replyTimeout)
    /// The beat of reaction before an authored admission (decision D44): short, or not at all.
    static let beat = ReplyDeadline(firstToken: LiveTuning.beatFirstTokenTimeout, total: LiveTuning.beatTimeout)
}

/// Thrown when a model turn runs past its deadline.
struct ReplyTimedOut: Error, Equatable {}

/// Thrown when the operation asked to be stopped before it finished (its `stop` callback).
struct ReplyStopped: Error, Equatable {}

enum DeadlineRace {
    /// Runs `operation`, which reports streamed text through the callback it is given. Throws `ReplyTimedOut`
    /// if no text arrives within `firstToken` or the operation is still running after `total`.
    ///
    /// The operation runs in an unstructured task, so a stalled model call that ignores cancellation cannot
    /// hold the caller: it is cancelled and abandoned.
    static func run<T: Sendable>(
        firstToken: Duration,
        total: Duration,
        operation: @escaping @Sendable (_ onText: @escaping @Sendable () -> Void) async throws -> T
    ) async throws -> T {
        try await run(firstToken: firstToken, total: total, stoppable: { onText, _ in try await operation(onText) })
    }

    /// The same race for an operation that judges its own text as it streams: calling `stop` ends the race at
    /// once with `ReplyStopped` and cancels the operation.
    static func run<T: Sendable>(
        firstToken: Duration,
        total: Duration,
        stoppable operation: @escaping @Sendable (_ onText: @escaping @Sendable () -> Void,
                                                  _ stop: @escaping @Sendable () -> Void) async throws -> T
    ) async throws -> T {
        let race = Race<T>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                race.install(continuation)
                let work = Task {
                    do {
                        let value = try await operation({ race.markText() }, { race.finish(.failure(ReplyStopped())) })
                        race.finish(.success(value))
                    } catch {
                        race.finish(.failure(error))
                    }
                }
                let timer = Task {
                    do {
                        try await Task.sleep(for: min(firstToken, total))
                        if !race.hasText { race.finish(.failure(ReplyTimedOut())); return }
                        if total > firstToken { try await Task.sleep(for: total - firstToken) }
                        race.finish(.failure(ReplyTimedOut()))
                    } catch {}
                }
                race.attach(work: work, timer: timer)
            }
        } onCancel: {
            race.finish(.failure(CancellationError()))
        }
    }

    private final class Race<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T, Error>?
        private var pending: Result<T, Error>?
        private var done = false
        private var text = false
        private var work: Task<Void, Never>?
        private var timer: Task<Void, Never>?

        var hasText: Bool { lock.withLock { text } }
        func markText() { lock.withLock { text = true } }

        func install(_ c: CheckedContinuation<T, Error>) {
            let early: Result<T, Error>? = lock.withLock {
                if let pending { return pending }
                continuation = c
                return nil
            }
            if let early { c.resume(with: early) }
        }

        func attach(work: Task<Void, Never>, timer: Task<Void, Never>) {
            let finished = lock.withLock { () -> Bool in
                self.work = work
                self.timer = timer
                return done
            }
            if finished { work.cancel(); timer.cancel() }
        }

        func finish(_ result: Result<T, Error>) {
            let (c, w, t): (CheckedContinuation<T, Error>?, Task<Void, Never>?, Task<Void, Never>?) = lock.withLock {
                guard !done else { return (nil, nil, nil) }
                done = true
                let c = continuation
                continuation = nil
                if c == nil { pending = result }
                return (c, work, timer)
            }
            c?.resume(with: result)
            w?.cancel()
            t?.cancel()
        }
    }
}
