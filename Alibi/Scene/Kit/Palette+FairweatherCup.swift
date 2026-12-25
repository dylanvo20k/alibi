// Scene/Kit/Palette+FairweatherCup.swift
// The `lighthouse` theme's structural colours (PLAN-GAME 4.4, docs/specs/DIO-fairweather.md section 6). Owned by
// DIO-fairweather. Gull Rock Light in a storm: cold whites outside, sea green-black inside, one warm lamp colour.
// Only the themed slots (`Palette.themedSlots`) are read. The wall stays dark enough for every coat the case's
// figures wear to keep 3:1 against it; the tower is white on the outside, where its cladding and every cut edge
// use the whitewash of the `plywood` slot.
import Foundation

extension Palette {
    static let lighthouseRow: [PaletteColor: UInt32] = [
        .night: 0x070D10,       // storm-black sky
        .slateDeep: 0x111B1E,   // wet black rock, tarred boards, iron
        .slate: 0x1B403D,       // sea green: painted walls, the sea itself
        .slateLight: 0xA9BBB8,  // weathered grey paint: rails, glazing bars, slates, the cupola's lead
        .plywood: 0xE6ECE8,     // whitewash: the tower's skin and every cut edge
        .walnut: 0x5A4A3B,      // salt-grey oak: furniture, the tender's thwarts, the plinth
        .velvet: 0x2B4A6B,      // storm-blue serge and oilskin
        .lampWarm: 0xFFB454,    // paraffin light, the one warm colour on the rock
        .moon: 0x9DB7C9,        // cold light through the rain
    ]
}
