import SwiftUI

/// The one screen of the game (PLAN-3D 4.1): the scene, always on, with the phase's text beside it
/// (regular width) or in a bottom sheet (compact width). Branches on size class only. Every toolbar item
/// is a standard `Label`, so the system can move them to the vertical strip on the inner display.
struct GameShellView: View {
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue
    @Environment(FrontDesk.self) private var desk
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var detent: PresentationDetent = .medium
    @State private var sheetHeight: CGFloat = 0
    @State private var confirmRestart = false
    @State private var blueprint: SceneBlueprint?
    @State private var rewind = RewindModel()
    @State private var reconstruction = ReconstructionDirector()
    @State private var morningPaper = MorningPaperPress()

    static let peek = PresentationDetent.custom(PeekDetent.self)
    /// Tall enough for the reveal's caption and its Skip button.
    static let revealPeek = PresentationDetent.height(150)

    private var detents: Set<PresentationDetent> {
        store.isRevealRunning ? [Self.revealPeek, .medium, .large] : [Self.peek, .medium, .large]
    }

    private var isCompact: Bool { sizeClass != .regular }

    var body: some View {
        NavigationStack {
            StageArrangement {
                StageHost(blueprint: blueprint, sheetHeight: showsSheet ? sheetHeight : 0, isSplit: !isCompact, onTap: handleTap)
            } panel: {
                PanelHost(hostsExamineCard: false)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbarVisibility(store.phase.isOutsideCase ? .hidden : .automatic, for: .navigationBar)
            .toolbar { toolbar }
        }
        .frontSheets(isActive: !showsSheet)
        .environment(reconstruction)
        .environment(morningPaper)
        .environment(rewind)
        .background(Theme.night)
        .sheet(isPresented: Binding(get: { showsSheet }, set: { _ in })) {
            PanelHost(hostsExamineCard: true, isPeeking: detent == Self.peek)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sheetHeight = $0 }
                .presentationDetents(detents, selection: $detent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationBackground(Theme.panel)
                .presentationContentInteraction(.resizes)
                .interactiveDismissDisabled()
                .environment(store)
                .environment(reconstruction)
                .environment(morningPaper)
                .environment(rewind)
                .environment(monologue)
                .environment(desk)
                .frontSheets(isActive: true)
        }
        .confirmationDialog("Restart the case?", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Restart", role: .destructive, action: desk.restartCase)
        } message: {
            Text("Your notebook and every conversation will be cleared.")
        }
        .onChange(of: store.phase) { _, phase in
            rewind.close()
            switch phase {
            case .title, .cabinet: break
            case .briefing: detent = .medium
            case .investigation: detent = Self.peek
            case .verdict: detent = Self.revealPeek
            }
            if phase != .verdict {
                reconstruction.reset()
                morningPaper.reset()
            }
        }
        .onChange(of: rewind.isOpen) { _, open in
            if open, isCompact { detent = Self.peek }
        }
        .onChange(of: store.accusationOpen) { _, open in
            if open { rewind.close() }
        }
        .onChange(of: store.selectedSuspect) { _, now in
            if now != nil { rewind.close() }
            if now != nil, detent == Self.peek { detent = .medium }
        }
        .onChange(of: store.features.faceToFace.current?.id) { _, now in
            // Face to Face plays on the stage: drop the compact sheet to its peek, raise it after.
            guard isCompact, store.phase == .investigation else { return }
            detent = now != nil ? Self.peek : .medium
        }
        .onChange(of: store.examining) { _, now in
            if now != nil, detent == Self.peek { detent = .medium }
        }
        .onChange(of: store.isRevealComplete) { _, done in
            if done {
                rewind.close()
                reconstruction.playAutomaticallyIfDue(outcome: store.state?.verdict?.rules.outcome,
                                                      caseFile: store.caseFile, layout: store.sceneLayout)
                detent = reconstruction.isPlaying ? Self.peek : .medium
            }
        }
        .onChange(of: reconstruction.isPlaying) { _, playing in
            // Rewind and the replay never share the stage (StageHost also drops the rewind frame while
            // the replay plays, so the rewind restores the figures before the replay saves them).
            if playing { rewind.close() }
            if store.phase == .verdict, store.isRevealComplete { detent = playing ? Self.peek : .medium }
        }
        .onChange(of: rewind.isOpen) { _, open in
            // An overheard conversation is staged in the present; the rewind takes the stage instead.
            if open, store.overheard?.isPresented == true { store.overheard?.isPresented = false }
        }
        .onChange(of: stagedCaseID) { prepareLayout() }
        .task {
            prepareLayout()
            #if DEBUG
            if let step = ShellAutoplay.requestedStep() {
                try? await ShellAutoplay.run(store, through: step, pause: .milliseconds(700))
            }
            if let caseID = ShellWalkthrough.requestedCase() { await ShellWalkthrough.run(store, caseID: caseID) }
            DarkRoomsSwitch.stage(store)
            // `-AlibiPanelDetent medium|large`: the compact sheet's height, for screenshots of the panel. Set
            // once the phase change of the autoplay has settled the sheet at its own detent.
            if let wanted = UserDefaults.standard.string(forKey: "AlibiPanelDetent") {
                try? await Task.sleep(for: .milliseconds(400))
                switch wanted {
                case "medium": detent = .medium
                case "large": detent = .large
                default: break
                }
            }
            if RewindFeature.isEnabled, let minute = RewindFeature.debugMinute { rewind.open(at: minute) }
            await PressureDemo.runIfRequested(store)
            #endif
        }
    }

    /// Compact width: one non-modal sheet for every phase but home.
    private var showsSheet: Bool { isCompact && !store.phase.isOutsideCase }

    private var title: String {
        switch store.phase {
        case .title, .cabinet: ""
        case .briefing: "Briefing"
        case .investigation: store.caseFile?.title ?? ""
        case .verdict: reconstruction.isPlaying ? "" : "Verdict"
        }
    }

    private func handleTap(_ target: SceneTarget) {
        if target == .background, isCompact, store.phase == .investigation, !store.accusationOpen {
            detent = Self.peek
        }
        store.handleSceneTap(target)
    }

    /// The case whose diorama is staged: the open case, else the one the front of house shows.
    private var stagedCaseID: String? {
        store.caseFile?.id ?? StageLaunch.caseID ?? desk.stagedCaseID
    }

    /// Builds the staged case's diorama when it changes and gives the store its layout, for stepping back to
    /// a room and for the room list. The stage swaps a blueprint with a different case behind a fade (KIT).
    private func prepareLayout() {
        let cases = store.availableCases()
        guard let caseFile = store.caseFile ?? cases.first(where: { $0.id == stagedCaseID }) ?? cases.first,
              blueprint?.caseID != caseFile.id,
              let built = DioramaCatalog.blueprint(for: caseFile) else { return }
        blueprint = built
        store.sceneLayout = built.layout
        StageLaunch.listStates(of: built)
    }

    // MARK: Toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        switch store.phase {
        case .title, .cabinet:
            ToolbarItem(placement: .principal) { EmptyView() }
        case .briefing:
            if !BriefingCard.isResuming(store) {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: desk.closeCase) {
                        Label("Close Case", systemImage: "xmark")
                    }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: store.beginInvestigation) {
                    Label(BriefingCard.isResuming(store) ? "Resume" : "Begin", systemImage: "magnifyingglass")
                }
            }
            .visibilityPriority(.high)
        case .investigation:
            if store.canStepBack {
                ToolbarItem(placement: .navigation) {
                    Button(action: store.stepBack) {
                        Label("Back", systemImage: "chevron.backward")
                    }
                }
            }
            if RewindFeature.isEnabled {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: rewind.toggle) {
                        Label(rewind.isOpen ? "Close Rewind" : "Rewind the Evening", systemImage: "clock.arrow.circlepath")
                    }
                    .disabled(store.isJudging)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { store.accusationOpen = true } label: {
                    Label("Accuse", systemImage: "hand.point.right")
                }
                .disabled(store.isJudging || store.state?.verdict != nil)
            }
            .visibilityPriority(.high)
            if isCompact {
                ToolbarItem(placement: .secondaryAction) {
                    Button {
                        store.dismissExamine()
                        store.boardTab = .notebook
                        detent = .large
                    } label: {
                        Label("Notebook", systemImage: "book.closed")
                    }
                }
            }
            ToolbarOverflowMenu {
                Button { desk.isPauseOpen = true } label: {
                    Label("Pause", systemImage: "pause")
                }
                if monologue.isEnabled {
                    Button {
                        store.dismissExamine()
                        store.boardTab = .notebook
                        if isCompact { detent = .large }
                        monologue.think(in: store)
                    } label: {
                        Label("Think It Over (\(monologue.budget(in: store).remaining) left)", systemImage: "cloud.fog")
                    }
                    .disabled(!monologue.canThink(in: store) || store.isAnswering)
                }
                Button(action: store.reviewBriefing) {
                    Label("Case Briefing", systemImage: "doc.richtext")
                }
                Button(role: .destructive) { confirmRestart = true } label: {
                    Label("Restart Case", systemImage: "arrow.counterclockwise")
                }
            }
        case .verdict:
            if store.isRevealComplete {
                if RewindFeature.isEnabled {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: rewind.toggle) {
                            Label(rewind.isOpen ? "Close Rewind" : "Rewind the Evening", systemImage: "clock.arrow.circlepath")
                        }
                        .disabled(reconstruction.isPlaying)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { desk.leaveForCases(from: store.caseFile?.id) } label: {
                        Label("Cases", systemImage: "books.vertical")
                    }
                }
                .visibilityPriority(.high)
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: store.skipReveal) {
                        Label("Skip", systemImage: "forward.end")
                    }
                }
            }
        }
    }
}
