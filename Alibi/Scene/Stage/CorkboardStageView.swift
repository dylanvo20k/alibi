// Scene/Stage/CorkboardStageView.swift
import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// The deduction corkboard in 3D: a cork wall in a walnut frame, paper cards with pushpins, and red string
/// between them. It draws a `CorkboardSnapshot` and sends back touches already resolved to board space.
struct CorkboardStageView: View {
    let snapshot: CorkboardSnapshot
    var reduceMotion = false
    let onGesture: @MainActor (CorkboardGesture) -> Void

    @State private var holder = CorkboardStage()
    @State private var dragging = false

    var body: some View {
        GeometryReader { geometry in
            let size = SIMD2<Float>(Float(geometry.size.width), Float(geometry.size.height))
            let holder = holder
            let snapshot = snapshot
            let reduceMotion = reduceMotion
            RealityView { content in
                content.camera = .virtual
                content.renderingEffects.antialiasing = .multisample4X
                content.add(holder.root)
                holder.frameSubscription?.cancel()
                holder.frameSubscription = content.subscribe(to: SceneEvents.Update.self, on: nil,
                                                             componentType: nil) { [weak holder] event in
                    MainActor.assumeIsolated { holder?.tick(dt: Float(event.deltaTime)) }
                }
            } update: { _ in
                holder.apply(snapshot, viewSize: size, reduceMotion: reduceMotion)
            } placeholder: {
                StageMaterials.swiftUIColor(.night)
            }
            .realityViewCameraControls(.none)
            .gesture(SpatialTapGesture().onEnded { value in
                guard let point = holder.boardPoint(value.location, viewSize: size) else { return }
                onGesture(.tap(point))
            })
            .simultaneousGesture(DragGesture(minimumDistance: 6).onChanged { value in
                if !dragging {
                    dragging = true
                    if let start = holder.boardPoint(value.startLocation, viewSize: size) { onGesture(.dragBegan(start)) }
                }
                if let point = holder.boardPoint(value.location, viewSize: size) { onGesture(.dragMoved(point)) }
            }.onEnded { _ in
                dragging = false
                onGesture(.dragEnded)
            })
        }
        .background(StageMaterials.swiftUIColor(.night))
    }
}

/// Owns the board's entities. Cards glide to their targets each frame; strings follow the cards.
@MainActor @Observable final class CorkboardStage {
    @ObservationIgnored let root = Entity()
    @ObservationIgnored var frameSubscription: EventSubscription?
    @ObservationIgnored private let camera = Entity()
    @ObservationIgnored private let boardNode = Entity()
    @ObservationIgnored private let cardLayer = Entity()
    @ObservationIgnored private let threadLayer = Entity()
    @ObservationIgnored private var cards: [UUID: CardNode] = [:]
    @ObservationIgnored private var threads: [String: ThreadNode] = [:]
    @ObservationIgnored private var builtBoard: SIMD2<Float>?
    @ObservationIgnored private var shot: CameraShot?
    @ObservationIgnored private var snapshot = CorkboardSnapshot()
    @ObservationIgnored private var reduceMotion = false
    @ObservationIgnored private var clock: Float = 0
    @ObservationIgnored private var lightsInstalled = false

    nonisolated static let threadSegments = 14
    nonisolated static let liftSelected: Float = 0.018
    nonisolated static let liftDragged: Float = 0.06

    init() {
        root.name = "corkboard"
        camera.components.set(PerspectiveCameraComponent(near: 0.05, far: 50,
                                                         fieldOfViewInDegrees: CorkboardGeometry.fieldOfViewDegrees,
                                                         fieldOfViewOrientation: .vertical))
        root.addChild(camera)
        root.addChild(boardNode)
        root.addChild(cardLayer)
        root.addChild(threadLayer)
    }

    func boardPoint(_ location: CGPoint, viewSize: SIMD2<Float>) -> SIMD2<Float>? {
        guard let shot else { return nil }
        return snapshot.geometry.boardPoint(viewPoint: SIMD2(Float(location.x), Float(location.y)),
                                            viewSize: viewSize, shot: shot)
    }

    // MARK: Apply

