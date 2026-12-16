import SwiftUI

/// Photo mode switch. On by default; `-AlibiFeaturephotomode NO` hides the entry points.
/// Debug launch arguments for repeatable screenshots:
/// - `-AlibiPhotoMode YES` opens photo mode on launch.
/// - `-AlibiPhotoPreset gala|blackout|dawn` picks the starting preset.
/// - `-AlibiPhotoAutoShutter YES` takes a picture shortly after the viewfinder is ready.
enum PhotoModeFeature {
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "AlibiFeaturephotomode") == nil
            || UserDefaults.standard.bool(forKey: "AlibiFeaturephotomode")
    }

    static var opensOnLaunch: Bool {
        #if DEBUG
        isEnabled && UserDefaults.standard.bool(forKey: "AlibiPhotoMode")
        #else
        false
        #endif
    }

    static var startingPreset: PhotoLightingPreset {
        #if DEBUG
        UserDefaults.standard.string(forKey: "AlibiPhotoPreset").flatMap(PhotoLightingPreset.init(rawValue:)) ?? .gala
        #else
        .gala
        #endif
    }

    static var autoShutter: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "AlibiPhotoAutoShutter")
        #else
        false
        #endif
    }
}

/// A suspect as photo mode shows it: id, display name, initial pose.
struct PhotoSubject: Identifiable, Hashable {
    var id: SuspectID
    var name: String
    var pose: PhotoPose
}

/// The full-screen photo mode: a free camera over a private copy of the diorama, three lighting presets,
/// posable figures, a tilt-shift focus band and a shutter that develops a polaroid card to share.
struct PhotoModeView: View {
    let blueprint: SceneBlueprint
    let caseTitle: String?
    let subjects: [PhotoSubject]
    var onClose: () -> Void

    @State private var setup: PhotoSetup
    @State private var focus = FocusBand()
    @State private var handle = PhotoStageHandle()
    @State private var control: Dial = .lens
    @State private var panning = false
    @State private var dragStart: PhotoCamera?
    @State private var pinchStart: PhotoCamera?
    @State private var capturing = false
    @State private var flash = false
    @State private var print: PolaroidPrint?
    @State private var viewSize: CGSize = .zero
    /// Global frames of the chrome, so the print's square sits in the part of the view left uncovered.
    @State private var topBarFrame: CGRect = .zero
    @State private var controlsFrame: CGRect = .zero
    @State private var printFrame: CGRect = .zero
    @State private var home: PhotoCamera
    /// Set once the opening shot has been moved into the print's square.
    @State private var framed = false
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Dial: String, CaseIterable, Identifiable {
        case lens, focus, blur
        var id: String { rawValue }
        var title: String {
            switch self {
            case .lens: "Lens"
            case .focus: "Focus"
            case .blur: "Blur"
            }
        }
    }

    init(blueprint: SceneBlueprint, startShot: CameraShot, caseTitle: String?, subjects: [PhotoSubject],
         onClose: @escaping () -> Void) {
        self.blueprint = blueprint
        self.caseTitle = caseTitle
        self.subjects = subjects
        self.onClose = onClose
        let camera = PhotoCamera(shot: startShot)
        _home = State(initialValue: camera)
        var poses: [SuspectID: PhotoPose] = [:]
        for s in subjects { poses[s.id] = s.pose }
        _setup = State(initialValue: PhotoSetup(camera: camera, preset: PhotoModeFeature.startingPreset, poses: poses))
    }

