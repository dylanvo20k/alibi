// UI/Duo/StageDropTarget.swift
// SF6: the stage accepts a notebook card. The drop point is hit-tested through the stage's own raycast,
// the same path a tap takes (spike S9: SwiftUI's drop location is in the stage view's coordinates, which
// is what `StageCoordinator.pick` expects). While the card hovers, the figure under it is highlighted.
// Owned by DEV. Hosted on the stage view (`StageHost`).
import SwiftUI

struct StageDropTarget: ViewModifier {
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        let device = store.features.device
        content
            .dropDestination(for: String.self, isEnabled: store.phase == .investigation) { _, session in
                device.drop(on: StageDropPicker.target(at: session.location), store: store)
            }
            .onDropSessionUpdated { session in
                switch session.phase {
                case .entering, .active:
                    device.hover(StageDropPicker.target(at: session.location))
                default:
                    device.hover(nil)
                }
            }
    }
}

@MainActor enum StageDropPicker {
    /// The scene target at a point in the stage view, or nil when the stage is not built or the point is
    /// under a panel.
    static func target(at point: CGPoint) -> SceneTarget? {
        guard let coordinator = StageCache.coordinator else { return nil }
        return coordinator.pick(SIMD2<Float>(Float(point.x), Float(point.y)), in: coordinator.realized.root.scene)
    }
}

extension View {
    /// Lets notebook cards be dropped on the figures of the stage this is applied to.
    func stageDropTarget() -> some View { modifier(StageDropTarget()) }
}
