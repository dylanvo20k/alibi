// Scene/Stage/StageMaterials.swift
import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// MaterialSpec -> RealityKit material, cached so each spec exists once, in one palette theme.
/// Colours come from `Palette.rgb(_:theme:)`; no colour literal lives in Stage/.
@MainActor final class StageMaterials {
    let theme: PaletteTheme
    private var cache: [MaterialSpec: any RealityKit.Material] = [:]

    init(theme: PaletteTheme = .observatory) {
        self.theme = theme
    }

    var uniqueCount: Int { cache.count }

    func material(_ spec: MaterialSpec) -> any RealityKit.Material {
        if let cached = cache[spec] { return cached }
        let made = Self.make(spec, theme: theme)
        cache[spec] = made
        return made
    }

    static func make(_ spec: MaterialSpec, theme: PaletteTheme = .observatory,
                     emissiveBoost: Float = 1) -> any RealityKit.Material {
        let color = uiColor(spec.color, theme: theme)
        switch spec.finish {
        case .unlit:
            return UnlitMaterial(color: color)
        case .matte, .metal, .glass, .velvet, .emissive:
            var m = PhysicallyBasedMaterial()
            m.baseColor = .init(tint: color)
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
                m.emissiveColor = .init(color: color)
                m.emissiveIntensity = 2 * emissiveBoost
            case .unlit:
                break
            }
            return m
        }
    }

    // MARK: Colours

    static func rgb(_ color: PaletteColor, theme: PaletteTheme = .observatory) -> SIMD3<Float> {
        Palette.rgb(color, theme: theme)
    }

    static func uiColor(_ color: PaletteColor, theme: PaletteTheme = .observatory, alpha: CGFloat = 1) -> UIColor {
        let c = rgb(color, theme: theme)
        return UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: alpha)
    }

    static func cgColor(_ color: PaletteColor, theme: PaletteTheme = .observatory) -> CGColor {
        uiColor(color, theme: theme).cgColor
    }

    static func swiftUIColor(_ color: PaletteColor, theme: PaletteTheme = .observatory) -> SwiftUI.Color {
        SwiftUI.Color(uiColor: uiColor(color, theme: theme))
    }

    /// Linear blend between two palette colours, for light tints.
    static func mix(_ a: PaletteColor, _ b: PaletteColor, _ t: Float, theme: PaletteTheme = .observatory) -> UIColor {
        let c = simd_mix(rgb(a, theme: theme), rgb(b, theme: theme), SIMD3<Float>(repeating: min(max(t, 0), 1)))
        return UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    }
}
