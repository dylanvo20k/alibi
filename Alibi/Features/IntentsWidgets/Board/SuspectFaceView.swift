// Features/IntentsWidgets/Board/SuspectFaceView.swift
// A suspect's face drawn in code, no image assets: the peg-doll head from the diorama seen
// straight on, in a round frame whose ring shows how the questioning stands.
import SwiftUI

enum BoardColors {
    static let night = Color(red: 0.039, green: 0.051, blue: 0.122)
    static let panel = Color(red: 0.071, green: 0.098, blue: 0.20)
    static let card = Color(red: 0.106, green: 0.137, blue: 0.251)
    static let lamp = Color(red: 0.95, green: 0.70, blue: 0.37)
    static let alarm = Color(red: 1.0, green: 0.45, blue: 0.40)
    static let paper = Color(red: 0.937, green: 0.902, blue: 0.824)
    static let faint = Color(red: 0.70, green: 0.74, blue: 0.86)

    static func hex(_ value: UInt32) -> Color {
        let c = FaceStyle.components(value)
        return Color(red: c.red, green: c.green, blue: c.blue)
    }

    static func ring(for standing: CaseBoardSnapshot.Standing) -> Color {
        switch standing {
        case .unquestioned: faint.opacity(0.35)
        case .questioned: lamp
        case .storyBroken: alarm
        }
    }
}

