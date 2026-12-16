// Scene/Stage/PhotoStage.swift
import CoreGraphics
import Foundation
import Metal
import RealityKit
import SwiftUI
import UIKit
import simd

/// A private copy of the diorama for photo mode. It is realized separately from the game's stage, so the
/// free camera, preset lights and posed figures never disturb the game's own camera, lights or acting.
@MainActor final class PhotoStageCoordinator {
    let realized: RealizedScene
    let layout: SceneLayout
    let camera: Entity
    private(set) var setup: PhotoSetup?
    private var slitMaterials: [any RealityKit.Material]?
    private var moonRest: [ObjectIdentifier: Transform] = [:]

    init(blueprint: SceneBlueprint) throws {
        realized = try Realizer.realize(blueprint)
        layout = blueprint.layout
        realized.lens?.isEnabled = false
        StageEnvironment.install(on: realized.root)
        camera = Entity()
        camera.name = "photo.camera"
        camera.components.set(PerspectiveCameraComponent(near: 0.05, far: 200, fieldOfViewInDegrees: 40,
                                                         fieldOfViewOrientation: .vertical))
        for moon in realized.lights[.moon] ?? [] { moonRest[ObjectIdentifier(moon)] = moon.transform }
    }

    func apply(_ new: PhotoSetup) {
        guard new != setup else { return }
        let old = setup
        setup = new
        Self.write(new.camera.shot, to: camera)
        if old?.preset != new.preset || old?.camera != new.camera {
            applyLights(new.preset.levels, camera: new.camera)
        }
        if old?.poses != new.poses {
            for (id, entity) in realized.figures {
                guard var figure = entity.components[FigureComponent.self] else { continue }
                let pose = new.poses[id] ?? PhotoPose()
                figure.mood = pose.mood
                figure.activity = pose.activity
                figure.subdued = false
                if pose.mood == .caught, old?.poses[id]?.mood != .caught {
                    figure.caughtStartedAt = figure.clock
                }
                entity.components.set(figure)
            }
        }
    }

    static func write(_ shot: CameraShot, to camera: Entity) {
        camera.transform = Transform(scale: .one, rotation: ShotPlanner.orientation(yaw: shot.yaw, pitch: shot.pitch),
                                     translation: ShotPlanner.cameraPosition(shot))
        if var c = camera.components[PerspectiveCameraComponent.self], c.fieldOfViewInDegrees != shot.fieldOfViewDegrees {
            c.fieldOfViewInDegrees = shot.fieldOfViewDegrees
            camera.components.set(c)
        }
    }

    // MARK: Lights

    private func applyLights(_ levels: PhotoLightLevels, camera photoCamera: PhotoCamera) {
        let lampColor = Self.uiColor(levels.lampTint)
        for (room, lamp) in realized.lamps {
            lamp.isEnabled = levels.lamps > 0
            setIntensity(lamp, factor: levels.lamps, color: lampColor)
            for glow in realized.glows[room] ?? [] {
                glow.components.set(OpacityComponent(opacity: levels.lampGlow))
            }
        }
        let moonColor = Self.uiColor(levels.moonTint)
        let direction = PhotoLightingPreset.lightDirection(elevationDegrees: levels.moonElevationDegrees,
                                                           azimuthDegrees: levels.moonAzimuthDegrees)
        for moon in realized.lights[.moon] ?? [] {
            setIntensity(moon, factor: levels.moon, color: moonColor)
            if moon.components[DirectionalLightComponent.self] != nil {
                let at = layout.bounds.center
                moon.look(at: at + direction, from: at, relativeTo: realized.root, forward: .negativeZ)
            }
        }
        for hero in realized.lights[.hero] ?? [] {
            hero.isEnabled = levels.hero > 0
            setIntensity(hero, factor: levels.hero, color: nil)
        }
        for rim in realized.lights[.rim] ?? [] { rim.isEnabled = false }
        if let torch = realized.lights[.selection]?.first {
            if levels.torch > 0 {
                torch.isEnabled = true
                let target = photoCamera.target
                let from = photoCamera.position + SIMD3<Float>(0, 0.4, 0)
                torch.look(at: target, from: from, relativeTo: realized.root, forward: .negativeZ)
                if var spot = torch.components[SpotLightComponent.self] {
                    spot.innerAngleInDegrees = 10
                    spot.outerAngleInDegrees = 22
                    spot.attenuationRadius = photoCamera.distance + 8
                    torch.components.set(spot)
                }
                setIntensity(torch, factor: levels.torch, color: StageMaterials.uiColor(.paper))
            } else {
                torch.isEnabled = false
            }
        }
        setSlitGlow(levels.slitGlow)
        if var ibl = realized.root.components[ImageBasedLightComponent.self] {
            ibl.intensityExponent = StageEnvironment.exponent + levels.ambientExponent
            realized.root.components.set(ibl)
        }
    }

