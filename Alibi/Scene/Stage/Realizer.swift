// Scene/Stage/Realizer.swift
import Foundation
import RealityKit
import simd

/// The realized scene: the entity tree plus an index of the parts the stage drives.
@MainActor final class RealizedScene {
    let root: Entity
    var dioramaRoot: Entity
    var figures: [SuspectID: Entity] = [:]
    var evidenceProps: [EvidenceID: Entity] = [:]
    /// The props of the pieces of torn items (D33).
    var pieceProps: [PieceID: Entity] = [:]
    var interactables: [SceneTarget: Entity] = [:]
    var lamps: [RoomID: Entity] = [:]
    var glows: [RoomID: [Entity]] = [:]
    var lights: [LightSpec.Role: [Entity]] = [:]
    var lightSpecs: [ObjectIdentifier: LightSpec] = [:]
    var prize: Entity?
    /// The prize's hiding container's lid (its opening), for the replay.
    var hidingLid: Entity?
    var skyGlow: Entity?
    var roomShells: [RoomID: Entity] = [:]
    var wings: [WingID: Entity] = [:]
    var wingProxies: [WingID: Entity] = [:]
    /// Lids, drawers and doors by container ID (driven by `OpeningsPlugin`).
    var openings: [String: Entity] = [:]
    /// Façade panels: `true` is the left panel (driven by `FacadePlugin`).
    var facade: [Bool: Entity] = [:]
    var entityCount = 0
    var modelCount = 0
    var triangleCount = 0
    var materialCount = 0
    /// The blueprint's palette theme: every colour the stage makes later uses it.
    var theme: PaletteTheme = .observatory

    init(root: Entity) {
        self.root = root
        self.dioramaRoot = root
    }
}

/// Blueprint -> entities. The only code that turns `NodeSpec`s into RealityKit objects.
@MainActor enum Realizer {
    static func makeEntity(from blueprint: SceneBlueprint) throws -> Entity {
        try realize(blueprint).root
    }

    static func realize(_ blueprint: SceneBlueprint) throws -> RealizedScene {
        StageRegistration.registerAll()
        let builder = Builder(caseID: blueprint.caseID, theme: blueprint.theme)
        let root = try builder.build(blueprint.root)
        let scene = RealizedScene(root: root)
        scene.theme = blueprint.theme
        builder.index(root, into: scene)
        if let lid = scene.openings[blueprint.layout.hidingContainer] { scene.hidingLid = lid }
        scene.entityCount = builder.entityCount
        scene.modelCount = builder.modelCount
        scene.triangleCount = builder.triangleCount
        scene.materialCount = builder.materials.uniqueCount
        return scene
    }

    @MainActor final class Builder {
        let caseID: String
        let materials: StageMaterials
        let meshes = MeshFactory()
        var entityCount = 0
        var modelCount = 0
        var triangleCount = 0
        private var triangleCache: [ObjectIdentifier: Int] = [:]
        private var roles: [ObjectIdentifier: NodeRole] = [:]

        init(caseID: String = "", theme: PaletteTheme = .observatory) {
            self.caseID = caseID
            materials = StageMaterials(theme: theme)
        }

        func build(_ node: NodeSpec) throws -> Entity {
            let entity = Entity()
            entityCount += 1
            entity.name = node.name
            entity.transform = Transform(scale: node.scale, rotation: node.rotation, translation: node.position)
            if let role = node.role { roles[ObjectIdentifier(entity)] = role }

            if let shape = node.shape {
                let mesh = try meshes.mesh(shape, node: node.name)
                let material = materials.material(node.material ?? MaterialSpec(color: .slate, finish: .matte))
                let model = ModelComponent(mesh: mesh, materials: [material])
                if case .text = shape {
                    // Centre extruded text on the node.
                    let holder = Entity()
                    entityCount += 1
                    holder.name = node.name + ".text"
                    holder.position = -mesh.bounds.center
                    holder.components.set(model)
                    if !node.castsShadow { holder.components.set(DynamicLightShadowComponent(castsShadow: false)) }
                    entity.addChild(holder)
                } else {
                    entity.components.set(model)
                }
                modelCount += 1
                triangleCount += triangles(of: mesh)
            }
            if !node.castsShadow {
                entity.components.set(DynamicLightShadowComponent(castsShadow: false))
            }
            if let light = node.light {
                LightRig.install(light, on: entity, theme: materials.theme)
            }
            if case .interactable(let target, let collision)? = node.role {
                entity.components.set(InteractableComponent(target: target))
                entity.components.set(InputTargetComponent())
                entity.components.set(CollisionComponent(shapes: [Self.collisionShape(collision)]))
                var accessibility = AccessibilityComponent()
                accessibility.isAccessibilityElement = true
                accessibility.label = LocalizedStringResource(stringLiteral: Self.label(for: target))
                entity.components.set(accessibility)
            }
            for child in node.children {
                entity.addChild(try build(child))
            }
            if case .figure(let suspect)? = node.role {
                entity.components.set(makeFigure(suspect, root: entity))
            }
            return entity
        }

