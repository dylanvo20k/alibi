import SwiftUI
import Observation

/// Prints the morning paper once per verdict and keeps it, so reopening the sheet shows the same page
/// instead of writing a new one. The live writer runs on the store's generation lane as background work;
/// if the lane is busy the template writes the page instead, so the paper never waits on other work.
/// `GameShellView` resets it when the game leaves the verdict.
@MainActor @Observable
final class MorningPaperPress {
    /// What makes one verdict different from another, for the cache.
    struct Key: Hashable {
        var caseID: String
        var accused: SuspectID
        var outcome: Outcome
    }

    private(set) var page: FrontPage?
    private(set) var shareImage: Image?
    private(set) var isWriting = false
    @ObservationIgnored private(set) var key: Key?

    private let makeWriter: @MainActor (AIMode, CaseFile) -> any FrontPageWriting
    private let render: @MainActor (FrontPage) -> Image?
    private var generation = 0
    @ObservationIgnored private var lane: (lane: GenerationLane, id: UUID)?

    /// The in-flight page. Internal so tests can await it.
    @ObservationIgnored var activeWrite: Task<Void, Never>?

    init(makeWriter: @escaping @MainActor (AIMode, CaseFile) -> any FrontPageWriting = { HeadlineFeature.writer(for: $0, caseFile: $1) },
         render: @escaping @MainActor (FrontPage) -> Image? = { MorningPaperSheet.render($0) }) {
        self.makeWriter = makeWriter
        self.render = render
    }

    /// The cache key for the store's current verdict, or nil before there is one.
    static func key(for store: GameStore) -> Key? {
        guard let caseFile = store.caseFile, let outcome = store.state?.verdict?.rules.outcome,
              let accused = store.lastAccusation?.culprit else { return nil }
        return Key(caseID: caseFile.id, accused: accused, outcome: outcome)
    }

    /// Writes the page for the current verdict unless it is already written or being written.
    func compose(for store: GameStore, publishedOn: Date = MorningPaperSheet.nextMorning()) {
        guard let key = Self.key(for: store), let caseFile = store.caseFile, let verdict = store.state?.verdict,
              let accused = store.lastAccusation?.culprit else { return }
        if self.key == key, page != nil || isWriting { return }
        abandon(generation)
        page = nil
        shareImage = nil
        self.key = key

        let lies = store.lieReveal().filter(\.broken).map {
            HeadlineBrief.BrokenLie(suspect: $0.suspect, speaker: $0.suspectName, told: $0.told, truth: $0.truth)
        }
        let brief = HeadlineBrief(caseFile: caseFile, verdict: verdict, accused: accused,
                                  brokenLies: lies, publishedOn: publishedOn)
        let token = generation
        let writer: any FrontPageWriting
        if let claim = store.generations.beginBackground(foregroundBusy: store.isAnswering || store.isJudging,
                                                         preempt: { [weak self] in self?.abandon(token) }) {
            lane = (store.generations, claim)
            writer = makeWriter(store.mode, caseFile)
        } else {
            writer = TemplateFrontPageWriter()
        }
        isWriting = true
        activeWrite = Task { [weak self] in
            let written = await writer.write(brief)
            guard let self, self.generation == token, !Task.isCancelled else { return }
            self.release()
            self.isWriting = false
            self.activeWrite = nil
            withAnimation(.easeOut(duration: 0.35)) { self.page = written }
            self.shareImage = self.render(written)
            #if DEBUG
            if HeadlineFeature.opensOnVerdict() { MorningPaperSheet.saveForInspection(written) }
            #endif
        }
    }

    /// A new verdict or a new game: forget the page and stop any writing.
    func reset() {
        abandon(generation)
        page = nil
        shareImage = nil
        key = nil
    }

    private func abandon(_ token: Int) {
        guard token == generation else { return }
        generation += 1
        activeWrite?.cancel()
        activeWrite = nil
        isWriting = false
        release()
    }

    private func release() {
        if let lane { lane.lane.end(lane.id) }
        lane = nil
    }
}