    private func setIntensity(_ light: Entity, factor: Float, color: UIColor?) {
        guard let base = realized.lightSpecs[ObjectIdentifier(light)]?.intensity else { return }
        let value = base * max(factor, 0)
        if var c = light.components[PointLightComponent.self] {
            c.intensity = value
            if let color { c.color = color }
            light.components.set(c)
        }
        if var c = light.components[SpotLightComponent.self] {
            c.intensity = value
            if let color { c.color = color }
            light.components.set(c)
        }
        if var c = light.components[DirectionalLightComponent.self] {
            c.intensity = value
            if let color { c.color = color }
            light.components.set(c)
        }
    }

    private func setSlitGlow(_ on: Bool) {
        guard let slit = realized.domeSlit else { return }
        let models = [slit] + slit.children.filter { $0.components[ModelComponent.self] != nil }
        for e in models {
            guard var model = e.components[ModelComponent.self] else { continue }
            if slitMaterials == nil { slitMaterials = model.materials }
            if on {
                model.materials = model.materials.map { material in
                    guard var pbr = material as? PhysicallyBasedMaterial else { return material }
                    pbr.emissiveIntensity = max(pbr.emissiveIntensity, 1) * 4
                    return pbr
                }
            } else if let original = slitMaterials {
                model.materials = original
            }
            e.components.set(model)
        }
    }

    // MARK: Colours

    static func uiColor(_ tint: PhotoTint) -> UIColor {
        let c = tint.rgb
        return UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    }

    static func color(_ tint: PhotoTint) -> SwiftUI.Color { SwiftUI.Color(uiColor: uiColor(tint)) }

    // MARK: Capture

    enum CaptureError: Error { case noDevice, noTexture, readback }

    /// Renders the current frame offscreen at `width` x `height` pixels with `RealityRenderer`.
    /// The figures are frozen as they stand: their acting components are dropped from the copy.
    func capture(width: Int, height: Int) async throws -> CGImage {
        guard let setup, let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw CaptureError.noDevice
        }
        let renderer = try RealityRenderer()
        let copy = realized.root.clone(recursive: true)
        Self.strip(copy)
        StageEnvironment.install(on: copy)
        if var ibl = copy.components[ImageBasedLightComponent.self] {
            ibl.intensityExponent = StageEnvironment.exponent + setup.preset.levels.ambientExponent
            copy.components.set(ibl)
        }
        let lens = Entity()
        lens.components.set(PerspectiveCameraComponent(near: 0.05, far: 200,
                                                       fieldOfViewInDegrees: setup.camera.fieldOfViewDegrees,
                                                       fieldOfViewOrientation: .vertical))
        Self.write(setup.camera.shot, to: lens)
        renderer.entities.append(contentsOf: [copy, lens])
        renderer.activeCamera = lens
        renderer.cameraSettings.colorBackground = .color(Self.uiColor(setup.preset.levels.skyBottom).cgColor)
        renderer.cameraSettings.antialiasing = .multisample4X
        renderer.cameraSettings.isToneMappingEnabled = true

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: width,
                                                                  height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: descriptor) else { throw CaptureError.noTexture }
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        // Two frames: the first one settles shadows and the image-based light.
        for _ in 0..<2 {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                do {
                    try renderer.updateAndRender(deltaTime: 1.0 / 60, cameraOutput: output,
                                                 onComplete: { _ in continuation.resume() })
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        let bytesPerRow = width * 4
        guard let buffer = device.makeBuffer(length: bytesPerRow * height, options: .storageModeShared),
              let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder()
        else { throw CaptureError.readback }
        blit.copy(from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: width, height: height, depth: 1), to: buffer, destinationOffset: 0,
                  destinationBytesPerRow: bytesPerRow, destinationBytesPerImage: bytesPerRow * height)
        blit.endEncoding()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            commands.addCompletedHandler { _ in continuation.resume() }
            commands.commit()
        }
        _ = renderer
        let data = Data(bytes: buffer.contents(), count: bytesPerRow * height)
        guard let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: bytesPerRow,
                                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue
                                                           | CGBitmapInfo.byteOrder32Little.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw CaptureError.readback }
        return image
    }

    /// Removes components of the copy that point back at the live scene.
    private static func strip(_ entity: Entity) {
        entity.components.remove(FigureComponent.self)
        entity.components.remove(ImageBasedLightReceiverComponent.self)
        entity.components.remove(ImageBasedLightComponent.self)
        for child in entity.children { strip(child) }
    }
}