struct SuspectFaceView: View {
    var style: FaceStyle
    var standing: CaseBoardSnapshot.Standing = .questioned

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let origin = CGPoint(x: (size.width - s) / 2, y: (size.height - s) / 2)
            func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
                CGRect(x: origin.x + x * s, y: origin.y + y * s, width: w * s, height: h * s)
            }
            func circle(_ cx: Double, _ cy: Double, _ r: Double) -> Path {
                Path(ellipseIn: rect(cx - r, cy - r, r * 2, r * 2))
            }
            let frame = circle(0.5, 0.5, 0.5)
            context.fill(frame, with: .color(BoardColors.card))

            var inner = context
            inner.clip(to: frame)
            let skin = BoardColors.hex(style.skin)
            let coat = BoardColors.hex(style.coat)

            // Shoulders and collar.
            inner.fill(Path(ellipseIn: rect(0.12, 0.74, 0.76, 0.56)), with: .color(coat))
            switch style.accessory {
            case .bowTie:
                inner.fill(triangle(rect(0.40, 0.74, 0.20, 0.16), pointingDown: true), with: .color(BoardColors.paper))
                var bow = Path()
                bow.addPath(triangle(rect(0.42, 0.76, 0.08, 0.07), pointingRight: true))
                bow.addPath(triangle(rect(0.50, 0.76, 0.08, 0.07), pointingRight: false))
                inner.fill(bow, with: .color(BoardColors.night))
            case .glasses:
                inner.fill(triangle(rect(0.42, 0.74, 0.16, 0.12), pointingDown: true), with: .color(BoardColors.paper))
            case .keys:
                inner.stroke(circle(0.70, 0.88, 0.045), with: .color(BoardColors.lamp), lineWidth: max(1, s * 0.022))
            case .none:
                break
            }
            // Neck and head.
            inner.fill(Path(rect(0.44, 0.62, 0.12, 0.14)), with: .color(skin))
            inner.fill(circle(0.5, 0.47, 0.22), with: .color(skin))

            // Hair or hat.
            switch style.hair {
            case .silverBun:
                let silver = Color(red: 0.80, green: 0.82, blue: 0.87)
                inner.fill(circle(0.5, 0.21, 0.085), with: .color(silver))
                inner.fill(cap(rect(0.27, 0.24, 0.46, 0.30)), with: .color(silver))
            case .flatCap:
                let cloth = Color(red: 0.29, green: 0.18, blue: 0.13)
                inner.fill(cap(rect(0.27, 0.23, 0.46, 0.26)), with: .color(cloth))
                inner.fill(Path(roundedRect: rect(0.26, 0.34, 0.56, 0.06), cornerRadius: s * 0.03), with: .color(cloth))
            case .slick:
                let ink = Color(red: 0.09, green: 0.09, blue: 0.12)
                inner.fill(cap(rect(0.28, 0.25, 0.44, 0.24)), with: .color(ink))
                var parting = Path()
                parting.move(to: CGPoint(x: origin.x + 0.40 * s, y: origin.y + 0.27 * s))
                parting.addLine(to: CGPoint(x: origin.x + 0.37 * s, y: origin.y + 0.37 * s))
                inner.stroke(parting, with: .color(.white.opacity(0.25)), lineWidth: max(0.5, s * 0.012))
            case .short:
                inner.fill(cap(rect(0.28, 0.25, 0.44, 0.22)), with: .color(Color(red: 0.25, green: 0.17, blue: 0.11)))
            }

            // Eyes, and the curator's spectacles.
            let eye = Color(red: 0.08, green: 0.07, blue: 0.10)
            inner.fill(circle(0.42, 0.49, 0.022), with: .color(eye))
            inner.fill(circle(0.58, 0.49, 0.022), with: .color(eye))
            if style.accessory == .glasses {
                let wire = Color(red: 0.83, green: 0.65, blue: 0.29)
                let width = max(0.8, s * 0.016)
                inner.stroke(circle(0.42, 0.49, 0.055), with: .color(wire), lineWidth: width)
                inner.stroke(circle(0.58, 0.49, 0.055), with: .color(wire), lineWidth: width)
                var bridge = Path()
                bridge.move(to: CGPoint(x: origin.x + 0.475 * s, y: origin.y + 0.49 * s))
                bridge.addLine(to: CGPoint(x: origin.x + 0.525 * s, y: origin.y + 0.49 * s))
                inner.stroke(bridge, with: .color(wire), lineWidth: width)
            }
            // A small mouth: flat while the story holds, a worried line once it breaks.
            var mouth = Path()
            let y = origin.y + 0.59 * s
            mouth.move(to: CGPoint(x: origin.x + 0.45 * s, y: y))
            if standing == .storyBroken {
                mouth.addQuadCurve(to: CGPoint(x: origin.x + 0.55 * s, y: y),
                                   control: CGPoint(x: origin.x + 0.5 * s, y: y - 0.03 * s))
            } else {
                mouth.addLine(to: CGPoint(x: origin.x + 0.55 * s, y: y))
            }
            inner.stroke(mouth, with: .color(eye.opacity(0.8)), lineWidth: max(0.8, s * 0.016))

            // The status ring.
            let ringWidth = max(1.5, s * 0.05)
            context.stroke(circle(0.5, 0.5, 0.5 - 0.025), with: .color(BoardColors.ring(for: standing)),
                           lineWidth: ringWidth)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// The top half of a rounded head shape, for hair and hats.
    private func cap(_ r: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: r.maxY))
        path.addCurve(to: CGPoint(x: r.maxX, y: r.maxY),
                      control1: CGPoint(x: r.minX, y: r.minY - r.height * 0.25),
                      control2: CGPoint(x: r.maxX, y: r.minY - r.height * 0.25))
        path.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY), control: CGPoint(x: r.midX, y: r.maxY - r.height * 0.45))
        path.closeSubpath()
        return path
    }

    private func triangle(_ r: CGRect, pointingDown: Bool) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        path.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        path.closeSubpath()
        return path
    }

    private func triangle(_ r: CGRect, pointingRight: Bool) -> Path {
        var path = Path()
        if pointingRight {
            path.move(to: CGPoint(x: r.minX, y: r.minY))
            path.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        } else {
            path.move(to: CGPoint(x: r.maxX, y: r.minY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            path.addLine(to: CGPoint(x: r.minX, y: r.midY))
        }
        path.closeSubpath()
        return path
    }
}
