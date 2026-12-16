#!/usr/bin/env swift
// scripts/make_icon.swift
// Draws the app icon in code with Core Graphics: a brass magnifier over a tiny observatory dome on a deep
// night-blue sky, in the diorama's palette (Alibi/Scene/Kit/Palette.swift). The lens magnifies the scene
// behind it. Writes three 1024 px PNGs and the asset catalog's Contents.json:
//
//   AppIcon.png         default: opaque, no alpha channel
//   AppIcon-Dark.png    dark appearance: the magnifier on a transparent background (the system adds the dark backdrop)
//   AppIcon-Tinted.png  tinted appearance: greyscale on transparent (the system applies the tint)
//
// Usage: swift scripts/make_icon.swift [output .appiconset directory]
//        (default Alibi/Resources/Assets.xcassets/AppIcon.appiconset)
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: Palette (values copied from Alibi/Scene/Kit/Palette.swift)

struct RGB {
    var r, g, b: CGFloat
    init(_ hex: UInt32) {
        r = CGFloat((hex >> 16) & 0xFF) / 255
        g = CGFloat((hex >> 8) & 0xFF) / 255
        b = CGFloat(hex & 0xFF) / 255
    }
    init(r: CGFloat, g: CGFloat, b: CGFloat) { self.r = r; self.g = g; self.b = b }
    func mix(_ o: RGB, _ t: CGFloat) -> RGB { RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t) }
    func scaled(_ k: CGFloat) -> RGB { RGB(r: min(1, r * k), g: min(1, g * k), b: min(1, b * k)) }
}

let night = RGB(0x0A0D1F), slateDeep = RGB(0x1B2340), slate = RGB(0x2B3560), slateLight = RGB(0x46538A)
let brass = RGB(0xD4A64A), walnut = RGB(0x4A2F22), paper = RGB(0xEFE6D2), lampWarm = RGB(0xFFB866)
let moon = RGB(0xAFC4FF), plywood = RGB(0xC9A77A)

enum Variant: String, CaseIterable { case standard = "AppIcon", dark = "AppIcon-Dark", tinted = "AppIcon-Tinted" }

let size = 1024
let S = CGFloat(size)
let space = CGColorSpace(name: CGColorSpace.sRGB)!

// Geometry (y grows downwards: the context is flipped below).
let lensCenter = CGPoint(x: 452, y: 446)
let lensRadius: CGFloat = 262          // to the inner edge of the brass ring
let ringWidth: CGFloat = 58
let magnification: CGFloat = 1.75
let horizonY: CGFloat = 600            // where the hill meets the sky at the dome
let domeCenterX: CGFloat = 452

// MARK: Drawing helpers

final class Painter {
    let ctx: CGContext
    let variant: Variant
    init(_ ctx: CGContext, _ variant: Variant) { self.ctx = ctx; self.variant = variant }

    /// Colour for the variant: the tinted icon is greyscale, with brightness kept for the tint to work on.
    func color(_ c: RGB, _ a: CGFloat = 1) -> CGColor {
        if variant == .tinted {
            let l = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
            let lifted = min(1, pow(l, 0.75) * 1.05)
            return CGColor(colorSpace: space, components: [lifted, lifted, lifted, a])!
        }
        return CGColor(colorSpace: space, components: [c.r, c.g, c.b, a])!
    }

    func gradient(_ stops: [(RGB, CGFloat, CGFloat)]) -> CGGradient {
        CGGradient(colorsSpace: space, colors: stops.map { color($0.0, $0.2) } as CFArray,
                   locations: stops.map { $0.1 })!
    }

    func fill(_ path: CGPath, _ c: RGB, _ a: CGFloat = 1) {
        ctx.addPath(path); ctx.setFillColor(color(c, a)); ctx.fillPath()
    }

