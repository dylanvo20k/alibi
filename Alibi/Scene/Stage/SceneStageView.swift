// Scene/Stage/SceneStageView.swift
import Foundation
import RealityKit
import SwiftUI
import simd

/// What VoiceOver reads for one thing in the diorama (the realizer's default is its engine ID).
struct StageAccessibility: Hashable, Sendable {
    var label: String
    var value: String
}

struct StageOptions: Hashable, Sendable {
    var covered = ShotPlanner.Covered()
    var reduceMotion = false
    var frozen = false                       // screenshots
    var rewind: RewindFrame?                 // "Rewind the evening": figures by the clock
    var reconstruction: ReconstructionPlayback?   // the post-verdict replay, when playing
}

/// The persistent 3D stage. Create it once and keep it alive across phases and layouts:
/// only `snapshot` and `options` should change. Sends back taps as `SceneTarget` values.
struct SceneStageView: View {
    let blueprint: SceneBlueprint
    let snapshot: SceneSnapshot
    let options: StageOptions
    let accessibility: [SceneTarget: StageAccessibility]
    let onTap: @MainActor (SceneTarget) -> Void

    @State private var holder = StageHolder()
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    init(blueprint: SceneBlueprint, snapshot: SceneSnapshot, options: StageOptions,
         accessibility: [SceneTarget: StageAccessibility] = [:],
         onTap: @escaping @MainActor (SceneTarget) -> Void) {
        self.blueprint = blueprint
        self.snapshot = snapshot
        self.options = options
        self.accessibility = accessibility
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
            let blueprint = blueprint
            let snapshot = snapshot
            let options = effectiveOptions
            let accessibility = accessibility
            ZStack {
                RealityView { content in
                    content.camera = .virtual
                    content.renderingEffects.antialiasing = .multisample4X
                    guard let coordinator = holder.coordinator(for: blueprint) else { return }
                    // Each host gets its own anchor and camera; the long-lived root moves under the anchor of
                    // the host that owns the stage. During a fold, rotation or size-class change two hosts
                    // can be alive at once and their (async) make closures can finish in either order, so
                    // ownership is tracked by `StageCache` and handed back when a host goes away.
                    let anchor = Entity()
                    anchor.name = "stage.host"
                    let camera = holder.isRehost ? coordinator.camera.makeCameraForNewHost() : coordinator.camera.camera
                    anchor.addChild(camera)
                    content.add(anchor)
                    holder.host(anchor: anchor, camera: camera)
                    if StageDebug.Launch.current.imageBasedLight {
                        StageEnvironment.install(on: coordinator.realized.root)
                    }
                    let ticks = WeakStageHolder(holder)
                    holder.frameSubscription = content.subscribe(to: SceneEvents.Update.self, on: nil,
                                                                 componentType: nil) { event in
                        MainActor.assumeIsolated { ticks.holder?.tick(dt: event.deltaTime) }
                    }
                } update: { _ in
                    holder.update(blueprint: blueprint, snapshot: snapshot, options: options, viewSize: size)
                    holder.coordinator?.label(accessibility)
                } placeholder: {
                    ZStack {
                        StageMaterials.swiftUIColor(.night)
                        ProgressView().tint(StageMaterials.swiftUIColor(.paper))
                    }
                }
                .realityViewCameraControls(.none)
                .onDisappear { holder.unhost() }
                // The update closure is not always called again once a re-hosted view settles at its final
                // size (seen when rotating into the split layout), so the size is also tracked directly.
                .onGeometryChange(for: CGSize.self) { $0.size } action: { new in
                    holder.resize(SIMD2<Float>(Float(new.width), Float(new.height)))
                }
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
/// re-hosted stage (fold or size-class change) reuses the same entities instead of rebuilding them. A different
/// blueprint (another case) swaps the diorama behind a fade (PLAN-GAME 4.5, spike S2).
@MainActor @Observable final class StageHolder {
    @ObservationIgnored private(set) var coordinator: StageCoordinator?
    var fade: Double = 0
    @ObservationIgnored private var failed = false
    /// True when this host adopted a stage built by an earlier host.
    @ObservationIgnored private(set) var isRehost = false
    /// The host view's anchor: a swap replaces the diorama under it and keeps the camera.
    @ObservationIgnored private var anchor: Entity?
    @ObservationIgnored private var camera: Entity?
    @ObservationIgnored var frameSubscription: EventSubscription?
    /// What the view last asked the stage to show, re-applied when this host claims the stage or swaps it.
    @ObservationIgnored var lastApplied: (snapshot: SceneSnapshot, options: StageOptions, viewSize: SIMD2<Float>)?
    /// The newest blueprint asked for while a swap is under way; earlier requests are dropped.
    @ObservationIgnored private(set) var pending: SceneBlueprint?
    @ObservationIgnored private var swapping = false

    /// Each half of the swap's fade through night.
    static let fadeHalf: Double = 0.15

    /// Whether two blueprints stage the same diorama. Cheap: the layout, case and theme, never the mesh data.
    nonisolated static func sameDiorama(_ a: SceneBlueprint, _ b: SceneBlueprint) -> Bool {
        a.caseID == b.caseID && a.theme == b.theme && a.layout == b.layout
    }

    /// This host's RealityView is ready: it becomes the owner of the stage.
    func host(anchor: Entity, camera: Entity) {
        self.anchor = anchor
        self.camera = camera
        StageCache.register(self)
    }

    /// This host's view went away: the newest remaining host takes the stage back.
    func unhost() {
        frameSubscription?.cancel()
        frameSubscription = nil
        StageCache.unregister(self)
    }

    /// Moves the shared root under this host's anchor and points the camera rig at this host's camera.
    func claim() {
        // Another host may have swapped the diorama since this one last held it.
        if let cached = StageCache.coordinator, coordinator != nil, cached !== coordinator { adopt(cached) }
        guard let coordinator, let anchor, let camera else { return }
        if coordinator.realized.root.parent !== anchor { anchor.addChild(coordinator.realized.root) }
        if camera.parent !== anchor { anchor.addChild(camera) }
        coordinator.camera.use(camera)
        if let lastApplied {
            coordinator.apply(lastApplied.snapshot, options: lastApplied.options, viewSize: lastApplied.viewSize)
        }
    }

    /// Only the owning host frames the shared stage: a host on its way out (or not yet owner) reports its
    /// own, different size, and framing for it would point the camera away from the visible host's view.
    @ObservationIgnored private var measuredSize: SIMD2<Float>?

    func resize(_ size: SIMD2<Float>) {
        measuredSize = size
        guard var current = lastApplied, current.viewSize != size else { return }
        current.viewSize = size
        lastApplied = current
        if StageCache.owner === self { coordinator?.apply(current.snapshot, options: current.options, viewSize: size) }
    }

    func update(blueprint: SceneBlueprint, snapshot: SceneSnapshot, options: StageOptions, viewSize: SIMD2<Float>) {
        let viewSize = measuredSize ?? viewSize
        lastApplied = (snapshot, options, viewSize)
        guard let coordinator = coordinator(for: blueprint) else { return }
        if StageCache.owner == nil || StageCache.owner === self {
            if let anchor, coordinator.realized.root.parent !== anchor { claim() }
            self.coordinator?.apply(snapshot, options: options, viewSize: viewSize)
        }
    }

    /// Only the owning host advances the stage, so two live hosts never tick it twice.
    func tick(dt: Double) {
        guard StageCache.owner === self else { return }
        coordinator?.tick(dt: dt)
    }

    func coordinator(for blueprint: SceneBlueprint) -> StageCoordinator? {
        if let coordinator {
            if !Self.sameDiorama(coordinator.blueprint, blueprint) { requestSwap(to: blueprint) }
            return coordinator
        }
        guard !failed else { return nil }
        if let cached = StageCache.coordinator, Self.sameDiorama(cached.blueprint, blueprint) {
            isRehost = true
            adopt(cached)
            StageDebug.emit("ALIBI_STAGE_REHOST builds=\(StageDebug.counters.stageBuilds)")
            return cached
        }
        do {
            let made = try StageCoordinator(blueprint: blueprint)
            made.sceneLabel = StageDebug.Launch.current.scene
            StageCache.coordinator = made
            adopt(made)
            return made
        } catch {
            failed = true
            StageDebug.emit("ALIBI_STAGE_ERROR \(error)")
            return nil
        }
    }

    /// Asks for another diorama. Requests during a swap coalesce: only the newest is built.
    func requestSwap(to blueprint: SceneBlueprint) {
        if let pending, Self.sameDiorama(pending, blueprint) { return }
        pending = blueprint
        guard !swapping else { return }
        swapping = true
        let reduceMotion = lastApplied?.options.reduceMotion ?? false
        withAnimation(.linear(duration: reduceMotion ? 0.05 : Self.fadeHalf)) {
            fade = 1
        } completion: {
            self.finishSwap()
        }
    }

    private func finishSwap() {
        if let blueprint = pending, let anchor {
            pending = nil
            if let current = coordinator, !Self.sameDiorama(current.blueprint, blueprint) {
                _ = try? swap(to: blueprint, in: anchor)
            }
        }
        withAnimation(.linear(duration: Self.fadeHalf)) {
            fade = 0
        } completion: {
            self.swapping = false
            if let next = self.pending, let current = self.coordinator, !Self.sameDiorama(current.blueprint, next) {
                self.pending = nil
                self.requestSwap(to: next)
            }
        }
    }

    /// The swap itself, without the fade: builds a stage for `blueprint` that keeps the camera, replaces the old
    /// diorama under `anchor`, and shows what the view last asked for. Used by the fade and by tests. Ticks
    /// follow on their own: the frame subscription belongs to the holder and advances whichever coordinator
    /// it has now.
    @discardableResult
    func swap(to blueprint: SceneBlueprint, in anchor: Entity) throws -> StageCoordinator {
        let old = coordinator
        let made = try StageCoordinator(blueprint: blueprint, camera: old?.camera)
        made.sceneLabel = old?.sceneLabel
        old?.realized.root.removeFromParent()
        anchor.addChild(made.realized.root)
        if made.camera.camera.parent == nil { anchor.addChild(made.camera.camera) }
        if StageDebug.Launch.current.imageBasedLight { StageEnvironment.install(on: made.realized.root) }
        StageCache.coordinator = made
        adopt(made)
        if let last = lastApplied { made.apply(last.snapshot, options: last.options, viewSize: last.viewSize) }
        StageDebug.emit("ALIBI_STAGE_SWAP \(blueprint.caseID)")
        return made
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

/// The frame subscription's way back to the holder, without keeping it alive.
@MainActor final class WeakStageHolder {
    weak var holder: StageHolder?
    init(_ holder: StageHolder) { self.holder = holder }
}

/// One stage per process: the realized scene survives view re-hosting.
@MainActor enum StageCache {
    static var coordinator: StageCoordinator?

    private struct Host { weak var holder: StageHolder? }
    private static var hosts: [Host] = []

    /// The most recently hosted view that is still alive.
    static var owner: StageHolder? { hosts.last(where: { $0.holder != nil })?.holder }

    static func register(_ holder: StageHolder) {
        hosts.removeAll { $0.holder == nil || $0.holder === holder }
        hosts.append(Host(holder: holder))
        holder.claim()
        StageDebug.emit("ALIBI_STAGE_OWNER hosts=\(hosts.count)")
    }

    static func unregister(_ holder: StageHolder) {
        let wasOwner = owner === holder
        hosts.removeAll { $0.holder == nil || $0.holder === holder }
        if wasOwner { owner?.claim() }
    }
}
