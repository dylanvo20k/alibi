// Scene/Stage/StageMaterials.swift
import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// MaterialSpec -> RealityKit material, cached so each spec exists once.
/// Colours come from `Palette.rgb`; no colour literal lives in Stage/.
@MainActor final class StageMaterials {
    private var cache: [MaterialSpec: any RealityKit.Material] = [:]

    var uniqueCount: Int { cache.count }

    func material(_ spec: MaterialSpec) -> any RealityKit.Material {
        if let cached = cache[spec] { return cached }
        let made = Self.make(spec)
        cache[spec] = made
        return made
    }

    static func make(_ spec: MaterialSpec, emissiveBoost: Float = 1) -> any RealityKit.Material {
        switch spec.finish {
        case .unlit:
            return UnlitMaterial(color: uiColor(spec.color))
        case .matte, .metal, .glass, .velvet, .emissive:
            var m = PhysicallyBasedMaterial()
            m.baseColor = .init(tint: uiColor(spec.color))
            switch spec.finish {
            case .matte:
                m.roughness = 0.85
                m.metallic = 0.0
            case .metal:
                m.roughness = 0.35
                m.metallic = 1.0
            case .glass:
                m.roughness = 0.05
                m.metallic = 0.0
                m.clearcoat = 1.0
                m.blending = .transparent(opacity: 0.18)
            case .velvet:
                m.roughness = 1.0
                m.metallic = 0.0
            case .emissive:
                m.roughness = 0.6
                m.metallic = 0.0
                m.emissiveColor = .init(color: uiColor(spec.color))
                m.emissiveIntensity = 2 * emissiveBoost
            case .unlit:
                break
            }
            return m
        }
    }

    // MARK: Colours

    static func rgb(_ color: PaletteColor) -> SIMD3<Float> { Palette.rgb(color) }

    static func uiColor(_ color: PaletteColor, alpha: CGFloat = 1) -> UIColor {
        let c = rgb(color)
        return UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: alpha)
    }

    static func cgColor(_ color: PaletteColor) -> CGColor { uiColor(color).cgColor }

    static func swiftUIColor(_ color: PaletteColor) -> SwiftUI.Color { SwiftUI.Color(uiColor: uiColor(color)) }

    /// Linear blend between two palette colours, for light tints.
    static func mix(_ a: PaletteColor, _ b: PaletteColor, _ t: Float) -> UIColor {
        let c = simd_mix(rgb(a), rgb(b), SIMD3<Float>(repeating: min(max(t, 0), 1)))
        return UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    }
}
