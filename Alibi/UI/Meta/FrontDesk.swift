// UI/Meta/FrontDesk.swift
// The front of house's own navigation: which screen shows while no case is open, which case the pager is on,
// and whether Settings or the pause menu is up. UI state only; the game lives in the store and the campaign.
import Foundation
import Observation

@MainActor @Observable final class FrontDesk {
    enum Screen: Hashable, Sendable { case title, cases }

    let campaign: any CampaignSource
    private(set) var screen: Screen = .title
    /// The case the pager shows. Nil means the first card.
    var browsedCaseID: String?
    var isSettingsOpen = false
    var isPauseOpen = false
    /// One line after a failed action ("Couldn't open the case").
    var notice: String?
    /// Debug review only: also list bundled cases that have no diorama yet, locked.
    @ObservationIgnored private let previewCases: [CaseFile]

    /// The store this desk was made for, so a rebuilt environment gets a fresh desk.
    @ObservationIgnored let storeID: ObjectIdentifier?

    init(campaign: any CampaignSource, previewCases: [CaseFile] = [], storeID: ObjectIdentifier? = nil) {
        self.campaign = campaign
        self.previewCases = previewCases
        self.storeID = storeID
    }

    // MARK: Cards

    var cards: [CaseCard] {
        let playable = CaseCards.make(cases: campaign.cases, progress: campaign.progress,
                                      hasSave: { [campaign] in campaign.hasSave($0) })
        let shown = Set(playable.map(\.id))
        let preview = previewCases
            .filter { !shown.contains($0.id) && $0.meta.order > 0 }
            .map { CaseCards.preparing($0) }
        return (playable + preview).sorted { ($0.number, $0.id) < ($1.number, $1.id) }
    }

    /// The card the pager is on: the browsed one, else the first unfinished open case, else the first.
    var browsedCard: CaseCard? {
        let cards = cards
        if let id = browsedCaseID, let card = cards.first(where: { $0.id == id }) { return card }
        return CaseCards.suggested(in: cards)
    }

    /// The case whose diorama the stage shows while no case is open.
    var stagedCaseID: String? {
        switch screen {
        case .title: campaign.savedCase?.caseID ?? campaign.progress.lastPlayed ?? campaign.cases.first?.id
        case .cases: browsedCard.flatMap { $0.isPlayable ? $0.id : nil } ?? campaign.cases.first?.id
        }
    }

    var totalStars: Int { campaign.progress.totalStars }
    var maximumStars: Int { campaign.cases.count * CaseScore.maxStars }

    // MARK: Navigation

    func openCases() {
        browsedCaseID = browsedCard?.id
        screen = .cases
        campaign.showCases()
    }

    func backToTitle() {
        screen = .title
        campaign.showTitle()
    }

    /// Keeps the screen in step when the store moves between the title and the case select by itself.
    func follow(isCabinet: Bool) {
        let target: Screen = isCabinet ? .cases : .title
        guard screen != target else { return }
        if isCabinet, browsedCaseID == nil { browsedCaseID = browsedCard?.id }
        screen = target
    }

    /// Moves the pager by `offset` cards, clamped to the list. Used by the adjustable action and the arrows.
    func browse(by offset: Int) {
        let cards = cards
        guard !cards.isEmpty else { return }
        let current = browsedCard.flatMap { card in cards.firstIndex(where: { $0.id == card.id }) } ?? 0
        let target = min(max(current + offset, 0), cards.count - 1)
        browsedCaseID = cards[target].id
    }

    // MARK: Actions

    func open(_ card: CaseCard) {
        guard card.isPlayable else { return }
        perform { try campaign.play(caseID: card.id, resume: card.status == .resume) }
    }

    func continueLastGame() {
        perform { try campaign.continueLastGame() }
    }

    func playNextCase() {
        perform { try campaign.playNextCase() }
    }

    /// From the results: back to the case select, on the case that was just played.
    func leaveForCases(from caseID: String?) {
        campaign.leaveCase()
        browsedCaseID = caseID.flatMap { id in campaign.nextCase(after: id).flatMap { campaign.isUnlocked($0.id) ? $0.id : nil } } ?? caseID
        screen = .cases
    }

    /// Starts the open case again from its briefing.
    func restartCase() {
        guard let id = campaign.currentCaseID else { return }
        perform { try campaign.play(caseID: id, resume: false) }
    }

    /// Closes the case without finishing it (the briefing's Close Case): back to the case select.
    func closeCase() {
        let id = campaign.currentCaseID
        campaign.leaveCase()
        browsedCaseID = id
        screen = .cases
    }

    func saveAndExit() {
        isPauseOpen = false
        campaign.saveAndExit()
        screen = .cases
    }

    func resetProgress() {
        campaign.resetProgress()
        isSettingsOpen = false
        isPauseOpen = false
        browsedCaseID = nil
        screen = .title
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            notice = nil
            isPauseOpen = false
        } catch {
            notice = "Couldn't open the case. Try again, or pick another."
        }
    }
}