    var body: some View {
        ZStack {
            viewfinder
                .ignoresSafeArea()
            if isWide {
                HStack(alignment: .bottom, spacing: 0) {
                    VStack { topBar; Spacer(minLength: 0) }
                    controls
                        .frame(width: 360)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { controlsFrame = $0 }
                }
            } else {
                VStack(spacing: 0) {
                    topBar
                    Spacer(minLength: 0)
                    controls
                        .frame(maxWidth: 560)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { controlsFrame = $0 }
                }
            }
            if flash {
                Color.white.ignoresSafeArea().allowsHitTesting(false)
            }
            if let print {
                PolaroidDevelopView(print: print, reduceMotion: reduceMotion) {
                    withAnimation(.snappy) { self.print = nil }
                }
                .transition(.opacity)
            }
        }
        .background(Theme.night)
        .preferredColorScheme(.dark)
        .task(id: handle.isReady) {
            guard handle.isReady, PhotoModeFeature.autoShutter else { return }
            try? await Task.sleep(for: .seconds(3))
            await takePicture()
        }
    }

    // MARK: Viewfinder

    private var isWide: Bool { viewSize.width > viewSize.height * 1.1 }

    private var viewfinder: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let frame = Self.squareFrame(in: Self.openRegion(size: size, origin: proxy.frame(in: .global).origin,
                                                             topBar: topBarFrame, controls: controlsFrame,
                                                             wide: isWide))
            ZStack {
                LinearGradient(colors: [PhotoStageCoordinator.color(setup.preset.levels.skyTop),
                                        PhotoStageCoordinator.color(setup.preset.levels.skyBottom)],
                               startPoint: .top, endPoint: .bottom)
                PhotoStageView(blueprint: blueprint, setup: setup, handle: handle)
                focusBlur(frame: frame)
                ViewfinderGuides(frame: frame, focus: focus, size: size)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(drag(viewHeight: Float(size.height)))
            .simultaneousGesture(pinch)
            .onTapGesture(count: 2) { withAnimation(.snappy) { setup.camera = home } }
            .onAppear { viewSize = size; printFrame = frame }
            .onChange(of: size) { _, new in viewSize = new }
            .onChange(of: frame) { _, new in
                printFrame = new
                frameOpeningShot(square: new, size: size)
            }
        }
    }

    /// The opening shot was framed for the whole screen; once the chrome has been measured, move it into the
    /// print's square. Only while the player has not moved the camera.
    private func frameOpeningShot(square: CGRect, size: CGSize) {
        guard !framed, topBarFrame.height > 0, controlsFrame.height > 0, setup.camera == home else { return }
        framed = true
        let camera = home.reframed(viewWidth: Float(size.width), viewHeight: Float(size.height),
                                   squareMidX: Float(square.midX), squareMidY: Float(square.midY),
                                   squareSide: Float(square.width), bounds: blueprint.layout.bounds)
        home = camera
        setup.camera = camera
    }

    /// The part of the viewfinder (in its own coordinates) not covered by the top bar or the controls.
    static func openRegion(size: CGSize, origin: CGPoint, topBar: CGRect, controls: CGRect, wide: Bool) -> CGRect {
        let full = CGRect(origin: .zero, size: size)
        guard topBar.height > 0, controls.height > 0 else { return full.insetBy(dx: 8, dy: 60) }
        let top = topBar.maxY - origin.y + 8
        let region: CGRect
        if wide {
            region = CGRect(x: 8, y: top, width: controls.minX - origin.x - 16, height: size.height - top - 8)
        } else {
            region = CGRect(x: 8, y: top, width: size.width - 16, height: controls.minY - origin.y - 8 - top)
        }
        return region.width > 40 && region.height > 40 ? region : full
    }

    /// The square the print will show: the largest square centred in the open region.
    static func squareFrame(in region: CGRect) -> CGRect {
        let crop = PolaroidLayout.squareCrop(x: Float(region.minX), y: Float(region.minY),
                                             width: Float(region.width), height: Float(region.height))
        return CGRect(x: CGFloat(crop.x), y: CGFloat(crop.y), width: CGFloat(crop.side), height: CGFloat(crop.side))
    }

    /// Live preview of the focus band: a blurring material over the frame, masked to the out-of-focus parts.
    @ViewBuilder private func focusBlur(frame: CGRect) -> some View {
        if !focus.isOff {
            let stops = focus.maskStops(samples: 13).map {
                Gradient.Stop(color: .black.opacity(Double($0.opacity)), location: CGFloat($0.location))
            }
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom))
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
                .allowsHitTesting(false)
        }
    }

    private func drag(viewHeight: Float) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let start = dragStart ?? setup.camera
                if dragStart == nil { dragStart = start }
                var camera = start
                let dx = Float(value.translation.width), dy = Float(value.translation.height)
                if panning {
                    camera.pan(dx: dx, dy: dy, viewHeight: viewHeight, bounds: blueprint.layout.bounds)
                } else {
                    camera.orbit(dx: dx, dy: dy)
                }
                setup.camera = camera
            }
            .onEnded { _ in dragStart = nil }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? setup.camera
                if pinchStart == nil { pinchStart = start }
                var camera = setup.camera
                camera.distance = start.distance
                camera.dolly(scale: Float(value.magnification))
                setup.camera = camera
            }
            .onEnded { _ in pinchStart = nil }
    }

    // MARK: Chrome

    private var topBar: some View {
        HStack {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Close Photo Mode")
            Spacer()
            FileLabel("Photo Mode")
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Theme.panel.opacity(0.7), in: Capsule())
            Spacer()
            Button {
                withAnimation(.snappy) { setup.camera = home }
            } label: {
                Image(systemName: "scope")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Reset Camera")
        }
        .padding(.horizontal)
        .padding(.top, 4)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { topBarFrame = $0 }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            presetRow
            poseRow
            dial
            shutterRow
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Theme.panel.opacity(0.88), in: RoundedRectangle(cornerRadius: 26))
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }

    private var presetRow: some View {
        HStack(spacing: 8) {
            ForEach(PhotoLightingPreset.allCases) { preset in
                let selected = setup.preset == preset
                Button {
                    withAnimation(.snappy) { setup.preset = preset }
                } label: {
                    Label(preset.title, systemImage: preset.systemImage)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(selected ? Theme.onAccent : .primary)
                        .background(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.raised), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var poseRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(subjects) { subject in
                    let pose = setup.poses[subject.id] ?? PhotoPose()
                    Button {
                        setup.poses[subject.id] = pose.next
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: pose.systemImage)
                                .foregroundStyle(Theme.accent)
                                .contentTransition(.symbolEffect(.replace))
                            VStack(alignment: .leading, spacing: 0) {
                                Text(subject.name).font(.caption.weight(.semibold))
                                Text(pose.title).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(subject.name), \(pose.title)")
                    .accessibilityHint("Changes the pose")
                }
            }
        }
    }

    private var dial: some View {
        VStack(spacing: 6) {
            Picker("Adjust", selection: $control) {
                ForEach(Dial.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            HStack(spacing: 10) {
                switch control {
                case .lens:
                    Slider(value: Binding(get: { Double(setup.camera.focalLength) },
                                          set: { setup.camera.setFocalLength(Float($0)) }),
                           in: Double(PhotoCamera.focalRange.lowerBound)...Double(PhotoCamera.focalRange.upperBound))
                    Text("\(Int(setup.camera.focalLength.rounded())) mm")
                case .focus:
                    Slider(value: Binding(get: { Double(focus.center) }, set: { focus.moveCenter(to: Float($0)) }),
                           in: 0.05...0.95)
                    Text(focus.center < 0.4 ? "Far" : focus.center > 0.65 ? "Near" : "Middle")
                case .blur:
                    Slider(value: Binding(get: { Double(focus.strength) }, set: { focus.strength = Float($0) }),
                           in: 0...1)
                    Text(focus.isOff ? "Off" : "\(Int((focus.strength * 100).rounded()))%")
                }
            }
            .font(.caption.monospacedDigit())
            .frame(minHeight: 30)
        }
    }

    private var shutterRow: some View {
        HStack {
            Picker("Drag", selection: $panning) {
                Image(systemName: "rotate.3d").tag(false).accessibilityLabel("Orbit")
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").tag(true).accessibilityLabel("Move")
            }
            .pickerStyle(.segmented)
            .frame(width: 110)
            Spacer()
            Button {
                Task { await takePicture() }
            } label: {
                ZStack {
                    Circle().strokeBorder(Theme.accent, lineWidth: 4).frame(width: 68, height: 68)
                    Circle().fill(capturing ? Theme.raised : Theme.accent).frame(width: 54, height: 54)
                    if capturing { ProgressView().tint(Theme.onAccent) }
                }
            }
            .buttonStyle(.plain)
            .disabled(capturing || !handle.isReady)
            .accessibilityLabel("Take Photo")
            Spacer()
            Color.clear.frame(width: 110, height: 1)
        }
    }

    // MARK: Taking the picture

    private func takePicture() async {
        guard !capturing, viewSize.width > 1, viewSize.height > 1 else { return }
        capturing = true
        defer { capturing = false }
        if !reduceMotion {
            flash = true
            withAnimation(.easeOut(duration: 0.35)) { flash = false }
        }
        // Render at screen resolution, capped so the print stays a sensible size.
        let scale = min(displayScale, 2048 / max(viewSize.width, viewSize.height))
        let width = Int((viewSize.width * scale).rounded()), height = Int((viewSize.height * scale).rounded())
        guard let frame = await handle.capture(width: width, height: height) else { return }
        let names = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0.name) })
        let caption = PolaroidCaption.make(caseTitle: caseTitle, preset: setup.preset, poses: setup.poses,
                                           names: names, date: Date())
        let crop = CGRect(x: printFrame.minX * scale, y: printFrame.minY * scale,
                          width: printFrame.width * scale, height: printFrame.height * scale).integral
        guard let developed = PhotoDarkroom.develop(frame, crop: crop, focus: focus, pointScale: Float(scale))
        else { return }
        let card = PolaroidCard(photo: developed, caption: caption)
        let rendered = PhotoDarkroom.renderCard(card)
        withAnimation(.snappy) {
            print = PolaroidPrint(photo: developed, caption: caption, card: rendered)
        }
    }
}