    func apply(_ snapshot: CorkboardSnapshot, viewSize: SIMD2<Float>, reduceMotion: Bool) {
        self.snapshot = snapshot
        self.reduceMotion = reduceMotion
        installLightsOnce()
        let geometry = snapshot.geometry
        if builtBoard != geometry.board { buildBoard(geometry) }
        if viewSize.x > 1, viewSize.y > 1 {
            let shot = geometry.cameraShot(aspect: viewSize.x / viewSize.y)
            self.shot = shot
            camera.transform = Transform(scale: .one,
                                         rotation: ShotPlanner.orientation(yaw: shot.yaw, pitch: shot.pitch),
                                         translation: ShotPlanner.cameraPosition(shot))
        }

        // Cards.
        var added = false
        let present = Set(snapshot.cards.map(\.id))
        for (id, node) in cards where !present.contains(id) {
            node.entity.removeFromParent()
            cards[id] = nil
        }
        for (index, card) in snapshot.cards.enumerated() {
            let node = cards[card.id] ?? {
                let made = CardNode(card: card, tiltDegrees: CorkboardGeometry.tiltDegrees(index))
                cardLayer.addChild(made.entity)
                cards[card.id] = made
                added = true
                if let p = snapshot.positions[card.id] { made.position = SIMD3(p.x, p.y + 0.25, 0.3) }
                return made
            }()
            node.update(card)
            node.scale = geometry.cardScale
            let p = snapshot.positions[card.id] ?? .zero
            let lift: Float = snapshot.lifted == card.id ? Self.liftDragged
                : snapshot.selected == card.id ? Self.liftSelected : 0
            node.target = SIMD3(p.x, p.y, lift)
            node.setSelected(snapshot.selected == card.id)
            node.setLifted(snapshot.lifted == card.id)
        }
        // Stacking: later in `order` sits a hair nearer the camera.
        for (rank, id) in snapshot.order.enumerated() {
            cards[id]?.stackOffset = Float(rank) * 0.0025
        }
        if reduceMotion { for node in cards.values { node.snap() } }

        // Strings.
        let wanted = Dictionary(snapshot.threads.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (key, node) in threads where wanted[key] == nil {
            node.entity.removeFromParent()
            threads[key] = nil
        }
        for (key, thread) in wanted {
            let node = threads[key] ?? {
                let made = ThreadNode(segments: Self.threadSegments)
                threadLayer.addChild(made.entity)
                threads[key] = made
                return made
            }()
            node.set(thread)
        }
        if added { StageEnvironment.install(on: root) }
        layoutThreads()
    }

    // MARK: Frame

    func tick(dt: Float) {
        clock += dt
        let rate: Float = reduceMotion ? 1 : 1 - expf(-dt * 18)
        for node in cards.values { node.step(rate: rate) }
        layoutThreads()
        for node in threads.values { node.pulse(clock: clock, dt: dt, reduceMotion: reduceMotion) }
    }

    private func layoutThreads() {
        let geometry = snapshot.geometry
        for (_, node) in threads {
            guard let thread = node.thread, let a = cards[thread.a], let b = cards[thread.b] else {
                node.entity.isEnabled = false
                continue
            }
            node.entity.isEnabled = true
            let pa = geometry.pin(of: SIMD2(a.entity.position.x, a.entity.position.y))
            let pb = geometry.pin(of: SIMD2(b.entity.position.x, b.entity.position.y))
            let lift = max(a.entity.position.z, b.entity.position.z) + 0.016
            node.layout(CorkboardGeometry.threadPoints(from: pa, to: pb, sag: node.sag, lift: lift,
                                                       segments: Self.threadSegments),
                        radius: 0.0032 * max(geometry.cardScale, 0.7))
        }
    }

    // MARK: Board

    private func installLightsOnce() {
        guard !lightsInstalled else { return }
        lightsInstalled = true
        // A warm key from the upper left casts the card and pin shadows onto the cork.
        let key = Entity()
        key.components.set(DirectionalLightComponent(color: StageMaterials.uiColor(.paper), intensity: 2600))
        var shadow = DirectionalLightComponent.Shadow(maximumDistance: 6, depthBias: 1.5)
        shadow.shadowProjection = .automatic(maximumDistance: 6)
        key.components.set(shadow)
        key.look(at: [0.05, -0.05, 0], from: [-0.9, 1.1, 1.6], relativeTo: nil)
        root.addChild(key)
        // A desk lamp from below right lifts the bottom of the board.
        let lamp = Entity()
        lamp.components.set(PointLightComponent(color: StageMaterials.uiColor(.lampWarm), intensity: 9000,
                                                attenuationRadius: 4))
        lamp.position = [0.6, -0.7, 0.9]
        root.addChild(lamp)
    }

    private func buildBoard(_ geometry: CorkboardGeometry) {
        builtBoard = geometry.board
        boardNode.children.removeAll()
        let w = geometry.board.x, h = geometry.board.y, f = CorkboardGeometry.frameWidth

        // The wall behind.
        let wall = ModelEntity(mesh: .generatePlane(width: w * 4 + 2, height: h * 4 + 2),
                               materials: [StageMaterials.make(MaterialSpec(color: .slateDeep, finish: .matte))])
        wall.position = [0, 0, -0.03]
        boardNode.addChild(wall)

        // Cork.
        var cork = PhysicallyBasedMaterial()
        cork.roughness = 1.0
        cork.metallic = 0.0
        if let image = CorkArt.corkImage(width: 512, height: Int(512 * h / max(w, 0.1))),
           let texture = try? TextureResource(image: image, withName: "corkboard.cork", options: .init(semantic: .color)) {
            cork.baseColor = .init(tint: .white, texture: .init(texture))
        } else {
            cork.baseColor = .init(tint: StageMaterials.mix(.plywood, .walnut, 0.3))
        }
        let corkSlab = ModelEntity(mesh: .generateBox(size: [w, h, 0.02]), materials: [cork])
        corkSlab.position = [0, 0, -0.01]
        boardNode.addChild(corkSlab)

        // Walnut frame.
        let wood = StageMaterials.make(MaterialSpec(color: .walnut, finish: .matte))
        let depth: Float = 0.05
        let rails: [(SIMD3<Float>, SIMD3<Float>)] = [
            ([w + 2 * f, f, depth], [0, h / 2 + f / 2, 0]),
            ([w + 2 * f, f, depth], [0, -h / 2 - f / 2, 0]),
            ([f, h, depth], [-w / 2 - f / 2, 0, 0]),
            ([f, h, depth], [w / 2 + f / 2, 0, 0]),
        ]
        for (size, at) in rails {
            let rail = ModelEntity(mesh: .generateBox(size: size, cornerRadius: 0.004), materials: [wood])
            rail.position = at + [0, 0, depth / 2 - 0.02]
            boardNode.addChild(rail)
        }
        StageEnvironment.install(on: root)
    }
}

// MARK: - Card

@MainActor private final class CardNode {
    let entity = Entity()
    private let paper: ModelEntity
    private let face: ModelEntity
    private let pin: Entity
    private let halo: ModelEntity
    private var card: CorkCard?
    var target: SIMD3<Float> = .zero
    var stackOffset: Float = 0
    var position: SIMD3<Float> {
        get { entity.position }
        set { entity.position = newValue }
    }
    var scale: Float = 1 {
        didSet { if scale != oldValue { entity.scale = SIMD3(repeating: scale) } }
    }

