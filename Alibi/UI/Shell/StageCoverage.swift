import CoreGraphics

/// How much of the stage is hidden at each edge, as fractions of its size (0...1), so shots can be
/// framed in the part the player can see. Mirrors the stage's own `Covered` value.
struct StageCoverage: Hashable, Sendable {
    var top: Float = 0
    var bottom: Float = 0
    var leading: Float = 0
    var trailing: Float = 0

    /// - Parameters:
    ///   - size: the stage's frame size.
    ///   - topInset: height covered at the top (status bar, toolbar) when the stage runs full bleed.
    ///   - bottomPanel: height of the panel sheet over the bottom edge, including the bottom safe area.
    ///   - occlusions: active occluding reserved regions, in the stage's coordinate space.
    static func compute(size: CGSize, topInset: CGFloat = 0, bottomPanel: CGFloat = 0,
                        occlusions: [CGRect] = []) -> StageCoverage {
        guard size.width > 0, size.height > 0 else { return StageCoverage() }
        var top = max(0, topInset)
        var bottom = max(0, bottomPanel)
        var leading: CGFloat = 0
        var trailing: CGFloat = 0
        let bounds = CGRect(origin: .zero, size: size)
        for region in occlusions {
            let r = region.intersection(bounds)
            guard !r.isNull, r.width > 0, r.height > 0 else { continue }
            // Attribute each region to the edge it costs least to give up.
            let candidates: [(CGFloat, Int)] = [
                (r.maxY / size.height, 0),                      // top
                ((size.height - r.minY) / size.height, 1),      // bottom
                (r.maxX / size.width, 2),                       // leading
                ((size.width - r.minX) / size.width, 3),        // trailing
            ]
            let best = candidates.min { $0.0 < $1.0 }!
            switch best.1 {
            case 0: top = max(top, r.maxY)
            case 1: bottom = max(bottom, size.height - r.minY)
            case 2: leading = max(leading, r.maxX)
            default: trailing = max(trailing, size.width - r.minX)
            }
        }
        func frac(_ v: CGFloat, _ total: CGFloat) -> Float { Float(min(1, max(0, v / total))) }
        return StageCoverage(top: frac(top, size.height), bottom: frac(bottom, size.height),
                             leading: frac(leading, size.width), trailing: frac(trailing, size.width))
    }
}

extension StageCoverage {
    /// The stage's own form of the same value.
    var covered: ShotPlanner.Covered {
        ShotPlanner.Covered(top: top, bottom: bottom, leading: leading, trailing: trailing)
    }
}