/// Rule-of-thirds grid inside the print's square, the dimmed margins outside it and the focus band marks.
private struct ViewfinderGuides: View {
    var frame: CGRect
    var focus: FocusBand
    var size: CGSize

    var body: some View {
        Canvas { context, canvasSize in
            var outside = Path(CGRect(origin: .zero, size: canvasSize))
            outside.addRect(frame)
            context.fill(outside, with: .color(.black.opacity(0.45)), style: FillStyle(eoFill: true))
            var grid = Path()
            for i in 1...2 {
                let x = frame.minX + frame.width * CGFloat(i) / 3
                let y = frame.minY + frame.height * CGFloat(i) / 3
                grid.move(to: CGPoint(x: x, y: frame.minY)); grid.addLine(to: CGPoint(x: x, y: frame.maxY))
                grid.move(to: CGPoint(x: frame.minX, y: y)); grid.addLine(to: CGPoint(x: frame.maxX, y: y))
            }
            context.stroke(grid, with: .color(.white.opacity(0.22)), lineWidth: 0.5)
            context.stroke(Path(frame), with: .color(.white.opacity(0.6)), lineWidth: 1)
            if !focus.isOff {
                let half = CGFloat(focus.width / 2)
                for edge in [CGFloat(focus.center) - half, CGFloat(focus.center) + half] {
                    let y = frame.minY + frame.height * min(max(edge, 0), 1)
                    var tick = Path()
                    tick.move(to: CGPoint(x: frame.minX, y: y)); tick.addLine(to: CGPoint(x: frame.minX + 18, y: y))
                    tick.move(to: CGPoint(x: frame.maxX - 18, y: y)); tick.addLine(to: CGPoint(x: frame.maxX, y: y))
                    context.stroke(tick, with: .color(Theme.accent), lineWidth: 2)
                }
            }
        }
    }
}
