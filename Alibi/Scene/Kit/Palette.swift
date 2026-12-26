// Scene/Kit/Palette.swift
// With its theme rows in `Palette+<Case>.swift`, the only place under Scene/ where colour values are written down.
import Foundation
import simd

enum Palette {
    /// sRGB hex per palette colour (PLAN-3D 3.3), in the observatory theme. Coats 1 to 3 are The Halley Lens's
    /// teal, mustard and burgundy: lighter than the plan's first draft so each keeps a 3:1 contrast against
    /// `slate` walls, and the mustard pushed towards orange so it never reads as brass.
    static func hex(_ color: PaletteColor) -> UInt32 {
        switch color {
        case .night: 0x0A0D1F
        case .slateDeep: 0x1B2340
        case .slate: 0x2B3560
        case .slateLight: 0x46538A
        case .plywood: 0xC9A77A
        case .walnut: 0x4A2F22
        case .velvet: 0x7A1F33
        case .brass: 0xD4A64A
        case .paper: 0xEFE6D2
        case .lampWarm: 0xFFB866
        case .moon: 0xAFC4FF
        case .skinLight: 0xF0C9A8
        case .skinMid: 0xC98F6B
        case .skinDeep: 0x8A5A3C
        case .alarm: 0xFF5A4A
        case .coat1: 0x2A9A93
        case .coat2: 0xD9842E
        case .coat3: 0xD85A72
        case .coat4: 0x8C9BEA
        case .coat5: 0x5DB36A
        case .coat6: 0xB585D6
        case .coat7: 0xA6C84E
        case .coat8: 0x5FB8DB
        }
    }

    /// Structural slots a theme re-tints; everything else is global (PLAN-GAME 4.4).
    static let themedSlots: Set<PaletteColor> = [.night, .slateDeep, .slate, .slateLight, .plywood, .walnut, .velvet,
                                                 .lampWarm, .moon]

    /// The theme's value for a themed slot, else the global value.
    static func hex(_ color: PaletteColor, theme: PaletteTheme) -> UInt32 {
        guard themedSlots.contains(color), let value = row(for: theme)[color] else { return hex(color) }
        return value
    }

    /// sRGB components in 0...1 for a theme.
    static func rgb(_ color: PaletteColor, theme: PaletteTheme) -> SIMD3<Float> {
        let h = hex(color, theme: theme)
        return SIMD3(Float((h >> 16) & 0xFF), Float((h >> 8) & 0xFF), Float(h & 0xFF)) / 255
    }

    /// A theme's overrides. Empty rows fall back to the observatory values. Each diorama author owns its row.
    static func row(for theme: PaletteTheme) -> [PaletteColor: UInt32] {
        switch theme {
        case .observatory: [:]
        case .sleeper: sleeperRow
        case .theatre: theatreRow
        case .glasshouse: glasshouseRow
        case .auction: auctionRow
        case .lighthouse: lighthouseRow
        case .cabinet: cabinetRow
        }
    }

    /// sRGB components in 0...1. The stage builds its materials and light colours from this.
    static func rgb(_ color: PaletteColor) -> SIMD3<Float> {
        let h = hex(color)
        return SIMD3(Float((h >> 16) & 0xFF), Float((h >> 8) & 0xFF), Float(h & 0xFF)) / 255
    }

    /// Linear-light components (sRGB transfer removed).
    static func linear(_ color: PaletteColor) -> SIMD3<Float> {
        let c = rgb(color)
        func lin(_ v: Float) -> Float { v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4) }
        return SIMD3(lin(c.x), lin(c.y), lin(c.z))
    }

    /// WCAG relative luminance.
    static func luminance(_ color: PaletteColor) -> Float {
        dot(linear(color), SIMD3(0.2126, 0.7152, 0.0722))
    }

    /// WCAG contrast ratio, always >= 1.
    static func contrast(_ a: PaletteColor, _ b: PaletteColor) -> Float {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// Hue in degrees, 0..<360.
    static func hue(_ color: PaletteColor) -> Float {
        let c = rgb(color)
        let mx = max(c.x, c.y, c.z), mn = min(c.x, c.y, c.z), d = mx - mn
        guard d > 0 else { return 0 }
        var h: Float
        if mx == c.x { h = (c.y - c.z) / d } else if mx == c.y { h = (c.z - c.x) / d + 2 } else { h = (c.x - c.y) / d + 4 }
        h *= 60
        return h < 0 ? h + 360 : h
    }

    // MARK: Storm cloud (decision D36)

    /// How far each band of storm cloud is lifted from the theme's night towards its moonlight, lowest band
    /// first: the cloud is lightest near the horizon and sinks into the night as it climbs.
    static let cloudLift: [Float] = [0.17, 0.12, 0.08]

    /// sRGB components in 0...1 of one band of storm cloud, in the theme's night colours.
    static func cloud(band: Int, theme: PaletteTheme) -> SIMD3<Float> {
        let lift = cloudLift[min(max(band, 0), cloudLift.count - 1)]
        return simd_mix(rgb(.night, theme: theme), rgb(.moon, theme: theme), SIMD3(repeating: lift))
    }

    // MARK: Material table (PLAN-3D 3.2 rule 7; PLAN-GAME 4.5: at most 20 used by one blueprint)

    static let floor = MaterialSpec(color: .slateDeep, finish: .matte)
    static let wall = MaterialSpec(color: .slate, finish: .matte)
    static let trim = MaterialSpec(color: .slateLight, finish: .matte)
    static let cut = MaterialSpec(color: .plywood, finish: .matte)
    static let wood = MaterialSpec(color: .walnut, finish: .matte)
    static let velvet = MaterialSpec(color: .velvet, finish: .velvet)
    static let brass = MaterialSpec(color: .brass, finish: .metal)
    static let paper = MaterialSpec(color: .paper, finish: .matte)
    /// Warm-tinted glass: display case, lens, lamp halos, the champagne flute.
    static let glass = MaterialSpec(color: .lampWarm, finish: .glass)
    /// Lamp globes, stars, the dome slit, small flames.
    static let glow = MaterialSpec(color: .lampWarm, finish: .emissive)
    static let skinLight = MaterialSpec(color: .skinLight, finish: .matte)
    static let skinMid = MaterialSpec(color: .skinMid, finish: .matte)
    static let skinDeep = MaterialSpec(color: .skinDeep, finish: .matte)
    static let skins = [skinLight, skinMid, skinDeep]

    /// The eight coat slots, global across themes.
    static let coatSlots: [PaletteColor] = [.coat1, .coat2, .coat3, .coat4, .coat5, .coat6, .coat7, .coat8]

    /// A coat slot's matte material.
    static func coat(_ slot: PaletteColor) -> MaterialSpec { MaterialSpec(color: slot, finish: .matte) }

    static let materials: [MaterialSpec] = [floor, wall, trim, cut, wood, velvet, brass, paper, glass, glow]
        + skins + coatSlots.map(coat)

    /// Short stable name for node naming.
    static func name(_ m: MaterialSpec) -> String { "\(m.color.rawValue)-\(m.finish.rawValue)" }
}
