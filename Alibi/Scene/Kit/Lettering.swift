// Scene/Kit/Lettering.swift
// Stroke capitals for the room name plates and the plinth title, like the strip letters of a museum
// letterboard. A system-font plate costs about 3,000 triangles (measured); these cost 12 per stroke. Capitals,
// digits and `& ' - . , ! ? :`; accents are dropped and any other character leaves a gap.
import Foundation
import simd

enum Lettering {
    /// Centre-line polylines on a grid where the cap height is 1. `width` is the glyph's drawn width.
    struct Glyph {
        var width: Float
        var strokes: [[SIMD2<Float>]]
    }

    static let glyphs: [Character: Glyph] = {
        let round: [SIMD2<Float>] = [[0.15, 0], [0, 0.15], [0, 0.85], [0.15, 1], [0.45, 1], [0.6, 0.85], [0.6, 0.15],
                                     [0.45, 0], [0.15, 0]]
        let bowl: [SIMD2<Float>] = [[0, 0], [0, 1], [0.45, 1], [0.6, 0.85], [0.6, 0.62], [0.45, 0.47], [0, 0.47]]
        return [
            "A": Glyph(width: 0.64, strokes: [[[0, 0], [0.32, 1], [0.64, 0]], [[0.13, 0.36], [0.51, 0.36]]]),
            "B": Glyph(width: 0.6, strokes: [[[0, 0], [0, 1], [0.42, 1], [0.55, 0.88], [0.55, 0.64], [0.42, 0.52], [0, 0.52]],
                                             [[0.42, 0.52], [0.6, 0.4], [0.6, 0.13], [0.46, 0], [0, 0]]]),
            "C": Glyph(width: 0.6, strokes: [[[0.6, 0.82], [0.45, 1], [0.15, 1], [0, 0.85], [0, 0.15], [0.15, 0], [0.45, 0],
                                              [0.6, 0.18]]]),
            "D": Glyph(width: 0.6, strokes: [[[0, 0], [0, 1], [0.38, 1], [0.6, 0.78], [0.6, 0.22], [0.38, 0], [0, 0]]]),
            "E": Glyph(width: 0.56, strokes: [[[0.56, 1], [0, 1], [0, 0], [0.56, 0]], [[0, 0.5], [0.44, 0.5]]]),
            "F": Glyph(width: 0.56, strokes: [[[0.56, 1], [0, 1], [0, 0]], [[0, 0.5], [0.44, 0.5]]]),
            "G": Glyph(width: 0.6, strokes: [[[0.6, 0.82], [0.45, 1], [0.15, 1], [0, 0.85], [0, 0.15], [0.15, 0], [0.45, 0],
                                              [0.6, 0.15], [0.6, 0.45], [0.34, 0.45]]]),
            "H": Glyph(width: 0.6, strokes: [[[0, 0], [0, 1]], [[0.6, 0], [0.6, 1]], [[0, 0.5], [0.6, 0.5]]]),
            "I": Glyph(width: 0, strokes: [[[0, 0], [0, 1]]]),
            "K": Glyph(width: 0.58, strokes: [[[0, 0], [0, 1]], [[0.58, 1], [0, 0.42]], [[0.2, 0.62], [0.6, 0]]]),
            "M": Glyph(width: 0.76, strokes: [[[0, 0], [0, 1], [0.38, 0.42], [0.76, 1], [0.76, 0]]]),
            "N": Glyph(width: 0.6, strokes: [[[0, 0], [0, 1], [0.6, 0], [0.6, 1]]]),
            "O": Glyph(width: 0.6, strokes: [round]),
            "P": Glyph(width: 0.6, strokes: [bowl]),
            "R": Glyph(width: 0.6, strokes: [bowl, [[0.3, 0.47], [0.6, 0]]]),
            "S": Glyph(width: 0.6, strokes: [[[0.6, 0.82], [0.45, 1], [0.15, 1], [0, 0.85], [0, 0.66], [0.15, 0.53],
                                              [0.45, 0.47], [0.6, 0.34], [0.6, 0.15], [0.45, 0], [0.15, 0], [0, 0.18]]]),
            "T": Glyph(width: 0.6, strokes: [[[0, 1], [0.6, 1]], [[0.3, 1], [0.3, 0]]]),
            "U": Glyph(width: 0.6, strokes: [[[0, 1], [0, 0.15], [0.15, 0], [0.45, 0], [0.6, 0.15], [0.6, 1]]]),
            "V": Glyph(width: 0.62, strokes: [[[0, 1], [0.31, 0], [0.62, 1]]]),
            "Y": Glyph(width: 0.62, strokes: [[[0, 1], [0.31, 0.5], [0.62, 1]], [[0.31, 0.5], [0.31, 0]]]),
            "J": Glyph(width: 0.5, strokes: [[[0.5, 1], [0.5, 0.15], [0.35, 0], [0.12, 0], [0, 0.15]]]),
            "L": Glyph(width: 0.52, strokes: [[[0, 1], [0, 0], [0.52, 0]]]),
            "Q": Glyph(width: 0.6, strokes: [round, [[0.36, 0.24], [0.64, -0.06]]]),
            "W": Glyph(width: 0.84, strokes: [[[0, 1], [0.2, 0], [0.42, 0.62], [0.64, 0], [0.84, 1]]]),
            "X": Glyph(width: 0.6, strokes: [[[0, 0], [0.6, 1]], [[0, 1], [0.6, 0]]]),
            "Z": Glyph(width: 0.58, strokes: [[[0, 1], [0.58, 1], [0, 0], [0.58, 0]]]),
            "0": Glyph(width: 0.6, strokes: [round]),
            "1": Glyph(width: 0.3, strokes: [[[0.05, 0.8], [0.25, 1], [0.25, 0]]]),
            "2": Glyph(width: 0.6, strokes: [[[0, 0.82], [0.15, 1], [0.45, 1], [0.6, 0.85], [0.6, 0.62], [0, 0], [0.6, 0]]]),
            "3": Glyph(width: 0.6, strokes: [[[0, 0.85], [0.15, 1], [0.45, 1], [0.6, 0.85], [0.6, 0.65], [0.45, 0.52],
                                              [0.2, 0.52]],
                                             [[0.45, 0.52], [0.6, 0.38], [0.6, 0.15], [0.45, 0], [0.15, 0], [0, 0.15]]]),
            "4": Glyph(width: 0.62, strokes: [[[0.45, 0], [0.45, 1], [0, 0.32], [0.62, 0.32]]]),
            "5": Glyph(width: 0.6, strokes: [[[0.58, 1], [0.04, 1], [0, 0.55], [0.42, 0.58], [0.6, 0.42], [0.6, 0.15],
                                              [0.45, 0], [0.15, 0], [0, 0.15]]]),
            "6": Glyph(width: 0.6, strokes: [[[0.55, 0.92], [0.4, 1], [0.15, 1], [0, 0.82], [0, 0.15], [0.15, 0], [0.45, 0],
                                              [0.6, 0.15], [0.6, 0.42], [0.45, 0.56], [0.15, 0.56], [0, 0.42]]]),
            "7": Glyph(width: 0.6, strokes: [[[0, 1], [0.6, 1], [0.18, 0]]]),
            "8": Glyph(width: 0.6, strokes: [[[0.15, 0.52], [0.02, 0.65], [0.02, 0.88], [0.15, 1], [0.45, 1], [0.58, 0.88],
                                              [0.58, 0.65], [0.45, 0.52], [0.15, 0.52]],
                                             [[0.15, 0.52], [0, 0.38], [0, 0.15], [0.15, 0], [0.45, 0], [0.6, 0.15],
                                              [0.6, 0.38], [0.45, 0.52]]]),
            "9": Glyph(width: 0.6, strokes: [[[0.05, 0.08], [0.2, 0], [0.45, 0], [0.6, 0.18], [0.6, 0.85], [0.45, 1],
                                              [0.15, 1], [0, 0.85], [0, 0.58], [0.15, 0.44], [0.45, 0.44], [0.6, 0.58]]]),
            "&": Glyph(width: 0.62, strokes: [[[0.62, 0], [0.12, 0.6], [0.1, 0.85], [0.25, 1], [0.4, 0.85], [0.38, 0.65],
                                              [0, 0.3], [0, 0.12], [0.15, 0], [0.35, 0], [0.6, 0.35]]]),
            "'": Glyph(width: 0, strokes: [[[0, 1], [0, 0.75]]]),
            "-": Glyph(width: 0.35, strokes: [[[0, 0.45], [0.35, 0.45]]]),
            ".": Glyph(width: 0, strokes: [[[0, 0], [0, 0.02]]]),
            ",": Glyph(width: 0.05, strokes: [[[0.05, 0.08], [0, -0.12]]]),
            "!": Glyph(width: 0, strokes: [[[0, 1], [0, 0.3]], [[0, 0], [0, 0.02]]]),
            "?": Glyph(width: 0.6, strokes: [[[0, 0.82], [0.15, 1], [0.45, 1], [0.6, 0.85], [0.6, 0.65], [0.3, 0.45],
                                              [0.3, 0.28]], [[0.3, 0], [0.3, 0.02]]]),
            ":": Glyph(width: 0, strokes: [[[0, 0.6], [0, 0.62]], [[0, 0.1], [0, 0.12]]]),
        ]
    }()

