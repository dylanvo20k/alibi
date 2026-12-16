import FoundationModels
import SwiftUI

/// Shown instead of the game in Release builds when the on-device model is unavailable (product decision
/// D1: Release builds require Apple Intelligence). Explains the exact reason and the fix, offers Settings
/// where that helps, and calls `onAvailable` by itself as soon as the model is ready (or the reason changes,
/// so the copy always matches the device).
/// This is the one UI file allowed to import FoundationModels (README-agents rule 7).
struct RequiresIntelligenceView: View {
    var reason: ScriptedReason
    var onAvailable: @MainActor () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var didSignal = false

    init(reason: ScriptedReason, onAvailable: @escaping @MainActor () -> Void) {
        self.reason = reason
        self.onAvailable = onAvailable
    }

    private var copy: IntelligenceGateCopy { IntelligenceGateCopy(reason: reason) }

    var body: some View {
        // Reading `availability` in `body` subscribes to changes: the model is Observable.
        let isAvailable = SystemLanguageModel.default.isAvailable
        ScrollView {
            Group {
                if verticalSizeClass == .compact {
                    // Landscape on an iPhone: the picture and the explanation on the left, the fix on the right,
                    // so the action is visible without scrolling.
                    HStack(alignment: .top, spacing: 40) {
                        VStack(alignment: .leading, spacing: 20) {
                            vignette(height: 130)
                            title
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .leading, spacing: 20) {
                            explanation
                            actions
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: 960)
                } else {
                    VStack(alignment: .leading, spacing: 24) {
                        vignette(height: typeSize.isAccessibilitySize ? 120 : 190)
                        header
                        actions
                    }
                    .frame(maxWidth: 560)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.night.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        .task { await watch(isAvailable) }
        .onChange(of: isAvailable) { _, _ in signalIfReady() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { signalIfReady() }
        }
    }

    private func vignette(height: CGFloat) -> some View {
        IntelligenceVignette(waiting: reason == .modelDownloading)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            title
            explanation
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 12) {
            FileLabel(copy.label)
            Text(copy.headline)
                .caseTitleStyle(.largeTitle)
                .foregroundStyle(Color(palette: .paper))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var explanation: some View {
        Text(copy.explanation)
            .font(.body)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var actions: some View {
        if !copy.steps.isEmpty { steps }
        if reason == .modelDownloading { waiting }
        if copy.offersSettings {
            Button(action: openSettings) {
                Text("Open Settings")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .foregroundStyle(Theme.onAccent)
            .accessibilityHint("Opens the Settings app. Alibi continues by itself when you come back.")
        }
        Label(copy.footnote, systemImage: "lock")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(copy.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(index + 1)")
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(minWidth: 24, minHeight: 24)
                        .background(Theme.accent, in: Circle())
                        .accessibilityHidden(true)
                    Text(step)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Step \(index + 1): \(step)")
            }
        }
        .cardStyle()
    }

    private var waiting: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            ProgressView()
                .tint(Theme.accent)
            Text("Alibi opens by itself the moment the model is ready. Wi-Fi and a charger speed things up.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cardStyle()
        .accessibilityElement(children: .combine)
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    /// True when the model is ready (available and speaks the current language), or when the reason has
    /// changed, for example from "Apple Intelligence off" to "downloading" once the player turns it on.
    /// Either way the app re-evaluates, and shows the game or the gate with the new reason.
    private var shouldReevaluate: Bool {
        switch ModelAvailability.currentMode(forceScripted: false) {
        case .live: true
        case .scripted(let now): now != reason
        }
    }

    private func signalIfReady() {
        guard !didSignal, shouldReevaluate else { return }
        didSignal = true
        onAvailable()
    }

    /// Checks now, then every few seconds as a backstop: availability is observable, but a download that
    /// finishes while the app is suspended, or a language change, may not post a change to this view.
    private func watch(_: Bool) async {
        signalIfReady()
        while !didSignal, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(4))
            signalIfReady()
        }
    }
}

/// The gate's words for each reason. Kept apart from the view so tests can check every reason has copy.
struct IntelligenceGateCopy: Equatable {
    var label: String
    var headline: String
    var explanation: String
    var steps: [String]
    var offersSettings: Bool
    var footnote: String

    init(reason: ScriptedReason) {
        footnote = "Suspects are played on this iPhone. Nothing you type is sent anywhere."
        switch reason {
        case .deviceNotEligible:
            label = "Apple Intelligence required"
            headline = "This iPhone can't run Alibi"
            explanation = "Every suspect in Alibi is performed live by Apple Intelligence, privately on the iPhone itself, "
                + "and this iPhone doesn't support it. Alibi needs iPhone 15 Pro or a later model with Apple Intelligence."
            steps = []
            offersSettings = false
        case .intelligenceOff:
            label = "Apple Intelligence is off"
            headline = "Turn on Apple Intelligence"
            explanation = "Every suspect in Alibi is performed live by Apple Intelligence, running privately on this iPhone. "
                + "It's switched off at the moment."
            steps = [
                "Open Settings and go back to the main list.",
                "Tap Apple Intelligence & Siri.",
                "Turn on Apple Intelligence, then return here. Alibi continues by itself.",
            ]
            offersSettings = true
        case .modelDownloading:
            label = "Downloading"
            headline = "The suspects are on their way"
            explanation = "Apple Intelligence is on, and the on-device model it uses is still downloading. "
                + "On a new iPhone, or just after turning it on, this can take a while."
            steps = []
            offersSettings = false
        case .unsupportedLanguage:
            label = "Language"
            headline = "Switch to a supported language"
            explanation = "Alibi is written in English, and Apple Intelligence doesn't support this iPhone's current language "
                + "and region for Alibi yet."
            steps = [
                "Open Settings and go back to the main list.",
                "Tap General, then Language & Region.",
                "Choose English as the iPhone language, then return here.",
            ]
            offersSettings = true
        case .forced:
            label = "Apple Intelligence required"
            headline = "Alibi needs Apple Intelligence"
            explanation = "Every suspect in Alibi is performed live by Apple Intelligence, running privately on this iPhone."
            steps = []
            offersSettings = false
        }
    }
}

/// A tiny diorama drawn in code: an observatory on a plywood plinth under the night sky. While the model
/// downloads, the dome's slit glows and dims like a lamp being lit. Holds still with Reduce Motion.
private struct IntelligenceVignette: View {
    var waiting: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            Canvas { gc, size in draw(&gc, size: size, time: t) }
        }
    }

    private func draw(_ gc: inout GraphicsContext, size: CGSize, time: Double) {
        let w = size.width, h = size.height
        let unit = min(w / 2.2, h)  // the scene is drawn in a box `unit` tall, centred
        let cx = w / 2
        let baseY = h * 0.80

        // Sky glow behind the scene.
        gc.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [Color(palette: .slate).opacity(0.55), Color(palette: .night).opacity(0)]),
            center: CGPoint(x: cx, y: h * 0.45), startRadius: 0, endRadius: min(unit * 0.95, h * 0.5)))

        // Stars: fixed positions, slow twinkle.
        let stars: [(Double, Double, Double)] = [
            (-0.78, 0.16, 1.6), (-0.55, 0.06, 1.1), (-0.30, 0.22, 1.3), (0.34, 0.08, 1.2), (0.58, 0.20, 1.6),
            (0.80, 0.10, 1.0), (-0.88, 0.40, 1.0), (0.90, 0.36, 1.2), (0.12, 0.03, 0.9), (-0.10, 0.12, 1.0),
        ]
        for (i, star) in stars.enumerated() {
            let twinkle = 0.55 + 0.45 * sin(time * 1.3 + Double(i) * 1.7)
            let r = star.2 * unit / 110
            let p = CGPoint(x: cx + star.0 * unit, y: h * star.1 + 4)
            gc.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                    with: .color(Color(palette: .paper).opacity(0.35 + 0.5 * twinkle)))
        }