    init(card: CorkCard, tiltDegrees: Float) {
        let size = CorkboardGeometry.baseCard
        paper = ModelEntity(mesh: .generateBox(size: [size.x, size.y, 0.003], cornerRadius: 0.001),
                            materials: [StageMaterials.make(MaterialSpec(color: .paper, finish: .matte))])
        face = ModelEntity(mesh: .generatePlane(width: size.x * 0.995, height: size.y * 0.995), materials: [])
        face.position = [0, 0, 0.0016]
        halo = ModelEntity(mesh: .generatePlane(width: size.x + 0.024, height: size.y + 0.024, cornerRadius: 0.008),
                           materials: [StageMaterials.make(MaterialSpec(color: .brass, finish: .emissive), emissiveBoost: 0.6)])
        halo.position = [0, 0, -0.0018]
        halo.isEnabled = false
        pin = Self.makePin(color: card.kind == .statement ? .alarm : .brass)
        pin.position = [0, size.y * 0.44, 0.0016]
        let tilt = Entity()
        tilt.orientation = simd_quatf(angle: tiltDegrees * .pi / 180, axis: [0, 0, 1])
        tilt.addChild(halo)
        tilt.addChild(paper)
        tilt.addChild(face)
        entity.addChild(tilt)
        // The pin stays upright so strings meet it exactly.
        entity.addChild(pin)
        entity.name = "corkboard.card"
        update(card)
    }

    func update(_ card: CorkCard) {
        guard card != self.card else { return }
        self.card = card
        var material = PhysicallyBasedMaterial()
        material.roughness = 0.9
        material.metallic = 0.0
        if let image = CorkArt.cardImage(card),
           let texture = try? TextureResource(image: image, withName: nil, options: .init(semantic: .color)) {
            material.baseColor = .init(tint: .white, texture: .init(texture))
        } else {
            material.baseColor = .init(tint: StageMaterials.uiColor(.paper))
        }
        face.model?.materials = [material]
    }

    func setSelected(_ on: Bool) { halo.isEnabled = on }

    func setLifted(_ on: Bool) {
        let s: Float = on ? 1.05 : 1
        entity.children.first?.scale = SIMD3(repeating: s)
    }

