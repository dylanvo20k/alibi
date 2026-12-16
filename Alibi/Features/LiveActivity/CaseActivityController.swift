// Features/LiveActivity/CaseActivityController.swift
// Starts, updates and ends the case's Live Activity as the game changes, and routes taps on it back
// into the game. Reads the store; writes to it only through its public game methods.
import ActivityKit
import Foundation
import Observation
import SwiftUI

/// The feature switch. On by default; `-AlibiFeatureliveactivity NO` turns it off.
enum LiveActivityFeature {
    static let defaultsKey = "AlibiFeatureliveactivity"

    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: defaultsKey) == nil ? true : defaults.bool(forKey: defaultsKey)
    }
}

@MainActor
final class CaseActivityController {
    private let store: GameStore
    private var running: CaseActivityPlanner.Running?
    /// The running activity's ID. ActivityKit objects are not Sendable, so they are looked up by ID
    /// off the main actor when they are changed.
    private var activityID: String?
    private var replyCounts: [SuspectID: Int] = [:]
    private var lastSpeaker: SuspectID?
    private var lastCaseID: String?
    /// ActivityKit calls run one after another, in the order the game produced them.
    private var queue: Task<Void, Never>?
    private var isStopped = false

    init(store: GameStore) {
        self.store = store
    }

    func start() {
        isStopped = false
        enqueue { await Self.endAll() }
        observe()
    }

    func stop() {
        isStopped = true
        apply(CaseActivityPlanner.actions(running: running, desired: nil))
    }

    // MARK: Observation

    private func observe() {
        guard !isStopped else { return }
        let desired = withObservationTracking {
            desiredState()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        apply(CaseActivityPlanner.actions(running: running, desired: desired))
    }

    private func desiredState() -> CaseActivityPlanner.Desired? {
        guard let caseFile = store.caseFile, let state = store.state, store.phase != .home else {
            lastCaseID = nil
            replyCounts = [:]
            lastSpeaker = nil
            return nil
        }
        if lastCaseID != caseFile.id {
            lastCaseID = caseFile.id
            replyCounts = [:]
            lastSpeaker = nil
        }
        let order = caseFile.suspects.map(\.id)
        var counts: [SuspectID: Int] = [:]
        for id in order {
            counts[id] = (state.transcripts[id] ?? []).count(where: { $0.reply != nil })
        }
        if let speaker = CaseActivityState.newSpeaker(before: replyCounts, after: counts, order: order,
                                                      hint: store.answeringSuspect ?? store.selectedSuspect) {
            lastSpeaker = speaker
        }
        replyCounts = counts
        let content = CaseActivityState.make(caseFile: caseFile, state: state,
                                             accusing: store.accusationOpen, lastSpeaker: lastSpeaker)
        return .init(caseID: caseFile.id, caseTitle: caseFile.title, state: content,
                     mayStart: store.phase == .investigation)
    }

    // MARK: ActivityKit

    private func apply(_ actions: [CaseActivityPlanner.Action]) {
        for action in actions {
            switch action {
            case .start(let caseID, let title, let state):
                guard ActivityAuthorizationInfo().areActivitiesEnabled else { continue }
                do {
                    let made = try ActivityKit.Activity.request(
                        attributes: CaseActivityAttributes(caseID: caseID, caseTitle: title),
                        content: ActivityContent(state: state, staleDate: nil, relevanceScore: 50))
                    activityID = made.id
                    running = .init(caseID: caseID, state: state)
                } catch {
                    activityID = nil
                    running = nil
                }
            case .update(let state):
                running?.state = state
                guard let id = activityID else { continue }
                enqueue { await Self.update(id, ActivityContent(state: state, staleDate: nil, relevanceScore: 50)) }
            case .end(let final, let immediately):
                let id = activityID
                activityID = nil
                running = nil
                guard let id else { continue }
                let content = final.map { ActivityContent(state: $0, staleDate: nil) }
                let policy: ActivityUIDismissalPolicy = immediately
                    ? .immediate : .after(.now.addingTimeInterval(CaseActivityPlanner.closedCaseLinger))
                enqueue { await Self.end(id, content, policy) }
            }
        }
    }

    private func enqueue(_ work: @escaping @Sendable () async -> Void) {
        let previous = queue
        queue = Task {
            await previous?.value
            await work()
        }
    }

    private typealias CaseActivity = ActivityKit.Activity<CaseActivityAttributes>

    nonisolated private static func update(_ id: String, _ content: ActivityContent<CaseActivityState>) async {
        guard let activity = CaseActivity.activities.first(where: { $0.id == id }) else { return }
        await activity.update(content)
    }

    nonisolated private static func end(_ id: String, _ content: ActivityContent<CaseActivityState>?,
                                        _ policy: ActivityUIDismissalPolicy) async {
        guard let activity = CaseActivity.activities.first(where: { $0.id == id }) else { return }
        await activity.end(content, dismissalPolicy: policy)
    }

    /// Progress is not saved between launches, so an activity left by an earlier launch is stale.
    nonisolated private static func endAll() async {
        for activity in CaseActivity.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

// MARK: Deep link

extension GameStore {
    /// Follows a tap on the Live Activity. Returns false when the link is not one of ours.
    @discardableResult
    func openCaseActivityLink(_ url: URL) -> Bool {
        guard let link = CaseActivityLink(url: url) else { return false }
        let route = CaseActivityRoute.resolve(link, openCaseID: caseFile?.id,
                                              isClosed: state?.verdict != nil,
                                              knownCaseIDs: availableCases().map(\.id))
        switch route {
        case .resume(let suspect):
            if phase == .briefing { beginInvestigation() }
            if let suspect, phase == .investigation, !accusationOpen { select(suspect) }
        case .open(let caseID):
            try? startCase(id: caseID)
        case .ignore:
            break
        }
        return true
    }
}

// MARK: SwiftUI

extension View {
    /// Mirrors the case in progress on the Lock Screen and Dynamic Island, and opens it from there.
    func alibiLiveActivity(_ store: GameStore) -> some View {
        modifier(CaseActivityModifier(store: store, isEnabled: LiveActivityFeature.isEnabled()))
    }
}

private struct CaseActivityModifier: ViewModifier {
    let store: GameStore
    let isEnabled: Bool
    @State private var controller: CaseActivityController?

    func body(content: Content) -> some View {
        content
            .task(id: ObjectIdentifier(store)) {
                guard isEnabled else { return }
                controller?.stop()
                let made = CaseActivityController(store: store)
                controller = made
                made.start()
            }
            .onOpenURL { url in
                guard isEnabled else { return }
                store.openCaseActivityLink(url)
            }
    }
}
