// UI/Duo/DeviceModel.swift
// SF6: the façade opening (from the hinge, or once at launch) and the notebook card being dragged onto
// the stage. Lives in `store.features.device`. Owned by DEV.
import Foundation
import Observation

@MainActor @Observable final class DeviceModel: GameFeature {
    static let saveKey = "device"
    /// How long the closed house holds on the title before it opens, on devices without a hinge reading.
    static let launchBeat: Duration = .milliseconds(700)
    /// After a drag ends, its entry stays claimable this long, because the drop's data can arrive after
    /// the source reports the end of the session.
    static let dropGrace: Duration = .seconds(2)

    /// The latest hinge reading; nil on devices and displays without a hinge.
    private(set) var hinge: HingeReading?
    /// Whether the launch opening has been played (it plays once per launch).
    private(set) var launchOpened = false
    /// The Duo stands half open (desk below, stage above). For the shell; layout itself never reads it.
    private(set) var isDeskPose = false
    /// The notebook entry being dragged, if any.
    private(set) var dragging: UUID?
    /// What the dragged card is over on the stage.
    private(set) var dropTarget: SceneTarget?
    /// DEBUG: a fixed opening for screenshots (`-AlibiOpening`).
    var pinnedOpening: Float?

    @ObservationIgnored private var dragToken = 0
    @ObservationIgnored private var replayToken = 0
    @ObservationIgnored private var reduceMotion = false
    @ObservationIgnored private var lastDragged: UUID?

    /// The façade's target, 0 closed ... 1 open.
    var opening: Float {
        pinnedOpening ?? DevicePolicy.opening(hinge: hinge, launchOpened: launchOpened)
    }

    // MARK: Hinge and launch

    func hingeChanged(_ reading: HingeReading?) {
        let folded = reading?.status == .closed && hinge?.status != .closed && hinge != nil
        if reading != hinge { hinge = reading }
        if folded {
            // Folded shut: the house closes with the phone, then opens again on the outer display.
            launchOpened = false
            replayToken += 1
            let token = replayToken
            Task { [weak self] in
                guard let self else { return }
                if !self.reduceMotion { try? await Task.sleep(for: Self.launchBeat) }
                if token == self.replayToken { self.launchOpened = true }
            }
        }
        let desk = DevicePolicy.isDeskPose(reading, wasDesk: isDeskPose)
        if desk != isDeskPose { isDeskPose = desk }
    }

    /// Opens the house once, after a short beat on the closed façade. Immediate with Reduce Motion (the
    /// stage then snaps instead of swinging, so there is nothing to wait for).
    func playLaunchOpening(reduceMotion: Bool) async {
        self.reduceMotion = reduceMotion
        guard !launchOpened else { return }
        if !reduceMotion { try? await Task.sleep(for: Self.launchBeat) }
        launchOpened = true
    }

    // MARK: Drag to present

    func beginDrag(_ entry: UUID) {
        dragToken += 1
        if dragging != entry { dragging = entry }
        lastDragged = entry
    }

    /// The card is over `target` on the stage (nil: over nothing, or it left the stage).
    func hover(_ target: SceneTarget?) {
        let shown: SceneTarget? = if case .suspect = target { target } else { nil }
        if shown != dropTarget { dropTarget = shown }
    }

    /// The drag session ended at its source. The entry stays claimable for `dropGrace`.
    func endDrag() {
        dragging = nil
        dropTarget = nil
        dragToken += 1
        let token = dragToken
        Task { [weak self] in
            try? await Task.sleep(for: Self.dropGrace)
            guard let self, token == self.dragToken else { return }
            self.lastDragged = nil
        }
    }

    /// Takes the dragged entry for a drop. Returns it once: a second call for the same drag gets nil, so
    /// one drag can present at most once.
    func claimDrop() -> UUID? {
        let entry = dragging ?? lastDragged
        dragging = nil
        lastDragged = nil
        dropTarget = nil
        return entry
    }

    /// A card was dropped on `target`: present it to that suspect when the rules allow, otherwise nothing.
    /// Returns whether a presentation was made.
    @discardableResult
    func drop(on target: SceneTarget?, store: GameStore) -> Bool {
        let entryID = claimDrop()
        guard let suspect = DropResolver.recipient(of: entryID, droppedOn: target, context: Self.context(store)),
              let entryID, let entry = store.notebook.first(where: { $0.id == entryID }) else { return false }
        if store.selectedSuspect != suspect { store.select(suspect) }
        store.present(entry)
        return true
    }

    static func context(_ store: GameStore) -> DropResolver.Context {
        let state = store.state
        let suspects = store.caseFile?.suspects.map(\.id) ?? []
        return DropResolver.Context(
            isInvestigating: store.phase == .investigation,
            isBusy: store.isAnswering || store.isJudging || store.accusationOpen,
            hasVerdict: state?.verdict != nil,
            canQuestion: Set(suspects.filter { state?.canAsk($0) == true }),
            presentable: Set(store.notebook.filter { state?.proof(for: $0).isEmpty == false }.map(\.id)))
    }

    // MARK: GameFeature

    func contribute(to input: inout SceneInput, store: GameStore) {
        let opening: Float? = switch input.phase {
        case .title, .cabinet: opening
        case .briefing, .investigation, .verdict: nil
        }
        input.features.device = DeviceSceneInput(opening: opening, dropTarget: dragging == nil ? nil : dropTarget)
    }

    func handle(_ event: GameEvent, store: GameStore) {
        if case .phaseChanged = event {
            dragging = nil
            dropTarget = nil
        }
    }
}
