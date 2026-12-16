// Scene/Stage/StageEnvironment.swift
import CoreGraphics
import Foundation
import RealityKit
import simd

/// Ambient fill from a gradient drawn at launch (no image file): night blue above, a faint warm horizon.
@MainActor enum StageEnvironment {
    private static var cached: EnvironmentResource?
    /// Brightness of the fill (powers of two). Tuned by screenshot in the simulator; retune on hardware.
    static var exponent: Float {
        #if DEBUG
        if let v = UserDefaults.standard.object(forKey: "AlibiStageIBLExponent") as? String, let f = Float(v) { return f }
        #endif
        return 1.0
    }

    static func resource() -> EnvironmentResource? {
        if let cached { return cached }
        guard let image = gradientImage(width: 256, height: 128),
              let made = try? EnvironmentResource(equirectangular: image, withName: "stage.fill")
        else { return nil }
        cached = made
        return made
    }

    /// Equirectangular gradient: top row is straight up, bottom row straight down.
    static func gradientImage(width: Int, height: Int) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        func color(_ c: PaletteColor, _ scale: Float) -> CGColor {
            let v = Palette.rgb(c) * scale
            let components = [CGFloat(v.x), CGFloat(v.y), CGFloat(v.z), 1]
            return CGColor(colorSpace: space, components: components)
                ?? CGColor(srgbRed: components[0], green: components[1], blue: components[2], alpha: 1)
        }
        let stops: [(PaletteColor, Float, CGFloat)] = [
            (.walnut, 1.0, 0.0),       // nadir (CG origin is bottom-left, so 0 is the bottom row)
            (.walnut, 1.0, 0.3),
            (.lampWarm, 0.7, 0.5),     // faint warm horizon
            (.moon, 0.7, 0.62),
            (.slateLight, 1.0, 1.0),   // zenith
        ]
        let colors = stops.map { color($0.0, $0.1) } as CFArray
        var locations = stops.map(\.2)
        guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: &locations) else { return nil }
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        return context.makeImage()
    }

    /// Puts the image-based light on `root` and makes every model under it receive it.
    static func install(on root: Entity) {
        guard let resource = resource() else { return }
        root.components.set(ImageBasedLightComponent(source: .single(resource), intensityExponent: StageEnvironment.exponent))
        func visit(_ e: Entity) {
            if e.components[ModelComponent.self] != nil {
                e.components.set(ImageBasedLightReceiverComponent(imageBasedLight: root))
            }
            for child in e.children { visit(child) }
        }
        visit(root)
    }
}