/// Owned by the photo screen: keeps the private stage alive for the session and takes pictures of it.
@MainActor @Observable final class PhotoStageHandle {
    @ObservationIgnored private(set) var coordinator: PhotoStageCoordinator?
    @ObservationIgnored private var failed = false
    private(set) var isReady = false

    func coordinator(for blueprint: SceneBlueprint) -> PhotoStageCoordinator? {
        if let coordinator { return coordinator }
        guard !failed else { return nil }
        do {
            let made = try PhotoStageCoordinator(blueprint: blueprint)
            coordinator = made
            return made
        } catch {
            failed = true
            StageDebug.emit("ALIBI_PHOTO_ERROR \(error)")
            return nil
        }
    }

    func markReady() { if !isReady { isReady = true } }

    func capture(width: Int, height: Int) async -> CGImage? {
        guard let coordinator else { return nil }
        do {
            let image = try await coordinator.capture(width: width, height: height)
            StageDebug.emit("ALIBI_PHOTO_CAPTURED \(width)x\(height)")
            return image
        } catch {
            StageDebug.emit("ALIBI_PHOTO_CAPTURE_ERROR \(error)")
            return nil
        }
    }
}

/// The photo stage view: the private diorama seen through the free camera. Gestures live in the caller.
struct PhotoStageView: View {
    let blueprint: SceneBlueprint
    let setup: PhotoSetup
    let handle: PhotoStageHandle

    var body: some View {
        let handle = handle
        let blueprint = blueprint
        let setup = setup
        RealityView { content in
            content.camera = .virtual
            content.renderingEffects.antialiasing = .multisample4X
            content.renderingEffects.depthOfField = .enabled
            guard let coordinator = handle.coordinator(for: blueprint) else { return }
            let anchor = Entity()
            anchor.name = "photo.host"
            anchor.addChild(coordinator.realized.root)
            anchor.addChild(coordinator.camera)
            content.add(anchor)
            coordinator.apply(setup)
            handle.markReady()
        } update: { _ in
            handle.coordinator(for: blueprint)?.apply(setup)
        } placeholder: {
            ProgressView().tint(StageMaterials.swiftUIColor(.paper))
        }
        .realityViewCameraControls(.none)
        .accessibilityLabel(Text("Photo viewfinder"))
    }
}

extension PhotoStageCoordinator {
    /// Where the game's own camera is headed, so photo mode opens on what the player was looking at.
    static func gameShot(layout: SceneLayout) -> CameraShot {
        StageCache.coordinator?.camera.destination
            ?? ShotPlanner.shot(for: .overview, layout: layout, aspect: 0.6, covered: .init())
    }
}
