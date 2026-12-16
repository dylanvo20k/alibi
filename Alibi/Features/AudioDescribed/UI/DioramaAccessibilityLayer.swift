// Features/AudioDescribed/UI/DioramaAccessibilityLayer.swift
// An invisible layer over the 3D stage that VoiceOver can explore: one element per room, figure and
// evidence prop, placed where the camera shows it, with spatial descriptions, rotors for rooms, people
// and evidence, custom actions, magic tap for the scene narration, and escape to step back.
import SwiftUI

struct DioramaAccessibilityLayer: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    var layout: SceneLayout?
    var coverage: StageCoverage
    var narration: AudioDescriptionController
    var onTap: @MainActor (SceneTarget) -> Void

    @Namespace private var rotors
    @AccessibilityFocusState private var focused: String?

    var body: some View {
        if let layout {
            let scene = DioramaScene(store: store, layout: layout)
            let facts = SceneNarrationFactsBuilder.facts(for: scene)
            GeometryReader { proxy in
                content(scene: scene, size: proxy.size)
            }
            .onChange(of: facts, initial: true) { _, now in
                narration.sceneChanged(now, voiceOver: voiceOver)
            }
            .onChange(of: scene.snapshot.focus) { _, focus in
                // Move VoiceOver to what the camera just pushed in on.
                guard voiceOver else { return }
                switch focus {
                case .room(let room): focused = "room.\(room.rawValue)"
                case .suspect(let id) where store.selectedSuspect == nil: focused = "figure.\(id.rawValue)"
                default: break
                }
            }
            .onAppear { narration.configure(mode: store.mode) }
        }
    }

    @ViewBuilder private func content(scene: DioramaScene, size: CGSize) -> some View {
        let elements = DioramaDescriber.elements(for: scene)
        let viewSize = SIMD2<Float>(Float(size.width), Float(size.height))
        let covered = coverage.covered
        let shot = DioramaProjection.shot(for: scene.snapshot, layout: scene.layout,
                                          aspect: viewSize.x / max(viewSize.y, 1), covered: covered)
        let placed: [(DioramaElement, DioramaProjection.Placement)] = elements.compactMap { element in
            DioramaProjection.placement(of: element.box, shot: shot, viewSize: viewSize, covered: covered)
                .map { (element, $0) }
        }
        ZStack(alignment: .topLeading) {
            ForEach(Array(placed.enumerated()), id: \.element.0.id) { index, pair in
                elementView(pair.0, pair.1, scene: scene, priority: Double(placed.count - index))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        // Sighted taps go to the stage underneath; with VoiceOver the layer takes the touches.
        .allowsHitTesting(voiceOver)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Diorama")
        .accessibilityRotor("Rooms") {
            ForEach(placed.filter { $0.0.kind == .room }, id: \.0.id) { pair in
                AccessibilityRotorEntry(Text(pair.0.label), id: pair.0.id, in: rotors)
            }
        }
        .accessibilityRotor("People") {
            ForEach(placed.filter { $0.0.kind == .figure }, id: \.0.id) { pair in
                AccessibilityRotorEntry(Text(pair.0.label), id: pair.0.id, in: rotors)
            }
        }
        .accessibilityRotor("Evidence") {
            ForEach(placed.filter { $0.0.kind == .evidence }, id: \.0.id) { pair in
                AccessibilityRotorEntry(Text(pair.0.label), id: pair.0.id, in: rotors)
            }
        }
        .accessibilityRotor("Evidence not found yet") {
            ForEach(placed.filter { $0.0.kind == .evidence && isUndiscovered($0.0, scene) }, id: \.0.id) { pair in
                AccessibilityRotorEntry(Text(pair.0.label), id: pair.0.id, in: rotors)
            }
        }
    }

    private func elementView(_ element: DioramaElement, _ p: DioramaProjection.Placement,
                             scene: DioramaScene, priority: Double) -> some View {
        let screen = p.onScreen ? "On screen, \(DioramaSpatial.screenRegion(ndc: p.ndc))." : "Out of shot."
        return frameShape(element)
            .frame(width: CGFloat(p.width), height: CGFloat(p.height))
            .accessibilityElement()
            .accessibilityLabel(Text(element.label))
            .accessibilityValue(Text("\(element.value) \(screen)"))
            .accessibilityHint(Text(element.hint))
            .accessibilityAddTraits(element.isActionable ? .isButton : [])
            .accessibilityAddTraits(isSelected(element, scene) ? .isSelected : [])
            .accessibilityRemoveTraits(.isImage)
            .accessibilitySortPriority(priority)
            .accessibilityRotorEntry(id: element.id, in: rotors)
            .accessibilityFocused($focused, equals: element.id)
            .accessibilityAction {
                if element.isActionable { onTap(element.target) } else { describeScene(scene) }
            }
            .accessibilityActions { actions(for: element, scene: scene) }
            .accessibilityAction(.magicTap) { describeScene(scene) }
            .accessibilityAction(.escape) { store.stepBack() }
            .position(x: CGFloat(p.midX), y: CGFloat(p.midY))
    }

    @ViewBuilder private func frameShape(_ element: DioramaElement) -> some View {
        if AudioDescribedFeature.showsFrames {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(frameTint(element), lineWidth: 2)
                .overlay(alignment: .topLeading) {
                    Text(element.label)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .background(frameTint(element).opacity(0.85))
                        .foregroundStyle(Theme.onAccent)
                }
                .allowsHitTesting(false)
        } else {
            Color.clear
                .contentShape(Rectangle())
        }
    }

    private func frameTint(_ element: DioramaElement) -> Color {
        switch element.kind {
        case .room, .building: Theme.raised
        case .figure: Theme.accent
        case .evidence: Theme.confirm
        }
    }

    // MARK: Actions

    @ViewBuilder private func actions(for element: DioramaElement, scene: DioramaScene) -> some View {
        Button("Describe the scene") { describeScene(scene) }
        if case .evidence(let id) = element.target {
            if store.examining == id, !store.hasTaken(id), store.state?.verdict == nil {
                Button("Take into notebook") {
                    store.take(id)
                    AccessibilityNotification.Announcement("\(scene.title(of: id)) added to your notebook").post()
                }
            }
            if let suspect = store.selectedSuspect, store.hasTaken(id), store.canSendMove,
               let entry = store.notebook.first(where: { $0.content == .evidence(id) }) {
                Button("Show to \(scene.name(of: suspect))") { store.present(entry) }
            }
        }
        if case .suspect(let id) = element.target, store.phase == .investigation, !store.accusationOpen {
            Button("Questions left: \(store.questionsLeft(for: id))") {
                AccessibilityNotification.Announcement(
                    "\(scene.name(of: id)): \(store.questionsLeft(for: id)) questions left").post()
            }
        }
        if store.canStepBack {
            Button("Step back") { store.stepBack() }
        }
    }

    private func describeScene(_ scene: DioramaScene) {
        narration.describe(SceneNarrationFactsBuilder.facts(for: scene), voiceOver: voiceOver)
    }

    private func isUndiscovered(_ element: DioramaElement, _ scene: DioramaScene) -> Bool {
        guard case .evidence(let id) = element.target else { return false }
        return (scene.snapshot.evidence[id] ?? .undiscovered) == .undiscovered
    }

    private func isSelected(_ element: DioramaElement, _ scene: DioramaScene) -> Bool {
        switch element.target {
        case .suspect(let id): scene.snapshot.suspects[id]?.isSelected == true
        case .room(let room): scene.snapshot.focus == .room(room)
        case .evidence(let id): scene.snapshot.evidence[id] == .examining
        case .background: false
        }
    }
}

extension DioramaScene {
    /// The store's public state, as the describer sees it.
    @MainActor init(store: GameStore, layout: SceneLayout) {
        let caseFile = store.caseFile
        self.init(phase: store.sceneInput.phase, layout: layout, snapshot: store.sceneSnapshot,
                  people: (caseFile?.suspects ?? []).map { Person(id: $0.id, name: $0.name, role: $0.role) },
                  items: (caseFile?.evidence ?? []).map { Item(id: $0.id, title: $0.title) },
                  interviewing: store.selectedSuspect)
    }
}
