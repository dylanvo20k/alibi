// Scene/Kit/Palette+GhostOrchid.swift
// The `glasshouse` theme's structural colours (PLAN-GAME 4.4). Owned by DIO-orchid.
// Only the themed slots (`Palette.themedSlots`) are read; an empty row keeps the observatory values.
// Green-black night, misty moonlight, lamp pools among the leaves. Values step floor < wall < trim, and the wall
// is dark enough that every coat the case's figures wear keeps 3:1 against it.
import Foundation

extension Palette {
    static let glasshouseRow: [PaletteColor: UInt32] = [
        .night: 0x08130F,       // green-black sky
        .slateDeep: 0x1F2A24,   // stone flags
        .slate: 0x243C31,       // bottle-green painted brick and ironwork
        .slateLight: 0x8FB5A0,  // pale verdigris glazing bars, ribs and skirting
        .plywood: 0xD2B98C,     // the cut edges stay warm
        .walnut: 0x4B3526,      // weathered teak: benches, tubs, the plinth; compost
        .velvet: 0x2E6B45,      // leaf green: foliage and the Best in Show cloth
        .lampWarm: 0xFFC46E,    // lamp pools a touch yellower among the leaves
        .moon: 0xB9D8E8,        // cool, misty moonlight through the glass
    ]
}