    func circle(_ center: CGPoint, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2), transform: nil)
    }

    func radialGlow(_ center: CGPoint, _ r: CGFloat, _ c: RGB, _ a: CGFloat) {
        ctx.drawRadialGradient(gradient([(c, 0, a), (c, 1, 0)]), startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: r, options: [])
    }

    // MARK: The night scene: sky, stars, moon glow, hill and the observatory.

    func scene(sky: Bool) {
        if sky {
            ctx.saveGState()
            ctx.drawLinearGradient(gradient([(slate, 0, 1), (slateDeep, 0.45, 1), (night, 1, 1)]),
                                   start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: S), options: [])
            ctx.restoreGState()
            // Moonlight haze, upper right, behind the lens.
            radialGlow(CGPoint(x: 760, y: 210), 520, moon, 0.20)
        }
        // A pale glow along the horizon so the hill reads as a silhouette.
        ctx.saveGState()
        ctx.translateBy(x: domeCenterX, y: horizonY)
        ctx.scaleBy(x: 2.4, y: 1)
        radialGlow(.zero, 230, slateLight, 0.55)
        ctx.restoreGState()
        // Crescent moon.
        let moonC = CGPoint(x: 826, y: 168), moonR: CGFloat = 44
        radialGlow(moonC, 150, moon, 0.30)
        ctx.saveGState()
        ctx.addPath(circle(moonC, moonR)); ctx.clip()
        let crescent = CGMutablePath()
        crescent.addPath(circle(moonC, moonR))
        crescent.addPath(circle(CGPoint(x: moonC.x - 22, y: moonC.y - 14), moonR * 0.9))
        ctx.addPath(crescent); ctx.setFillColor(color(moon.mix(paper, 0.4))); ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()

        // Stars.
        let stars: [(CGFloat, CGFloat, CGFloat)] = [
            (150, 170, 5), (262, 104, 3.5), (612, 150, 4), (842, 96, 5.5), (930, 300, 3.5), (96, 380, 3.5),
            (360, 250, 3), (540, 300, 3.5), (720, 410, 3), (210, 520, 2.5), (880, 520, 3), (470, 120, 2.5),
        ]
        for s in stars {
            radialGlow(CGPoint(x: s.0, y: s.1), s.2 * 4, paper, 0.18)
            fill(circle(CGPoint(x: s.0, y: s.1), s.2), paper, 0.92)
        }

        // Rolling hill.
        let hill = CGMutablePath()
        hill.move(to: CGPoint(x: -20, y: horizonY + 70))
        hill.addCurve(to: CGPoint(x: domeCenterX, y: horizonY),
                      control1: CGPoint(x: 160, y: horizonY + 20), control2: CGPoint(x: 300, y: horizonY))
        hill.addCurve(to: CGPoint(x: S + 20, y: horizonY + 110),
                      control1: CGPoint(x: 640, y: horizonY), control2: CGPoint(x: 860, y: horizonY + 40))
        hill.addLine(to: CGPoint(x: S + 20, y: S + 20))
        hill.addLine(to: CGPoint(x: -20, y: S + 20))
        hill.closeSubpath()
        ctx.saveGState()
        ctx.addPath(hill); ctx.clip()
        ctx.drawLinearGradient(gradient([(night.mix(slateDeep, 0.5), 0, 1), (night.scaled(0.7), 1, 1)]),
                               start: CGPoint(x: 0, y: horizonY), end: CGPoint(x: 0, y: S), options: [])
        ctx.restoreGState()
        // Moonlit crest.
        ctx.saveGState()
        ctx.addPath(hill); ctx.setStrokeColor(color(moon, 0.35)); ctx.setLineWidth(3); ctx.strokePath()
        ctx.restoreGState()

        observatory()
    }

    /// A tiny observatory on the brow of the hill: a drum, a dome with a lit slit, a door.
    func observatory() {
        let cx = domeCenterX, ground = horizonY + 2
        let drumW: CGFloat = 70, drumH: CGFloat = 30, domeR: CGFloat = 38
        let drumTop = ground - drumH

        // Lamp glow around the building.
        radialGlow(CGPoint(x: cx, y: drumTop), 90, lampWarm, 0.22)

        // Drum.
        fill(CGPath(rect: CGRect(x: cx - drumW / 2, y: drumTop, width: drumW, height: drumH + 4), transform: nil),
             slateDeep.mix(slate, 0.3))
        // Dome.
        let dome = CGMutablePath()
        dome.addArc(center: CGPoint(x: cx, y: drumTop), radius: domeR, startAngle: .pi, endAngle: 0, clockwise: false)
        dome.closeSubpath()
        ctx.saveGState()
        ctx.addPath(dome); ctx.clip()
        ctx.drawLinearGradient(gradient([(slateLight, 0, 1), (slateDeep, 1, 1)]),
                               start: CGPoint(x: cx - domeR, y: drumTop - domeR), end: CGPoint(x: cx + domeR, y: drumTop),
                               options: [])
        ctx.restoreGState()
        // The slit, lit from inside.
        fill(CGPath(roundedRect: CGRect(x: cx - 6, y: drumTop - domeR + 3, width: 12, height: domeR - 3),
                    cornerWidth: 4, cornerHeight: 4, transform: nil), lampWarm)
        // Brass telescope through the slit.
        ctx.saveGState()
        ctx.setStrokeColor(color(brass)); ctx.setLineWidth(8); ctx.setLineCap(.butt)
        ctx.move(to: CGPoint(x: cx + 1, y: drumTop - 16)); ctx.addLine(to: CGPoint(x: cx + 24, y: drumTop - 48))
        ctx.strokePath()
        ctx.setLineWidth(11)
        ctx.move(to: CGPoint(x: cx + 21, y: drumTop - 44)); ctx.addLine(to: CGPoint(x: cx + 28, y: drumTop - 54))
        ctx.strokePath()
        ctx.restoreGState()
        // Rim and door.
        fill(CGPath(roundedRect: CGRect(x: cx - domeR - 3, y: drumTop - 3, width: (domeR + 3) * 2, height: 6),
                    cornerWidth: 3, cornerHeight: 3, transform: nil), brass)
        fill(CGPath(roundedRect: CGRect(x: cx - 7, y: ground - 20, width: 14, height: 22),
                    cornerWidth: 7, cornerHeight: 7, transform: nil), lampWarm, 0.9)
    }

    // MARK: The magnifier.

    func handle() {
        // Along the lower-right diagonal from the ring.
        let angle: CGFloat = .pi / 4
        let dir = CGPoint(x: cos(angle), y: sin(angle))
        let ringOuter = lensRadius + ringWidth
        func at(_ d: CGFloat) -> CGPoint { CGPoint(x: lensCenter.x + dir.x * d, y: lensCenter.y + dir.y * d) }

        ctx.saveGState()
        ctx.translateBy(x: lensCenter.x, y: lensCenter.y)
        ctx.rotate(by: angle)
        // In this frame the handle runs along +x.
        let neckStart = ringOuter - 8, ferruleEnd = ringOuter + 70, gripEnd = ringOuter + 290
        // Shadow under the handle.
        ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 24, color: color(night, variant == .standard ? 0.6 : (variant == .dark ? 0.35 : 0)))
        // Grip: walnut with rounded end.
        let grip = CGPath(roundedRect: CGRect(x: ferruleEnd - 10, y: -44, width: gripEnd - ferruleEnd + 10, height: 88),
                          cornerWidth: 44, cornerHeight: 44, transform: nil)
        fill(grip, walnut)
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.saveGState()
        ctx.addPath(grip); ctx.clip()
        ctx.drawLinearGradient(gradient([(walnut.scaled(1.9), 0, 1), (walnut.scaled(1.25), 0.35, 1), (walnut.scaled(0.6), 1, 1)]),
                               start: CGPoint(x: 0, y: -44), end: CGPoint(x: 0, y: 44), options: [])
        ctx.restoreGState()
        // Brass end cap.
        ctx.saveGState()
        ctx.addPath(grip); ctx.clip()
        fill(CGPath(rect: CGRect(x: gripEnd - 22, y: -50, width: 30, height: 100), transform: nil), brass.scaled(0.85))
        fill(CGPath(rect: CGRect(x: gripEnd - 22, y: -50, width: 5, height: 100), transform: nil), RGB(0xFFE7A8), 0.8)
        ctx.restoreGState()
        // Ferrule (neck) in brass, with two bands.
        let ferrule = CGPath(roundedRect: CGRect(x: neckStart, y: -36, width: ferruleEnd - neckStart + 6, height: 72),
                             cornerWidth: 12, cornerHeight: 12, transform: nil)
        ctx.saveGState()
        ctx.addPath(ferrule); ctx.clip()
        ctx.drawLinearGradient(brassGradient(), start: CGPoint(x: 0, y: -36), end: CGPoint(x: 0, y: 36), options: [])
        ctx.restoreGState()
        for x in [ferruleEnd - 14, ferruleEnd + 2] {
            fill(CGPath(rect: CGRect(x: x, y: -38, width: 8, height: 76), transform: nil), brass.scaled(0.62))
        }
        ctx.restoreGState()
        _ = at(0)
    }

    func brassGradient() -> CGGradient {
        gradient([(RGB(0xFFE7A8), 0, 1), (brass, 0.35, 1), (brass.scaled(0.72), 0.7, 1), (RGB(0x6E4E1C), 1, 1)])
    }

    func lens(skyInside: Bool) {
        let inner = circle(lensCenter, lensRadius)

        // Magnified scene inside the lens.
        ctx.saveGState()
        ctx.addPath(inner); ctx.clip()
        ctx.translateBy(x: lensCenter.x, y: lensCenter.y)
        ctx.scaleBy(x: magnification, y: magnification)
        // Aim the lens slightly low so the observatory sits in its lower half.
        ctx.translateBy(x: -lensCenter.x, y: -lensCenter.y - 58)
        if skyInside {
            ctx.drawLinearGradient(gradient([(slate, 0, 1), (slateDeep, 0.5, 1), (night, 1, 1)]),
                                   start: CGPoint(x: 0, y: 80), end: CGPoint(x: 0, y: 800), options: [])
            radialGlow(CGPoint(x: 600, y: 300), 380, moon, 0.18)
        }
        scene(sky: false)
        ctx.restoreGState()

        // Glass: a cool sheen, a bright crescent highlight top-left and a soft vignette at the rim.
        ctx.saveGState()
        ctx.addPath(inner); ctx.clip()
        ctx.drawRadialGradient(gradient([(moon, 0, 0.0), (moon, 0.78, 0.04), (night, 1, 0.55)]),
                               startCenter: lensCenter, startRadius: 0, endCenter: lensCenter, endRadius: lensRadius,
                               options: [])
        let highlight = CGMutablePath()
        highlight.addArc(center: lensCenter, radius: lensRadius - 34, startAngle: .pi * 1.08, endAngle: .pi * 1.42, clockwise: false)
        ctx.setStrokeColor(color(paper, 0.10)); ctx.setLineWidth(40); ctx.setLineCap(.round)
        ctx.addPath(highlight); ctx.strokePath()
        ctx.setStrokeColor(color(paper, 0.38)); ctx.setLineWidth(12)
        ctx.addPath(highlight); ctx.strokePath()
        ctx.restoreGState()

        // Brass ring: an annulus with a turned-metal gradient, an inner bevel and an outer lip.
        let ring = CGMutablePath()
        ring.addPath(circle(lensCenter, lensRadius + ringWidth))
        ring.addPath(inner)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 36, color: color(night, variant == .standard ? 0.7 : (variant == .dark ? 0.4 : 0)))
        ctx.addPath(ring); ctx.setFillColor(color(brass)); ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(ring); ctx.clip(using: .evenOdd)
        let r = lensRadius + ringWidth
        ctx.drawLinearGradient(brassGradient(), start: CGPoint(x: lensCenter.x - r * 0.7, y: lensCenter.y - r * 0.7),
                               end: CGPoint(x: lensCenter.x + r * 0.7, y: lensCenter.y + r * 0.7), options: [])
        ctx.restoreGState()
        // Bevels.
        ctx.saveGState()
        ctx.setLineWidth(6)
        ctx.setStrokeColor(color(RGB(0x5A3E14), 0.9)); ctx.addPath(circle(lensCenter, lensRadius + 3)); ctx.strokePath()
        ctx.setLineWidth(4)
        ctx.setStrokeColor(color(RGB(0xFFF0C4), 0.55)); ctx.addPath(circle(lensCenter, lensRadius + ringWidth * 0.52)); ctx.strokePath()
        ctx.setStrokeColor(color(RGB(0x5A3E14), 0.65)); ctx.addPath(circle(lensCenter, lensRadius + ringWidth - 2)); ctx.strokePath()
        ctx.restoreGState()
    }
}

