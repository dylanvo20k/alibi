import SwiftUI

/// The scene with what floats on it: the HUD chips, the examine card (regular width) and the title card
/// (compact width, home). Tells the stage how much of it is covered so shots frame the visible part.
struct StageHost: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ReconstructionDirector.self) private var reconstruction: ReconstructionDirector?
    /// The diorama, built once per launch by the shell. Nil until it is ready.
    var blueprint: SceneBlueprint?
    /// Height of the compact panel sheet over the bottom edge; 0 when there is none.
    var sheetHeight: CGFloat
    /// True when the shell is split (scene beside the panel). Decided by the shell's size class:
    /// inside the split the stage pane itself reports compact width.
    var isSplit: Bool
    var onTap: @MainActor (SceneTarget) -> Void
    @State private var homeCardHeight: CGFloat = 0
    @Environment(RewindModel.self) private var rewind: RewindModel?
    @State private var rewindBarHeight: CGFloat = 0

    /// The replay of the evening wins the stage: while it plays the rewind is drawn closed (the shell also
    /// closes it), so `RewindStage` restores the figures in the same update the replay saves them.
    private var isRewinding: Bool { rewind?.isOpen == true && reconstruction?.isPlaying != true }
    @State private var captionHeight: CGFloat = 0
    @State private var hudHeight: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            stage(coverage: coverage(proxy))
                .ignoresSafeArea()
        }
        .background(Theme.night)
        .overlay(alignment: .topLeading) {
            if isRewinding {
                RewindBar()
                    .frame(maxWidth: 520)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rewindBarHeight = $0 }
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else {
                SceneHUD()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hudHeight = $0 }
                    .padding(.horizontal)
                    .padding(.top, 8)
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: isRewinding)
        .overlay(alignment: .top) {
            ReconstructionCaptionOverlay()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { captionHeight = $0 }
                .padding(.horizontal)
                .padding(.top, 8)
        }
        .overlay(alignment: .bottom) {
            if isSplit, store.phase == .investigation, let evidence = store.examining {
                ExamineCard(evidence: evidence)
                    .frame(maxWidth: 520)
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            if !isSplit, store.phase == .home {
                FloatingHomeCard(height: $homeCardHeight)
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: store.examining)
    }

    @ViewBuilder private func stage(coverage: StageCoverage) -> some View {
        if let blueprint, !StageLaunch.usesStub {
            SceneStageView(blueprint: blueprint, snapshot: StageLaunch.snapshot(stageSnapshot),
                           options: StageOptions(covered: coverage.covered, reduceMotion: reduceMotion,
                                                 frozen: StageLaunch.frozen, rewind: rewindFrame,
                                                 reconstruction: reconstruction?.playback),
                           onTap: { if !isRewinding, reconstruction?.isPlaying != true { onTap($0) } })
        } else if StageLaunch.usesStub {
            StageStub(caseFile: store.caseFile, snapshot: store.stagedSceneSnapshot, coverage: coverage, onTap: onTap)
        } else {
            ZStack {
                Theme.night
                ProgressView()
            }
        }
    }

    private var stageSnapshot: SceneSnapshot {
        // Director, then overheard staging, then the rewind override.
        let staged = store.stagedSceneSnapshot
        return isRewinding ? RewindFeature.snapshot(staged) : staged
    }

    private var rewindFrame: RewindFrame? {
        guard let rewind, rewind.isOpen else { return nil }
        return RewindFeature.frame(caseFile: store.caseFile, state: store.state, minute: rewind.wholeMinute)
    }

    private func coverage(_ proxy: GeometryProxy) -> StageCoverage {
        let insets = proxy.safeAreaInsets
        let full = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                          height: proxy.size.height + insets.top + insets.bottom)
        var occlusions = proxy.reservedRegions(kind: .occlusion)
            .filter(\.isActive)
            .map { $0.frame.offsetBy(dx: insets.leading, dy: insets.top) }
        // Side insets (the toolbar strip, the camera housing) hide the scene's edges too.
        if insets.leading > 0 { occlusions.append(CGRect(x: 0, y: 0, width: insets.leading, height: full.height)) }
        if insets.trailing > 0 {
            occlusions.append(CGRect(x: full.width - insets.trailing, y: 0, width: insets.trailing, height: full.height))
        }
        // The reconstruction's caption card hides the top of the scene while it plays.
        if reconstruction?.isPlaying == true, captionHeight > 0 {
            occlusions.append(CGRect(x: 0, y: 0, width: full.width, height: insets.top + 8 + captionHeight))
        }
        // A Face to Face banner hides the top of the scene while it plays, so the two-shot frames below it.
        if store.features.faceToFace.isPlaying, !isRewinding, hudHeight > 0 {
            occlusions.append(CGRect(x: 0, y: 0, width: full.width, height: insets.top + 8 + hudHeight))
        }
        let floating = !isSplit && store.phase == .home ? homeCardHeight + insets.bottom : 0
        // In compact width the accusation sheet opens at its medium detent over the lineup.
        let accusing = !isSplit && store.accusationOpen ? full.height * 0.5 : 0
        let panel = min(max(sheetHeight > 0 ? sheetHeight + insets.bottom : 0, floating, accusing), full.height * 0.6)
        let rewindBar = isRewinding ? rewindBarHeight + 4 : 0
        return StageCoverage.compute(size: full, topInset: insets.top + rewindBar, bottomPanel: panel, occlusions: occlusions)
    }
}

/// Compact width: the title card floats over the bottom of the night exterior.
private struct FloatingHomeCard: View {
    @Binding var height: CGFloat

    var body: some View {
        VStack {
            Spacer(minLength: 120)
            ViewThatFits(in: .vertical) {
                card.fixedSize(horizontal: false, vertical: true)
                ScrollView { card }
            }
            .background(Theme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 24))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private var card: some View {
        HomeCard(compact: true).padding(20)
    }
}
