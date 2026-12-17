// Scene/Kit/Palette+PromptBook.swift
// The `theatre` theme's structural colours (PLAN-GAME 4.4, docs/specs/DIO-prompt.md section 6). Owned by
// DIO-prompt. Plum walls, black boards, mauve trim, mahogany, crimson velvet, gold light, lilac moon. Plywood
// keeps the global value.
import Foundation

extension Palette {
    static let theatreRow: [PaletteColor: UInt32] = [
        .night: 0x0C0710,
        .slateDeep: 0x1C1419,
        .slate: 0x3E2140,
        .slateLight: 0x6B3F66,
        .walnut: 0x3B2218,
        .velvet: 0xA3182F,
        .lampWarm: 0xFFC35C,
        .moon: 0xC9B8FF,
    ]
}
