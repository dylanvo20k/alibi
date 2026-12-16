// Scene/Stage/SceneStageView.swift
import Foundation
import RealityKit
import SwiftUI
import simd

struct StageOptions: Hashable, Sendable {
    var covered = ShotPlanner.Covered()
    var reduceMotion = false
    var frozen = false                       // screenshots
}

/// The persistent 3D stage. Create it once and keep it alive across phases and layouts:
/// only `snapshot` and `options` should change. Sends back taps as `SceneTarget` values.
struct SceneStageView: View {
    let blueprint: SceneBlueprint
    let snapshot: SceneSnapshot
    let options: StageOptions
    let onTap: @MainActor (SceneTarget) -> Void

    @State private var holder = StageHolder()
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.stageSlot) private var slot

    init(blueprint: SceneBlueprint, snapshot: SceneSnapshot, options: StageOptions,
         onTap: @escaping @MainActor (SceneTarget) -> Void) {
        self.blueprint = blueprint
        self.snapshot = snapshot
        self.options = options
        self.onTap = onTap
    }

    private var effectiveOptions: StageOptions {
        var o = options
        o.reduceMotion = o.reduceMotion || systemReduceMotion
        return o
    }

    var body: some View {
        GeometryReader { geometry in
            let size = SIMD2<Float>(Float(geometry.size.width), Float(geometry.size.height))
            let holder = holder
            let slot = slot
            let blueprint = blueprint
            let snapshot = snapshot
            let options = effectiveOptions
            ZStack {
                RealityView { content in
                    content.camera = .virtual
                    content.renderingEffects.antialiasing = .multisample4X
                    guard let coordinator = holder.coordinator(for: blueprint, slot: slot) else { return }
                    // Each host gets its own anchor; the long-lived root and camera move under it. When a
                    // previous host is torn down it removes only its own anchor, not the shared entities.
                    let anchor = Entity()
                    anchor.name = "stage.host"
                    anchor.addChild(coordinator.realized.root)
                    anchor.addChild(holder.isRehost ? coordinator.camera.makeCameraForNewHost() : coordinator.camera.camera)
                    content.add(anchor)
                    if StageDebug.Launch.current.imageBasedLight {
                        StageEnvironment.install(on: coordinator.realized.root)
                    }
                    coordinator.frameSubscription?.cancel()
                    coordinator.frameSubscription = content.subscribe(to: SceneEvents.Update.self, on: nil,
                                                                      componentType: nil) { [weak coordinator] event in
                        MainActor.assumeIsolated { coordinator?.tick(dt: event.deltaTime) }
                    }
                } update: { _ in
                    holder.coordinator(for: blueprint, slot: slot)?.apply(snapshot, options: options, viewSize: size)
                } placeholder: {
                    ZStack {
                        StageMaterials.swiftUIColor(.night)
                        ProgressView().tint(StageMaterials.swiftUIColor(.paper))
                    }
                }
                .realityViewCameraControls(.none)
                .modifier(TapModifier(holder: holder, onTap: onTap))
                .simultaneousGesture(turntable(width: Float(geometry.size.width)))
                .simultaneousGesture(pinchBack)

                StageMaterials.swiftUIColor(.night)
                    .opacity(holder.fade)
                    .allowsHitTesting(false)
            }
        }
        .background(StageMaterials.swiftUIColor(.night))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Diorama"))
    }

    private func turntable(width: Float) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                holder.coordinator?.setTurn(degrees: Float(value.translation.width) / max(width, 1) * 60)
            }
            .onEnded { _ in holder.coordinator?.resetTurn(animated: true) }
    }

    private var pinchBack: some Gesture {
        MagnifyGesture()
            .onEnded { value in
                if value.magnification < 0.85 { onTap(.background) }
            }
    }
}

/// Tap routing. The shipped route is a plain spatial tap plus the stage's own raycast and snap;
/// `-AlibiTapMode entity` (DEBUG) switches to the entity-targeted gesture for comparison.
private struct TapModifier: ViewModifier {
    let holder: StageHolder
    let onTap: @MainActor (SceneTarget) -> Void

    func body(content: Content) -> some View {
        if StageDebug.Launch.current.tapMode == "entity" {
            content.gesture(SpatialTapGesture().targetedToAnyEntity().onEnded { value in
                let target = StageCoordinator.interactable(above: value.entity) ?? .background
                StageDebug.emit("ALIBI_TAP \(StageDebug.describe(target)) via=entity")
                onTap(target)
            })
        } else {
            content.gesture(SpatialTapGesture().onEnded { value in
                let point = SIMD2<Float>(Float(value.location.x), Float(value.location.y))
                guard let coordinator = holder.coordinator else { return }
                guard let target = coordinator.pick(point, in: coordinator.realized.root.scene) else {
                    StageDebug.emit("ALIBI_TAP none at=\(Int(point.x)),\(Int(point.y)) (covered)")
                    return
                }
                StageDebug.emit("ALIBI_TAP \(StageDebug.describe(target)) at=\(Int(point.x)),\(Int(point.y)) "
                                + "hits=\(coordinator.lastHits.map(StageDebug.describe).joined(separator: ","))")
                onTap(target)
            })
        }
    }
}

/// Reference type that outlives view updates. The coordinator itself is cached for the process, so a
/// re-hosted stage (fold or size-class change) reuses the same entities instead of rebuilding them.
@MainActor @Observable final class StageHolder {
    @ObservationIgnored private(set) var coordinator: StageCoordinator?
    var fade: Double = 0
    @ObservationIgnored private var failed = false
    /// True when this host adopted a stage built by an earlier host.
    @ObservationIgnored private(set) var isRehost = false

    func coordinator(for blueprint: SceneBlueprint, slot: Int = 0) -> StageCoordinator? {
        if let coordinator { return coordinator }
        guard !failed else { return nil }
        if let cached = StageCache.coordinator(slot: slot), cached.blueprint == blueprint {
            isRehost = true
            adopt(cached)
            StageDebug.emit("ALIBI_STAGE_REHOST builds=\(StageDebug.counters.stageBuilds)")
            return cached
        }
        do {
            let made = try StageCoordinator(blueprint: blueprint)
            made.sceneLabel = StageDebug.Launch.current.scene
            StageCache.store(made, slot: slot)
            adopt(made)
            return made
        } catch {
            failed = true
            StageDebug.emit("ALIBI_STAGE_ERROR \(error)")
            return nil
        }
    }

    private func adopt(_ coordinator: StageCoordinator) {
        coordinator.onCrossFade = { [weak self] duration in self?.crossFade(duration) }
        self.coordinator = coordinator
    }

    private func crossFade(_ duration: Double) {
        withAnimation(.linear(duration: duration / 2)) {
            fade = 1
        } completion: {
            withAnimation(.linear(duration: duration / 2)) { self.fade = 0 }
        }
    }
}

/// One stage per process (per slot): the realized scene survives view re-hosting.
@MainActor enum StageCache {
    static var coordinator: StageCoordinator?
    /// Further stages for views that show the same diorama twice at once (slot 1 and up).
    static var others: [Int: StageCoordinator] = [:]

    static func coordinator(slot: Int) -> StageCoordinator? {
        slot == 0 ? coordinator : others[slot]
    }

    static func store(_ made: StageCoordinator, slot: Int) {
        if slot == 0 { coordinator = made } else { others[slot] = made }
    }
}

extension EnvironmentValues {
    /// Selects an independent stage (own entities and camera) for hosts that must render side by side.
    /// 0, the default, is the one shared stage of the single-player shell.
    @Entry var stageSlot: Int = 0
}