    func step(rate: Float) {
        let goal = target + SIMD3(0, 0, stackOffset)
        entity.position = simd_mix(entity.position, goal, SIMD3(repeating: rate))
    }

    func snap() { entity.position = target + SIMD3(0, 0, stackOffset) }

    private static func makePin(color: PaletteColor) -> Entity {
        let pin = Entity()
        let head = ModelEntity(mesh: .generateSphere(radius: 0.011),
                               materials: [StageMaterials.make(MaterialSpec(color: color, finish: .matte))])
        head.position = [0, 0, 0.014]
        head.scale = [1, 1, 0.8]
        let shaft = ModelEntity(mesh: .generateCylinder(height: 0.014, radius: 0.0022),
                                materials: [StageMaterials.make(MaterialSpec(color: .brass, finish: .metal))])
        shaft.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        shaft.position = [0, 0, 0.007]
        pin.addChild(shaft)
        pin.addChild(head)
        return pin
    }
}

// MARK: - String

@MainActor private final class ThreadNode {
    let entity = Entity()
    private var pieces: [ModelEntity] = []
    private let glow = Entity()
    private(set) var thread: CorkThread?
    private(set) var sag: Float = CorkboardGeometry.sag(for: .note)
    private var glowAge: Float = 10
    private var midpoint: SIMD3<Float> = .zero

    private static let unit = MeshResource.generateCylinder(height: 1, radius: 1)

    init(segments: Int) {
        for _ in 0..<segments {
            let piece = ModelEntity(mesh: Self.unit, materials: [])
            entity.addChild(piece)
            pieces.append(piece)
        }
        glow.components.set(PointLightComponent(color: StageMaterials.uiColor(.alarm), intensity: 0, attenuationRadius: 0.6))
        entity.addChild(glow)
        entity.name = "corkboard.thread"
    }

    func set(_ thread: CorkThread) {
        let changed = self.thread?.state != thread.state
        if changed, thread.state == .contradiction, self.thread != nil { glowAge = 0 }
        if changed, thread.state == .contradiction, self.thread == nil { glowAge = 2 }
        self.thread = thread
        guard changed else { return }
        let material: any RealityKit.Material
        switch thread.state {
        case .note:
            material = StageMaterials.make(MaterialSpec(color: .alarm, finish: .matte))
        case .checking:
            material = StageMaterials.make(MaterialSpec(color: .lampWarm, finish: .emissive), emissiveBoost: 0.4)
        case .contradiction:
            material = StageMaterials.make(MaterialSpec(color: .alarm, finish: .emissive), emissiveBoost: 1.4)
        case .cleared:
            material = StageMaterials.make(MaterialSpec(color: .slateLight, finish: .matte))
        }
        for piece in pieces { piece.model?.materials = [material] }
    }

    func layout(_ points: [SIMD3<Float>], radius: Float) {
        let thick = thread?.state == .contradiction ? radius * 1.5 : radius
        for (i, piece) in pieces.enumerated() where i + 1 < points.count {
            let a = points[i], b = points[i + 1]
            let d = b - a
            let length = simd_length(d)
            guard length > 1e-5 else { piece.isEnabled = false; continue }
            piece.isEnabled = true
            piece.position = (a + b) / 2
            piece.orientation = simd_quatf(from: [0, 1, 0], to: d / length)
            // A hair longer so joints overlap without gaps.
            piece.scale = [thick, length * 1.04, thick]
        }
        midpoint = points[points.count / 2]
        glow.position = midpoint + [0, 0, 0.05]
    }

    func pulse(clock: Float, dt: Float, reduceMotion: Bool) {
        guard let thread else { return }
        let target: Float
        switch thread.state {
        case .contradiction:
            // Lights up hard when the contradiction lands, then settles into a slow glow.
            glowAge += dt
            let burst = max(0, 1 - glowAge / 1.2)
            let breathe: Float = reduceMotion ? 0 : 0.15 * sinf(clock * 2.2)
            target = 900 * (0.55 + breathe) + 6000 * burst * burst
            sag = CorkboardGeometry.sag(for: .contradiction) + (reduceMotion ? 0 : 0.03 * burst)
        case .checking:
            target = reduceMotion ? 120 : 120 + 120 * sinf(clock * 8)
            sag = CorkboardGeometry.sag(for: .checking)
        case .note, .cleared:
            target = 0
            sag += (CorkboardGeometry.sag(for: thread.state) - sag) * min(1, dt * (reduceMotion ? 60 : 4))
        }
        if var light = glow.components[PointLightComponent.self], light.intensity != target {
            light.intensity = target
            glow.components.set(light)
        }
    }
}

// MARK: - Art

/// Card faces and the cork texture, drawn in code from palette colours.
@MainActor enum CorkArt {
    static let cardPixels = CGSize(width: 600, height: 440)

