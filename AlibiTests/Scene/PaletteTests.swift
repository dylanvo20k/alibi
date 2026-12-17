import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct PaletteTests {
    @Test func everyColourHasAnRGBInRange() {
        for c in PaletteColor.allCases {
            let v = Palette.rgb(c)
            #expect(v.min() >= 0 && v.max() <= 1, "\(c)")
        }
        #expect(simd_distance(Palette.rgb(.brass), SIMD3(0xD4, 0xA6, 0x4A) / 255) < 1e-6)
    }

    static let coats: [PaletteColor] = [.coat1, .coat2, .coat3, .coat4, .coat5, .coat6, .coat7, .coat8]

    @Test(arguments: coats)
    func suspectAccentsContrastWithWalls(_ accent: PaletteColor) {
        #expect(Palette.contrast(accent, .slate) >= 3, "\(accent): \(Palette.contrast(accent, .slate))")
    }

    /// Coat 2 is Halley's mustard, kept for the shipped figure; `mustardIsMoreOrangeThanBrass` covers it.
    @Test(arguments: coats.filter { $0 != .coat2 })
    func coatsNeverReadAsBrass(_ coat: PaletteColor) {
        let d = abs(Palette.hue(coat) - Palette.hue(.brass))
        #expect(min(d, 360 - d) >= 25, "\(coat)")
    }

    @Test(arguments: PaletteTheme.allCases)
    func themesOnlyRetintStructuralSlots(_ theme: PaletteTheme) {
        #expect(Set(Palette.row(for: theme).keys).isSubset(of: Palette.themedSlots))
        for color in PaletteColor.allCases where !Palette.themedSlots.contains(color) {
            #expect(Palette.hex(color, theme: theme) == Palette.hex(color))
        }
    }

    @Test func accentsAreDistinctFromEachOther() {
        let accents: [PaletteColor] = [.coat1, .coat2, .coat3]
        for a in accents { for b in accents where a != b { #expect(abs(Palette.hue(a) - Palette.hue(b)) > 30) } }
    }

    @Test func mustardIsMoreOrangeThanBrass() {
        // Hue angle: lower is redder. Mustard must read as paint, not as the "tap me" metal.
        #expect(Palette.hue(.coat2) + 6 < Palette.hue(.brass))
    }

    @Test func materialTableFitsTheBudget() {
        // Ten structural materials, three skins and eight coats; one blueprint uses at most 20 (DioramaBudgetTests).
        #expect(Palette.materials.count == 21)
        #expect(Palette.coatSlots.allSatisfy { Palette.materials.contains(Palette.coat($0)) })
        #expect(Set(Palette.materials).count == Palette.materials.count)
        #expect(Palette.materials.filter { $0.color == .brass }.allSatisfy { $0.finish == .metal })
        #expect(!Palette.materials.contains { $0.color == .alarm || $0.color == .night })
    }

    @Test func roomValuesStepFromFloorToWallToTrim() {
        // Three values per room: floor darkest, walls mid, trim lighter; no two adjacent surfaces share a value.
        let floor = Palette.luminance(.slateDeep), wall = Palette.luminance(.slate), trim = Palette.luminance(.slateLight)
        #expect(floor < wall && wall < trim)
        #expect(Palette.contrast(.slateDeep, .slate) > 1.15)
        #expect(Palette.contrast(.slate, .slateLight) > 1.3)
        #expect(Palette.contrast(.plywood, .slate) > 4)
    }

    @Test func noSurfaceIsPureBlack() {
        for m in Palette.materials { #expect(Palette.luminance(m.color) > 0.005, "\(m)") }
    }

    @Test(arguments: PaletteTheme.allCases)
    func themedStructuralSlotsKeepTheirRoles(_ theme: PaletteTheme) {
        // Whatever a theme sets, an empty row falls back to the observatory, so every theme stays usable.
        for slot in Palette.themedSlots {
            let v = Palette.rgb(slot, theme: theme)
            #expect(v.min() >= 0 && v.max() <= 1, "\(theme) \(slot)")
        }
        if Palette.row(for: theme).isEmpty {
            for slot in Palette.themedSlots { #expect(Palette.hex(slot, theme: theme) == Palette.hex(slot)) }
        }
    }
}