// MARK: Rendering

func render(_ variant: Variant) -> CGImage {
    let alpha: CGImageAlphaInfo = variant == .standard ? .noneSkipLast : .premultipliedLast
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: alpha.rawValue)!
    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high
    // Flip so y grows downwards, like the coordinates above.
    ctx.translateBy(x: 0, y: S)
    ctx.scaleBy(x: 1, y: -1)

    let p = Painter(ctx, variant)
    switch variant {
    case .standard:
        p.scene(sky: true)
        p.handle()
        p.lens(skyInside: true)
    case .dark, .tinted:
        // Only the magnifier and the view through it: the system draws the backdrop.
        p.handle()
        p.lens(skyInside: true)
    }
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("Could not write \(url.path)") }
}

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Alibi/Resources/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

for variant in Variant.allCases {
    let url = outDir.appendingPathComponent("\(variant.rawValue).png")
    writePNG(render(variant), to: url)
    print("wrote \(url.path)")
}

let contents = """
{
  "images" : [
    {
      "filename" : "AppIcon.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "appearances" : [
        {
          "appearance" : "luminosity",
          "value" : "dark"
        }
      ],
      "filename" : "AppIcon-Dark.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "appearances" : [
        {
          "appearance" : "luminosity",
          "value" : "tinted"
        }
      ],
      "filename" : "AppIcon-Tinted.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

"""
try contents.write(to: outDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("wrote \(outDir.appendingPathComponent("Contents.json").path)")
