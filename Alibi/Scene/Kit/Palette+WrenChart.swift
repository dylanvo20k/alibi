// Scene/Kit/Palette+WrenChart.swift
// The `auction` theme's structural colours (PLAN-GAME 4.4). Owned by DIO-wren.
// Harrowgate Hall on a wet night: oxblood walls over charcoal floors, stone-grey trim and slate roofs, mahogany
// furniture, bottle-green baize and lamp shades. Only the themed slots (`Palette.themedSlots`) are read.
import Foundation

extension Palette {
    static let auctionRow: [PaletteColor: UInt32] = [
        .night: 0x0C0E16,       // rain-dark sky
        .slateDeep: 0x26211F,   // charcoal floorboards
        .slate: 0x5E2026,       // oxblood walls
        .slateLight: 0x7D706A,  // stone-grey trim, slate roofs
        .plywood: 0xD4B68C,     // pale birch cut edges
        .walnut: 0x7A4B30,      // mahogany furniture
        .velvet: 0x22513F,      // bottle-green baize and shades
        .lampWarm: 0xFFC47A,    // lamplight through green glass, warm at the bulb
        .moon: 0x9FB1CF,        // grey-blue rain light
    ]
}