        // Moon, upper right.
        let moonR = unit * 0.09
        let moon = CGPoint(x: cx + unit * 0.66, y: h * 0.24)
        gc.fill(Path(ellipseIn: CGRect(x: moon.x - moonR * 2.4, y: moon.y - moonR * 2.4, width: moonR * 4.8, height: moonR * 4.8)),
                with: .radialGradient(Gradient(colors: [Color(palette: .moon).opacity(0.25), .clear]),
                                      center: moon, startRadius: 0, endRadius: moonR * 2.4))
        gc.fill(Path(ellipseIn: CGRect(x: moon.x - moonR, y: moon.y - moonR, width: moonR * 2, height: moonR * 2)),
                with: .color(Color(palette: .moon)))

        // Plinth: a shallow box seen slightly from above. Top face slate, front edge cut plywood.
        let plinthW = unit * 1.5, topDepth = unit * 0.10, edge = unit * 0.07
        let left = cx - plinthW / 2, right = cx + plinthW / 2
        var top = Path()
        top.move(to: CGPoint(x: left + topDepth, y: baseY - topDepth))
        top.addLine(to: CGPoint(x: right - topDepth, y: baseY - topDepth))
        top.addLine(to: CGPoint(x: right, y: baseY))
        top.addLine(to: CGPoint(x: left, y: baseY))
        top.closeSubpath()
        gc.fill(top, with: .color(Color(palette: .slateDeep)))
        let front = Path(CGRect(x: left, y: baseY, width: plinthW, height: edge))
        gc.fill(front, with: .linearGradient(
            Gradient(colors: [Color(palette: .plywood), Color(palette: .plywood).opacity(0.75)]),
            startPoint: CGPoint(x: 0, y: baseY), endPoint: CGPoint(x: 0, y: baseY + edge)))
        // Plywood plies.
        for k in 1...2 {
            let y = baseY + edge * Double(k) / 3
            var ply = Path(); ply.move(to: CGPoint(x: left, y: y)); ply.addLine(to: CGPoint(x: right, y: y))
            gc.stroke(ply, with: .color(Color(palette: .walnut).opacity(0.35)), lineWidth: max(0.5, unit / 220))
        }