    static func cardImage(_ card: CorkCard) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: cardPixels, format: format)
        let image = renderer.image { context in
            let bounds = CGRect(origin: .zero, size: cardPixels)
            let base: UIColor = card.kind == .evidence ? StageMaterials.mix(.paper, .plywood, 0.35)
                : StageMaterials.uiColor(.paper)
            base.setFill()
            context.fill(bounds)
            let ink = StageMaterials.uiColor(.night)
            let soft = StageMaterials.mix(.night, .paper, 0.3)
            let margin: CGFloat = 34

            switch card.kind {
            case .statement:
                // An index card: a coloured band in the suspect's coat, faint ruled lines.
                StageMaterials.uiColor(card.accent).setFill()
                context.fill(CGRect(x: 0, y: 0, width: bounds.width, height: 16))
                StageMaterials.mix(.paper, .moon, 0.45).setFill()
                var y: CGFloat = 150
                while y < bounds.height - 12 {
                    context.fill(CGRect(x: 0, y: y, width: bounds.width, height: 2))
                    y += 42
                }
            case .evidence:
                // A manila tag: a brass stamp box in the corner.
                let stamp = CGRect(x: bounds.width - margin - 150, y: 40, width: 150, height: 46)
                let path = UIBezierPath(roundedRect: stamp, cornerRadius: 6)
                path.lineWidth = 4
                StageMaterials.mix(.walnut, .brass, 0.4).setStroke()
                path.stroke()
                draw("EXHIBIT", in: stamp.insetBy(dx: 0, dy: 9), font: .monospacedSystemFont(ofSize: 24, weight: .bold),
                     color: StageMaterials.mix(.walnut, .brass, 0.4), alignment: .center, lines: 1)
            }

            let label = card.kind == .statement ? "\(card.label.uppercased())" : ""
            if !label.isEmpty {
                draw(label, in: CGRect(x: margin, y: 40, width: bounds.width - 2 * margin, height: 30),
                     font: .monospacedSystemFont(ofSize: 22, weight: .semibold), color: soft, alignment: .left, lines: 1)
            }
            let titleFont = UIFont(descriptor: UIFont.systemFont(ofSize: 44, weight: .bold).fontDescriptor
                .withDesign(.serif) ?? UIFont.systemFont(ofSize: 44, weight: .bold).fontDescriptor, size: 44)
            draw(card.title, in: CGRect(x: margin, y: 74, width: bounds.width - 2 * margin - (card.kind == .evidence ? 160 : 0),
                                         height: 56),
                 font: titleFont, color: ink, alignment: .left, lines: 1)
            let quoted = card.kind == .statement ? "\u{201C}\(card.body)\u{201D}" : card.body
            draw(quoted, in: CGRect(x: margin, y: 142, width: bounds.width - 2 * margin, height: bounds.height - 164),
                 font: .systemFont(ofSize: 31, weight: .regular), color: soft, alignment: .left, lines: 7)
        }
        return image.cgImage
    }

    private static func draw(_ text: String, in rect: CGRect, font: UIFont, color: UIColor,
                             alignment: NSTextAlignment, lines: Int) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineBreakMode = .byWordWrapping
        style.lineSpacing = 2
        let attributed = NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: style,
        ])
        attributed.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
    }

    /// Speckled cork: a warm base with darker and lighter flecks, seeded so it is the same every launch.
    static func corkImage(width: Int, height: Int) -> CGImage? {
        let size = CGSize(width: max(width, 16), height: max(height, 16))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            StageMaterials.mix(.plywood, .walnut, 0.28).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            var seed: UInt32 = 0x9E37
            func next() -> CGFloat {
                seed = seed &* 1_103_515_245 &+ 12_345
                return CGFloat((seed >> 8) & 0xFFFF) / 65_535
            }
            let dark = StageMaterials.mix(.plywood, .walnut, 0.62)
            let light = StageMaterials.mix(.plywood, .paper, 0.25)
            let count = Int(size.width * size.height / 90)
            for i in 0..<count {
                (i % 3 == 0 ? light : dark).withAlphaComponent(0.55 + 0.4 * next()).setFill()
                let r = 0.8 + 2.4 * next()
                context.cgContext.fillEllipse(in: CGRect(x: next() * size.width, y: next() * size.height,
                                                         width: r * (0.8 + next()), height: r))
            }
        }
        return image.cgImage
    }
}
