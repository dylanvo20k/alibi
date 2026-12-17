// Scene/Kit/Palette+KestrelViolin.swift
// The `sleeper` theme's structural colours (PLAN-GAME 4.4). Owned by DIO-kestrel.
// The Aurora Limited: teal panelling with cream trim, claret upholstery, mahogany fittings, amber lamps and a cold
// snow-light moon. The wall stays dark enough for every coat the case uses to keep 3:1 against it, and the cream
// trim stays far less saturated than brass so it never reads as something to tap (KestrelViolinTests).
import Foundation

extension Palette {
    static let sleeperRow: [PaletteColor: UInt32] = [
        .night: 0x0C1526,       // snowy night over Halvard Pass
        .slateDeep: 0x112A2B,   // floor: deep teal carpet, the roof's iron and the running gear
        .slate: 0x173D3F,       // wall: teal panelling
        .slateLight: 0xD2CBAE,  // trim: cream mouldings, the livery's window band
        .plywood: 0xC29C68,     // cut edges and the violin's honey top
        .walnut: 0x5C3322,      // mahogany fittings
        .velvet: 0x86283B,      // claret berths and banquettes
        .lampWarm: 0xFFB35C,    // amber carriage lamps
        .moon: 0xB5C9F2,        // moonlight off the snow
    ]
}