        // Observatory: a drum with a dome, centred on the plinth.
        let drumW = unit * 0.56, drumH = unit * 0.26
        let groundY = baseY - topDepth * 0.5
        let drum = CGRect(x: cx - drumW / 2, y: groundY - drumH, width: drumW, height: drumH)
        gc.fill(Path(drum), with: .linearGradient(
            Gradient(colors: [Color(palette: .slateLight), Color(palette: .slate)]),
            startPoint: CGPoint(x: drum.minX, y: 0), endPoint: CGPoint(x: drum.maxX, y: 0)))
        // Door, lit.
        let door = CGRect(x: cx - unit * 0.045, y: groundY - unit * 0.14, width: unit * 0.09, height: unit * 0.14)
        gc.fill(Path(roundedRect: door, cornerSize: CGSize(width: unit * 0.045, height: unit * 0.045)),
                with: .color(Color(palette: .lampWarm).opacity(0.85)))
        // Dome.
        let domeR = drumW / 2 * 1.04
        var dome = Path()
        dome.addArc(center: CGPoint(x: cx, y: drum.minY), radius: domeR,
                    startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        dome.closeSubpath()
        gc.fill(dome, with: .linearGradient(
            Gradient(colors: [Color(palette: .moon).opacity(0.9), Color(palette: .slateLight)]),
            startPoint: CGPoint(x: cx + domeR, y: drum.minY - domeR), endPoint: CGPoint(x: cx - domeR, y: drum.minY)))
        // The slit: glows while the suspects are on their way, a steady low light otherwise.
        let pulse = waiting ? 0.45 + 0.55 * (0.5 + 0.5 * sin(time * 2.2)) : 0.8
        let slit = CGRect(x: cx - unit * 0.035, y: drum.minY - domeR * 0.96, width: unit * 0.07, height: domeR * 0.96)
        gc.fill(Path(roundedRect: slit, cornerSize: CGSize(width: unit * 0.02, height: unit * 0.02)),
                with: .color(Color(palette: .lampWarm).opacity(pulse)))
        // Brass telescope poking out of the slit.
        var scope = Path()
        scope.move(to: CGPoint(x: cx, y: drum.minY - domeR * 0.55))
        scope.addLine(to: CGPoint(x: cx + unit * 0.15, y: drum.minY - domeR * 1.12))
        gc.stroke(scope, with: .color(Color(palette: .brass)), style: StrokeStyle(lineWidth: unit * 0.032, lineCap: .round))
        // Rim between dome and drum.
        let rim = CGRect(x: cx - domeR - unit * 0.01, y: drum.minY - unit * 0.012, width: (domeR + unit * 0.01) * 2, height: unit * 0.024)
        gc.fill(Path(roundedRect: rim, cornerSize: CGSize(width: unit * 0.01, height: unit * 0.01)),
                with: .color(Color(palette: .brass)))

        // Lamp light pooling on the plinth in front of the door.
        let pool = CGRect(x: cx - unit * 0.22, y: groundY - unit * 0.02, width: unit * 0.44, height: unit * 0.06)
        gc.fill(Path(ellipseIn: pool), with: .radialGradient(
            Gradient(colors: [Color(palette: .lampWarm).opacity(0.35), .clear]),
            center: CGPoint(x: pool.midX, y: pool.midY), startRadius: 0, endRadius: pool.width / 2))
    }
}

private extension Color {
    /// The scene's palette (Scene/Kit/Palette.swift), so the vignette matches the diorama exactly.
    init(palette color: PaletteColor) {
        let c = Palette.rgb(color)
        self.init(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }
}
