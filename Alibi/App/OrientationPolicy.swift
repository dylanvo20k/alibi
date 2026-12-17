// App/OrientationPolicy.swift
import SwiftUI
import UIKit

/// Regular iPhones play upright only. The iPhone Duo keeps every orientation, because its inner display is
/// meant to be used in both. There is no "is this a foldable" flag, so the Duo is recognised by its hinge:
/// `UIHingeInteraction` only ever reports a hinge on hardware that has one. Until that report arrives the
/// policy is portrait, which is also the right answer on every other iPhone.
@MainActor
final class OrientationPolicy {
    static let shared = OrientationPolicy()

    /// Sticky: once a hinge has been seen this launch, the device is a Duo. A nil update only means the
    /// interaction left a hierarchy, not that the hinge disappeared.
    private(set) var hasHinge = false

    var mask: UIInterfaceOrientationMask { Self.mask(hasHinge: hasHinge) }

    nonisolated static func mask(hasHinge: Bool) -> UIInterfaceOrientationMask {
        hasHinge ? .all : .portrait
    }

    func hingeReported(available: Bool) {
        #if DEBUG
        print("ALIBI_HINGE available=\(available)")
        #endif
        guard available, !hasHinge else { return }
        hasHinge = true
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        }
        #if DEBUG
        DebugOrientation.apply()   // a launch-time rotation request may have arrived before the hinge did
        #endif
    }
}

final class AlibiAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationPolicy.shared.mask
    }
}

/// An invisible view that carries the hinge interaction into the window's hierarchy.
private struct HingeProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.addInteraction(UIHingeInteraction { _, update in
            OrientationPolicy.shared.hingeReported(available: update.hinge != nil)
        })
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

extension View {
    /// Attach once near the root so the orientation policy learns whether this device has a hinge.
    func detectsHinge() -> some View {
        background(HingeProbe().frame(width: 0, height: 0).accessibilityHidden(true))
    }
}
