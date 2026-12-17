// Scene/Kit/Props/EvidenceForms.swift
// The twelve generic evidence shapes (PLAN-GAME 4.2). Each is brass (tap me) plus exactly one other material,
// so a placed item costs two draw calls; each is built at 1:1 with its base on y 0 and its front facing +Z, and
// each has its own outline so they read apart at overview distance. Decoys use the same forms. Owned by KIT.
import Foundation
import simd

extension PropBuilder {
    /// The form's parts at 1:1 (placed at `evidenceScale(for:)`).
    static func evidence(_ form: EvidenceForm) -> Parts {
        switch form {
        case .ledger: ledgerForm()
        case .ticket: ticketForm()
        case .memo: memoForm()
        case .clipboard: clipboardForm()
        case .keyTag: keyTagForm()
        case .photo: photoForm()
        case .envelope: envelopeForm()
        case .tool: toolForm()
        case .label: labelForm()
        case .register: registerForm()
        case .tube: tubeForm()
        case .displayCase: displayCaseForm()
        }
    }

    /// A closed, brass-bound ledger lying flat.
    static func ledgerForm() -> Parts {
        var p = Parts()
        p.box([0.3, 0.014, 0.22], P.brass, at: [0, 0.007, 0], bevel: 0.004)
        p.box([0.285, 0.036, 0.205], P.paper, at: [0.004, 0.032, 0], bevel: 0.004)
        p.box([0.3, 0.014, 0.22], P.brass, at: [0, 0.057, 0], bevel: 0.004)
        p.box([0.03, 0.066, 0.226], P.brass, at: [-0.145, 0.032, 0], bevel: 0.006)
        for z: Float in [-0.07, 0.07] { p.box([0.05, 0.068, 0.02], P.brass, at: [0.13, 0.033, z], bevel: 0.004) }
        return p
    }

    /// Paper tickets on a brass spike.
    static func ticketForm() -> Parts {
        var p = Parts()
        p.post(radius: 0.065, height: 0.022, P.brass, base: .zero, segments: 12)
        p.add(MeshMath.lathe(profile: [[0, 0], [0.008, 0], [0, 0.2]], segments: 8), P.brass, at: [0, 0.022, 0])
        p.box([0.1, 0.004, 0.06], P.paper, at: [0, 0.06, 0], bevel: 0, rotation: yaw(10) * roll(4))
        p.box([0.1, 0.004, 0.06], P.paper, at: [0, 0.078, 0], bevel: 0, rotation: yaw(-14) * roll(-3))
        p.box([0.11, 0.004, 0.065], P.paper, at: [0, 0.096, 0], bevel: 0, rotation: yaw(28) * pitch(-6))
        return p
    }

    /// Two typed sheets in a brass letter tray.
    static func memoForm() -> Parts {
        var p = Parts()
        p.box([0.34, 0.012, 0.26], P.brass, at: [0, 0.006, 0], bevel: 0.004)
        for sx: Float in [-1, 1] { p.box([0.012, 0.035, 0.26], P.brass, at: [sx * 0.164, 0.0175, 0], bevel: 0.004) }
        p.box([0.34, 0.035, 0.012], P.brass, at: [0, 0.0175, -0.124], bevel: 0.004)
        p.box([0.21, 0.008, 0.28], P.paper, at: [0.0, 0.017, 0.02], bevel: 0, rotation: yaw(-7))
        p.box([0.21, 0.008, 0.28], P.paper, at: [0.01, 0.026, 0.03], bevel: 0, rotation: yaw(5))
        return p
    }

    /// A brass clipboard with a sheet under its clip.
    static func clipboardForm() -> Parts {
        var p = Parts()
        p.box([0.24, 0.012, 0.32], P.brass, at: [0, 0.006, 0], bevel: 0.004)
        p.box([0.2, 0.004, 0.26], P.paper, at: [0, 0.014, 0.012], bevel: 0)
        p.box([0.1, 0.03, 0.045], P.brass, at: [0, 0.027, -0.135], bevel: 0.008)
        p.rod(from: [-0.045, 0.034, -0.12], to: [0.045, 0.034, -0.12], radius: 0.008, P.brass, segments: 6)
        return p
    }

    /// A brass key on a ring with a small paper tag.
    static func keyTagForm() -> Parts {
        var p = Parts()
        p.add(MeshMath.torus(radius: 0.03, tube: 0.007, segments: 12, sides: 4), P.brass, at: [-0.05, 0.007, 0])
        p.add(MeshMath.torus(radius: 0.022, tube: 0.006, segments: 10, sides: 4), P.brass, at: [0.0, 0.006, 0])
        p.box([0.13, 0.012, 0.016], P.brass, at: [0.085, 0.006, 0], bevel: 0.003)
        for (x, d): (Float, Float) in [(0.13, 0.03), (0.105, 0.022)] {
            p.box([0.014, 0.012, d], P.brass, at: [x, 0.006, 0.016 + d / 2 - 0.008], bevel: 0.002)
        }
        let tag = MeshMath.extrude(outline: [[-0.04, -0.025], [0.03, -0.025], [0.05, 0], [0.03, 0.025], [-0.04, 0.025]],
                                   depth: 0.004, chamfer: 0)
        p.add(tag, P.paper, at: [-0.11, 0.004, 0.03], rotation: pitch(-90) * MeshMath.rotation(roll: 30))
        return p
    }