    static let gap: Float = 0.3
    static let space: Float = 0.45

    /// The characters as they are lettered: capitals, accents dropped.
    static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil).uppercased()
    }

    /// True when every character of `text` has a glyph (spaces count).
    static func canLetter(_ text: String) -> Bool {
        normalized(text).allSatisfy { $0 == " " || glyphs[$0] != nil }
    }

    /// Width of `text` in cap-height units, including strokes.
    static func width(_ text: String, stroke: Float) -> Float {
        var w: Float = 0
        for (i, c) in normalized(text).enumerated() {
            if i > 0 { w += gap }
            w += c == " " ? space : (glyphs[c]?.width ?? 0.5) + stroke
        }
        return w
    }

    /// Strip letters centred on the origin in the XY plane, facing +Z, `depth` thick.
    static func mesh(_ text: String, capHeight: Float, depth: Float, stroke: Float = 0.16) -> Mesh {
        var m = Mesh()
        let total = width(text, stroke: stroke)
        var x = -total / 2
        for (i, c) in normalized(text).enumerated() {
            if i > 0 { x += gap }
            if c == " " { x += space; continue }
            guard let g = glyphs[c] else { x += 0.5 + stroke; continue }
            let origin = SIMD2<Float>(x + stroke / 2, -0.5)
            for line in g.strokes {
                for k in 0..<(line.count - 1) {
                    let a = (line[k] + origin) * capHeight, b = (line[k + 1] + origin) * capHeight
                    let d = b - a
                    let len = simd_length(d)
                    guard len > 1e-5 else { continue }
                    let bar = MeshMath.box(size: [len + stroke * capHeight, stroke * capHeight, depth], bevel: 0)
                    let rot = simd_quatf(angle: atan2(d.y, d.x), axis: [0, 0, 1])
                    let mid = (a + b) / 2
                    m.append(bar.transformed(by: MeshMath.transform(position: [mid.x, mid.y, 0], rotation: rot)))
                }
            }
            x += g.width + stroke
        }
        return m
    }
}
