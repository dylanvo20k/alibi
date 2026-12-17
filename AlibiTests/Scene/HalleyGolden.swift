import Foundation
import simd
@testable import Alibi

/// The Halley Lens as the hand-built `SceneBuilder.halleyLens` laid it out, recorded on 2026-12-16 just before
/// that builder was replaced by `Scene/Dioramas/HalleyLens.swift` (PLAN-GAME 4.7). Do not regenerate.
enum HalleyGolden {
    typealias Box = SceneLayout.Box

    static let bounds = Box(center: [0.0000, 3.9750, 0.0000], size: [13.0000, 9.5500, 6.0000])
    static let hidingPlace = Box(center: [-5.1625, 3.2000, 0.8500], size: [0.7700, 0.4100, 0.5100])
    static let prizeHome = Box(center: [0.4000, 4.2140, -0.3500], size: [0.5600, 0.4400, 0.5600])
    static let rooms: [String: Box] = [
        "archive": Box(center: [-4.2125, 4.4000, 0.0750], size: [3.2750, 2.8000, 4.8500]),
        "domeRoom": Box(center: [0.2500, 4.4000, 0.0750], size: [5.3500, 2.8000, 4.8500]),
        "eastStairs": Box(center: [4.4625, 4.4000, 0.0750], size: [2.7750, 2.8000, 4.8500]),
        "giftShop": Box(center: [-4.2125, 1.4000, 0.0750], size: [3.2750, 2.8000, 4.8500]),
        "keyNook": Box(center: [4.4625, 1.4000, 0.0750], size: [2.7750, 2.8000, 4.8500]),
        "reception": Box(center: [0.2500, 1.4000, 0.0750], size: [5.3500, 2.8000, 4.8500]),
    ]
    static let suspects: [String: Box] = [
        "bell": Box(center: [-0.2806, 0.8526, -0.1000], size: [0.8337, 1.7053, 0.6169]),
        "park": Box(center: [4.4218, 0.7835, 0.8659], size: [0.9356, 1.5670, 0.7156]),
        "vance": Box(center: [-0.7860, 3.9208, 0.4426], size: [0.6669, 1.8416, 0.6556]),
    ]
    static let evidence: [String: Box] = [
        "coat-ticket": Box(center: [-1.1700, 1.1499, -1.2600], size: [0.1755, 0.2997, 0.1755]),
        "display-case": Box(center: [0.4000, 3.7240, -0.3500], size: [0.7400, 1.4200, 0.7400]),
        "key-log": Box(center: [3.6425, 1.3283, -1.4500], size: [0.3810, 0.0567, 0.4729]),
        "sale-memo": Box(center: [-3.5725, 3.8370, -0.4202], size: [0.5219, 0.0540, 0.4784]),
        "till-log": Box(center: [-3.5686, 1.0623, -0.2415], size: [0.4769, 0.1272, 0.4336]),
    ]

    static let stats = SceneBlueprint.Stats(nodes: 179, drawnMeshes: 130, triangles: 44_858, materials: 16, lights: 10,
                                            shadowLights: 2)
    static let roomTitles = ["domeRoom": "Dome Room", "archive": "Archive", "reception": "Reception",
                             "giftShop": "Gift Shop", "keyNook": "Key Nook", "eastStairs": "East Stairs"]
    static let roomOrder = ["domeRoom", "archive", "reception", "giftShop", "keyNook", "eastStairs"]

    /// The hand-written rigs of the three figures.
    static let rigs: [String: FigureRig] = [
        "vance": FigureRig(height: 1.80, headRadius: 0.255, neck: 1.33, bodyRadius: 0.31, handRadius: 0.072,
                           handRest: [0.27, 0.80, 0.07], propHand: .handL, propRest: [0.25, 0.95, 0.06], habit: .glasses),
        "park": FigureRig(height: 1.52, headRadius: 0.225, neck: 1.09, bodyRadius: 0.34, handRadius: 0.075,
                          handRest: [0.40, 0.62, 0.06], propHand: .handR, propRest: [-0.40, 0.62, 0.06], habit: .keys),
        "bell": FigureRig(height: 1.66, headRadius: 0.24, neck: 1.22, bodyRadius: 0.32, handRadius: 0.074,
                          handRest: [0.36, 0.72, 0.08], propHand: .handR, propRest: [-0.33, 0.86, 0.16], habit: .bowTie),
    ]

    /// Rigs equal to float rounding (the carry rule computes what the hand-built rig typed).
    static func same(_ a: FigureRig, _ b: FigureRig) -> Bool {
        let scalars = [a.height - b.height, a.headRadius - b.headRadius, a.neck - b.neck, a.bodyRadius - b.bodyRadius,
                       a.handRadius - b.handRadius]
        return scalars.allSatisfy { abs($0) < 1e-5 } && simd_distance(a.handRest, b.handRest) < 1e-5
            && simd_distance(a.propRest, b.propRest) < 1e-5 && a.propHand == b.propHand && a.habit == b.habit
    }
}