        func triangles(of mesh: MeshResource) -> Int {
            let key = ObjectIdentifier(mesh)
            if let n = triangleCache[key] { return n }
            let n = MeshFactory.triangleCount(mesh)
            triangleCache[key] = n
            return n
        }

        private func makeFigure(_ suspect: SuspectID, root: Entity) -> FigureComponent {
            var rest: [FigureJoint: Transform] = [:]
            var joints: [FigureJoint: Entity] = [:]
            func visit(_ e: Entity) {
                if case .joint(let joint)? = roles[ObjectIdentifier(e)], joints[joint] == nil {
                    joints[joint] = e
                    rest[joint] = e.transform
                }
                for child in e.children { visit(child) }
            }
            visit(root)
            let seed = suspect.rawValue.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 1000 }
            return FigureComponent(suspect: suspect, rig: FigureRig.rig(for: suspect, caseID: caseID), rest: rest, joints: joints,
                                   current: FigurePose(joints: [:]), phaseOffset: Double(seed) / 1000 * 7)
        }

        func index(_ entity: Entity, into scene: RealizedScene) {
            if let role = roles[ObjectIdentifier(entity)] {
                switch role {
                case .interactable(let target, _): scene.interactables[target] = entity
                case .joint: break
                case .figure(let id): scene.figures[id] = entity
                case .evidenceProp(let id): scene.evidenceProps[id] = entity
                case .pieceProp(let id): scene.pieceProps[id] = entity
                case .roomShell(let room): scene.roomShells[room] = entity
                case .dioramaRoot: scene.dioramaRoot = entity
                case .prize: scene.prize = entity
                case .hidingLid: scene.hidingLid = entity
                case .skyGlow: scene.skyGlow = entity
                case .lampGlow(let room): scene.glows[room, default: []].append(entity)
                case .wing(let id): scene.wings[id] = entity
                case .wingProxy(let id): scene.wingProxies[id] = entity
                case .opening(let id): scene.openings[id] = entity
                case .facade(let left): scene.facade[left] = entity
                }
            }
            if let spec = LightRig.spec(of: entity) {
                scene.lights[spec.role, default: []].append(entity)
                scene.lightSpecs[ObjectIdentifier(entity)] = spec
                if case .roomLamp(let room) = spec.role { scene.lamps[room] = entity }
            }
            for child in entity.children { index(child, into: scene) }
        }

        static func collisionShape(_ shape: ShapeSpec) -> ShapeResource {
            switch shape {
            case .box(let size, _):
                return .generateBox(size: simd_max(size, .init(repeating: 0.02)))
            case .sphere(let r):
                return .generateSphere(radius: max(r, 0.01))
            case .cylinder(let h, let r):
                return .generateCapsule(height: max(h, 2 * r), radius: max(r, 0.01))
            default:
                let box = StageGeometry.bounds(shape)
                return ShapeResource.generateBox(size: simd_max(box.size, .init(repeating: 0.02)))
                    .offsetBy(translation: box.center)
            }
        }

        static func label(for target: SceneTarget) -> String {
            switch target {
            case .room(let room): return "Room: \(room.rawValue)"
            case .suspect(let id): return "Suspect: \(id.rawValue)"
            case .evidence(let id): return "Evidence: \(id.rawValue)"
            case .piece(let id): return "Piece: \(id.rawValue)"
            case .background: return "Scene"
            case .wing(let wing): return "Wing: \(wing.rawValue)"
            case .container(let id): return "Container: \(id)"
            case .caseModel(let id): return "Case: \(id)"
            case .coldCaseDrawer: return "Cold cases"
            }
        }
    }
}
