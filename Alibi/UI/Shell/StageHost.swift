import SwiftUI

/// The scene with what floats on it: the HUD chips, the examine card (regular width) and the title card
/// (compact width, home). Tells the stage how much of it is covered so shots frame the visible part.
struct StageHost: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ReconstructionDirector.self) private var reconstruction: ReconstructionDirector?
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The diorama, built once per launch by the shell. Nil until it is ready.
    var blueprint: SceneBlueprint?
    /// Height of the compact panel sheet over the bottom edge; 0 when there is none.
    var sheetHeight: CGFloat
    /// True when the shell is split (scene beside the panel). Decided by the shell's size class:
    /// inside the split the stage pane itself reports compact width.
    var isSplit: Bool
    var onTap: @MainActor (SceneTarget) -> Void
    @State private var homeCardHeight: CGFloat = 0
    @State private var wordmarkHeight: CGFloat = 0
    @State private var examineCardHeight: CGFloat = 0
    @State private var hudHeight: CGFloat = 0
    @Environment(FrontDesk.self) private var desk
    @Environment(RewindModel.self) private var rewind: RewindModel?
    @State private var rewindBarHeight: CGFloat = 0

    /// The replay of the evening wins the stage: while it plays the rewind is drawn closed (the shell also
    /// closes it), so `RewindStage` restores the figures in the same update the replay saves them.
    private var isRewinding: Bool { rewind?.isOpen == true && reconstruction?.isPlaying != true }
    @State private var captionHeight: CGFloat = 0
    @State private var homeCardWidth: CGFloat = 0
    /// Compact height (a phone on its side): the title card sits beside the scene, not over its bottom.
    private var homeCardBeside: Bool { verticalSizeClass == .compact }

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
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { examineCardHeight = $0 }
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            if !isSplit, store.phase.isOutsideCase {
                FloatingFrontOfHouse(bottomHeight: $homeCardHeight, topHeight: $wordmarkHeight,
                                     width: $homeCardWidth, beside: homeCardBeside)
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: store.examining)
    }

    @ViewBuilder private func stage(coverage: StageCoverage) -> some View {
        if let blueprint, !StageLaunch.usesStub {
            SceneStageView(blueprint: blueprint, snapshot: StageLaunch.snapshot(stageSnapshot, layout: blueprint.layout),
                           options: StageOptions(covered: coverage.covered, reduceMotion: reduceMotion,
                                                 frozen: StageLaunch.frozen || store.isSuspended || desk.isPauseOpen,
                                                 rewind: rewindFrame,
                                                 reconstruction: reconstruction?.playback),
                           accessibility: store.sceneAccessibility,
                           onTap: { if !isRewinding, reconstruction?.isPlaying != true { onTap($0) } })
            .stageDropTarget()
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
        return isRewinding ? DarkRoomsDirector.lit(RewindFeature.snapshot(staged)) : staged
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
        let home = !isSplit && store.phase.isOutsideCase
        if home, homeCardBeside, homeCardWidth > 0 {
            let width = homeCardWidth + FloatingFrontOfHouse.sideMargin + insets.trailing
            occlusions.append(CGRect(x: full.width - width, y: 0, width: width, height: full.height))
        }
        let floating = home && !homeCardBeside ? homeCardHeight + insets.bottom : 0
        // Split: the floating examine card sits over the bottom of the scene, so the close-up frames above it.
        let examining = isSplit && store.phase == .investigation && store.examining != nil
            ? examineCardHeight + 32 : 0
        // In compact width the accusation sheet opens at its medium detent over the lineup.
        let accusing = !isSplit && store.accusationOpen
            ? (store.accusationSheetHeight > 0 ? store.accusationSheetHeight + insets.bottom : full.height * 0.5) : 0
        // The case select keeps the diorama its share of the screen (D21), so shots frame all of what is
        // left above its card; every other panel counts for at most 60%.
        let homeLimit = desk.screen == .cases ? 1 - CaseSelectFit.clearFraction(for: typeSize) : 0.6
        let panel = max(min(max(sheetHeight > 0 ? sheetHeight + insets.bottom : 0, accusing, examining), full.height * 0.6),
                        min(floating, full.height * homeLimit))
        let rewindBar = isRewinding ? rewindBarHeight + 4 : 0
        let wordmark = home && !homeCardBeside && desk.screen == .title ? wordmarkHeight : 0
        // While a tutorial tip or the line about dark rooms is up, shots frame below the HUD so it never covers
        // the subject.
        let coaching = !isRewinding && store.phase == .investigation && !store.accusationOpen
            && (store.features.meta.step(caseFile: store.caseFile) != nil || store.showsDarkRoomsTip) ? hudHeight + 8 : 0
        return StageCoverage.compute(size: full, topInset: insets.top + rewindBar + wordmark + coaching,
                                     bottomPanel: panel, occlusions: occlusions)
    }
}