    /// A brass-framed photograph standing on its strut.
    static func photoForm() -> Parts {
        var p = Parts()
        let w: Float = 0.2, h: Float = 0.26, t: Float = 0.018
        let lean = pitch(-12)
        func put(_ size: SIMD3<Float>, _ m: MaterialSpec, _ at: SIMD3<Float>) {
            p.box(size, m, at: lean.act(at), bevel: 0.004, rotation: lean)
        }
        put([w, t, 0.012], P.brass, [0, t / 2, 0])
        put([w, t, 0.012], P.brass, [0, h - t / 2, 0])
        put([t, h, 0.012], P.brass, [-w / 2 + t / 2, h / 2, 0])
        put([t, h, 0.012], P.brass, [w / 2 - t / 2, h / 2, 0])
        p.box([w - 2 * t, h - 2 * t, 0.004], P.paper, at: lean.act([0, h / 2, 0.002]), bevel: 0, rotation: lean)
        p.rod(from: lean.act([0, h * 0.6, -0.006]), to: [0, 0.004, -0.09], radius: 0.006, P.brass, segments: 5)
        return p
    }

    /// A sealed paper envelope with a brass seal.
    static func envelopeForm() -> Parts {
        var p = Parts()
        p.box([0.24, 0.008, 0.16], P.paper, at: [0, 0.004, 0], bevel: 0)
        let flap = MeshMath.extrude(outline: [[-0.12, 0.08], [0.12, 0.08], [0, -0.02]], depth: 0.004, chamfer: 0)
        p.add(flap, P.paper, at: [0, 0.01, 0], rotation: pitch(-90))
        p.post(radius: 0.026, height: 0.01, P.brass, base: [0, 0.01, 0.015], segments: 10, bevel: 0.003)
        p.box([0.03, 0.004, 0.03], P.brass, at: [0, 0.022, 0.015], bevel: 0, rotation: yaw(45))
        return p
    }

    /// A chisel lying on its side: walnut handle, brass blade and ferrule.
    static func toolForm() -> Parts {
        var p = Parts()
        let along = MeshMath.rotation(roll: 90)
        p.add(MeshMath.lathe(profile: [[0, 0], [0.018, 0], [0.024, 0.03], [0.022, 0.12], [0.016, 0.13], [0, 0.13]],
                             segments: 8), P.wood, at: [-0.13, 0.024, 0], rotation: MeshMath.rotation(roll: -90))
        p.add(MeshMath.cylinder(height: 0.025, radius: 0.019, segments: 8), P.brass, at: [0.012, 0.024, 0], rotation: along)
        p.box([0.13, 0.008, 0.028], P.brass, at: [0.088, 0.014, 0], bevel: 0)
        p.box([0.02, 0.006, 0.032], P.brass, at: [0.155, 0.012, 0], bevel: 0, rotation: MeshMath.rotation(roll: -10))
        return p
    }

    /// A paper shipping label with a brass grommet and its brass wire.
    static func labelForm() -> Parts {
        var p = Parts()
        let card = MeshMath.extrude(outline: [[-0.09, -0.05], [0.06, -0.05], [0.09, -0.02], [0.09, 0.02], [0.06, 0.05],
                                              [-0.09, 0.05]], depth: 0.005, chamfer: 0)
        p.add(card, P.paper, at: [0, 0.003, 0], rotation: pitch(-90))
        p.add(MeshMath.torus(radius: 0.012, tube: 0.004, segments: 10, sides: 4), P.brass, at: [0.066, 0.007, 0])
        p.rod(from: [0.07, 0.008, 0.008], to: [0.16, 0.006, 0.05], radius: 0.003, P.brass, segments: 4)
        p.rod(from: [0.07, 0.008, -0.008], to: [0.17, 0.006, -0.03], radius: 0.003, P.brass, segments: 4)
        return p
    }

    /// A tall register lying open, its brass covers spread.
    static func registerForm() -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] {
            p.box([0.2, 0.012, 0.3], P.brass, at: [sx * 0.102, 0.006 + 0.008, 0], bevel: 0.004,
                  rotation: MeshMath.rotation(roll: sx * -4))
            p.box([0.18, 0.02, 0.28], P.paper, at: [sx * 0.094, 0.026, 0], bevel: 0.004,
                  rotation: MeshMath.rotation(roll: sx * -6))
        }
        p.box([0.024, 0.016, 0.3], P.brass, at: [0, 0.008, 0], bevel: 0.004)
        return p
    }

    /// A rolled document in a paper tube with brass end caps, lying down.
    static func tubeForm() -> Parts {
        var p = Parts()
        let along = MeshMath.rotation(roll: 90)
        p.add(MeshMath.cylinder(height: 0.34, radius: 0.04, segments: 10, bevel: 0.006), P.paper, at: [0, 0.045, 0],
              rotation: along)
        for sx: Float in [-1, 1] {
            p.add(MeshMath.cylinder(height: 0.03, radius: 0.045, segments: 10, bevel: 0.006), P.brass,
                  at: [sx * 0.17, 0.045, 0], rotation: along)
        }
        p.add(MeshMath.torus(radius: 0.039, tube: 0.006, segments: 10, sides: 4), P.brass, at: [0.03, 0.045, 0],
              rotation: along)
        return p
    }

    /// A small glass-topped case on a brass base.
    static func displayCaseForm() -> Parts {
        var p = Parts()
        p.box([0.42, 0.05, 0.32], P.brass, at: [0, 0.025, 0], bevel: 0.01)
        p.box([0.38, 0.22, 0.28], P.glass, at: [0, 0.16, 0], bevel: 0.008)
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.02, 0.22, 0.02], P.brass, at: [sx * 0.19, 0.16, sz * 0.14], bevel: 0.004)
        } }
        p.box([0.4, 0.02, 0.3], P.brass, at: [0, 0.28, 0], bevel: 0.006)
        return p
    }
}
