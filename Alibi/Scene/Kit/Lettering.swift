// Scene/Kit/Lettering.swift
// Stroke capitals for the room name plates, like the strip letters of a museum letterboard. A system-font
// plate costs about 3,000 triangles (measured); these cost about 12 per stroke. The plinth title keeps the
// system font.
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
        ]
    }()

    static let gap: Float = 0.3
    static let space: Float = 0.45

    /// Width of `text` in cap-height units, including strokes.
    static func width(_ text: String, stroke: Float) -> Float {
        var w: Float = 0
        for (i, c) in text.uppercased().enumerated() {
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
        for (i, c) in text.uppercased().enumerated() {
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
