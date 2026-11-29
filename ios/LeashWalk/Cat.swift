import UIKit
import RealityKit
import simd

// MARK: - Coats

struct Coat {
    let name: String
    let point: UIColor      // mask, ears, tail
    let body: UIColor       // back / sides
    let bodyDark: UIColor   // hips and saddle shading
    let cream: UIColor      // ruff, chest, belly, back of head
    let white: UIColor      // blaze, muzzle, mitts
    let legs: UIColor
    let eye: UIColor
    let nose: UIColor
    let inner: UIColor
    let harness: UIColor
    let blazeOffset: Float
    let scale: Float
    let voice: Float

    // Willow: seal mitted ragdoll, from her photos
    static let willow = Coat(name: "Willow",
                             point: UIColor(hex: 0x2a201b), body: UIColor(hex: 0xb59c82), bodyDark: UIColor(hex: 0x8f7864),
                             cream: UIColor(hex: 0xece2d2), white: UIColor(hex: 0xf7f3ee), legs: UIColor(hex: 0x6f5a4a),
                             eye: UIColor(hex: 0x86acdf), nose: UIColor(hex: 0xe3a3a8), inner: UIColor(hex: 0xc99a98),
                             harness: UIColor(hex: 0xe76fb4), blazeOffset: 0.006, scale: 1.1, voice: 1.0)
    // Cirrus: blue bicolor, lighter
    static let cirrus = Coat(name: "Cirrus",
                             point: UIColor(hex: 0x5e6676), body: UIColor(hex: 0xc9ccd2), bodyDark: UIColor(hex: 0xa6abb5),
                             cream: UIColor(hex: 0xeeeeec), white: UIColor(hex: 0xf7f7f5), legs: UIColor(hex: 0xf3f3f1),
                             eye: UIColor(hex: 0x7aa5e0), nose: UIColor(hex: 0xd8a7ae), inner: UIColor(hex: 0xd6acae),
                             harness: UIColor(hex: 0x4f8fd8), blazeOffset: 0, scale: 0.97, voice: 1.15)
}

// MARK: - Pose

enum LegMode { case gait, stand, sit, fold, splay, reach, scratch, swat }

struct Pose {
    var pitch: Float = 0, crouch: Float = 0, roll: Float = 0
    var hp: Float = 0, hy: Float = 0
    var tailUp: Float = 0.55, tailCurl: Float = 0.15, tailAmp: Float = 0.22, tailFreq: Float = 1.6
    var ears: Float = 0, eyes: Float = 1, lookCam: Float = 0
    var legs: LegMode = .gait

    mutating func blend(to t: Pose, _ k: Float) {
        pitch = lerpf(pitch, t.pitch, k); crouch = lerpf(crouch, t.crouch, k); roll = lerpf(roll, t.roll, k)
        hp = lerpf(hp, t.hp, k); hy = lerpf(hy, t.hy, k)
        tailUp = lerpf(tailUp, t.tailUp, k); tailCurl = lerpf(tailCurl, t.tailCurl, k)
        tailAmp = lerpf(tailAmp, t.tailAmp, k); tailFreq = lerpf(tailFreq, t.tailFreq, k)
        ears = lerpf(ears, t.ears, k); eyes = lerpf(eyes, t.eyes, k); lookCam = lerpf(lookCam, t.lookCam, k)
        legs = t.legs
    }

    static func make(_ f: (inout Pose) -> Void) -> Pose { var p = Pose(); f(&p); return p }

    static func forState(_ s: CatState) -> Pose {
        switch s {
        case .explore, .follow, .goSniff, .goScratch: return Pose()
        case .trot, .goEat: return make { $0.tailUp = 0.85; $0.tailCurl = -0.25 }
        case .sniff: return make { $0.hp = 0.55; $0.tailUp = 0.4; $0.ears = 0.1; $0.legs = .stand }
        case .sit: return make { $0.pitch = -0.62; $0.crouch = -0.085; $0.legs = .sit; $0.tailUp = -0.15; $0.tailCurl = 0.35; $0.tailAmp = 0.1; $0.lookCam = 0.4 }
        case .plant: return make { $0.pitch = -0.62; $0.crouch = -0.085; $0.legs = .sit; $0.tailUp = -0.2; $0.tailAmp = 0.5; $0.tailFreq = 4; $0.ears = -0.6; $0.lookCam = 0.8 }
        case .proud: return make { $0.pitch = -0.62; $0.crouch = -0.085; $0.legs = .sit; $0.tailUp = 1.15; $0.tailCurl = -0.4; $0.tailAmp = 0.15; $0.ears = 0.25 }
        case .ask: return make { $0.pitch = -0.62; $0.crouch = -0.085; $0.legs = .sit; $0.tailUp = 1.15; $0.tailCurl = -0.45; $0.tailAmp = 0.15; $0.lookCam = 1; $0.ears = 0.15 }
        case .loaf: return make { $0.crouch = -0.115; $0.legs = .fold; $0.tailUp = -0.1; $0.tailCurl = 0.4; $0.tailAmp = 0.04; $0.eyes = 0.4; $0.hp = 0.1 }
        case .pet: return make { $0.crouch = -0.11; $0.legs = .fold; $0.tailUp = 0.25; $0.tailAmp = 0.12; $0.tailFreq = 0.9; $0.eyes = 0.18; $0.lookCam = 0.55; $0.hp = -0.15; $0.ears = -0.1 }
        case .flop: return make { $0.roll = 1.32; $0.legs = .splay; $0.tailUp = -0.1; $0.tailAmp = 0.35; $0.tailFreq = 1.1; $0.eyes = 0.55; $0.ears = -0.35 }
        case .eat: return make { $0.crouch = -0.05; $0.pitch = 0.3; $0.hp = 0.7; $0.legs = .stand; $0.tailUp = 0.25; $0.ears = 0.1 }
        case .stalk: return make { $0.crouch = -0.075; $0.pitch = 0.04; $0.hp = -0.08; $0.tailUp = -0.2; $0.tailAmp = 0.06; $0.tailFreq = 6; $0.ears = 0.3 }
        case .wiggle: return make { $0.crouch = -0.085; $0.pitch = 0.1; $0.hp = -0.12; $0.legs = .stand; $0.tailUp = -0.15; $0.tailAmp = 0.25; $0.tailFreq = 7; $0.ears = 0.35 }
        case .pounce: return make { $0.pitch = -0.12; $0.tailUp = 0.25; $0.ears = 0.25 }
        case .scratch: return make { $0.pitch = -0.95; $0.legs = .scratch; $0.tailUp = 0.75; $0.tailAmp = 0.3; $0.hp = -0.3; $0.ears = 0.05 }
        case .stretch: return make { $0.pitch = 0.32; $0.legs = .reach; $0.tailUp = 1.25; $0.tailCurl = 0.1; $0.eyes = 0.12; $0.hp = -0.38; $0.ears = -0.25 }
        case .lookback: return make { $0.lookCam = 1; $0.legs = .stand; $0.tailUp = 0.9; $0.tailCurl = -0.3 }
        case .swat: return make { $0.pitch = -0.62; $0.crouch = -0.085; $0.legs = .swat; $0.ears = -0.7; $0.tailAmp = 0.6; $0.tailFreq = 5; $0.lookCam = 1 }
        }
    }
}

// MARK: - Model

final class CatModel {
    struct Leg {
        let piv: Entity
        let inner: Entity
        let front: Bool
        let side: Float
        var sw: Float = 0
        var sc: Float = 1
        var sz: Float = 0
    }

    let root = Entity()
    let roll = Entity()
    let bp = Entity()          // body pivot, at the hips
    let head = Entity()
    let ring = Entity()        // leash attach point on the harness
    let shadow: ModelEntity
    let coat: Coat
    private(set) var ears: [(e: Entity, s: Float)] = []
    private(set) var eyes: [Entity] = []
    var legs: [Leg] = []
    private(set) var tail: [Entity] = []

    init(coat: Coat) {
        self.coat = coat
        shadow = blobShadow(width: 0.46 * coat.scale, depth: 0.66 * coat.scale, opacity: 0.95)
        root.addChild(roll)
        roll.addChild(bp)
        bp.position = SIMD3<Float>(0, 0.2, -0.13)

        let S = Mesh.sphere
        let body = Mat.fur(coat.body), dark = Mat.fur(coat.bodyDark), cream = Mat.fur(coat.cream)
        let white = Mat.fur(coat.white), point = Mat.fur(coat.point), legM = Mat.fur(coat.legs)

        // Torso: fluffy taupe barrel, darker saddle over the hips, cream underneath
        part(bp, S, body, SIMD3<Float>(0, 0.0, 0.13), SIMD3<Float>(0.135, 0.128, 0.225))
        part(bp, S, dark, SIMD3<Float>(0, 0.035, 0.02), SIMD3<Float>(0.118, 0.1, 0.13))
        part(bp, S, cream, SIMD3<Float>(0, -0.045, 0.15), SIMD3<Float>(0.118, 0.09, 0.19))
        part(bp, S, body, SIMD3<Float>(0, 0.005, 0.0), SIMD3<Float>(0.128, 0.122, 0.115))
        // Big cream ruff and bib
        part(bp, S, cream, SIMD3<Float>(0, 0.03, 0.25), SIMD3<Float>(0.125, 0.135, 0.11))
        part(bp, S, cream, SIMD3<Float>(0, 0.07, 0.315), SIMD3<Float>(0.105, 0.09, 0.07))
        part(bp, S, white, SIMD3<Float>(0, 0.0, 0.315), SIMD3<Float>(0.07, 0.085, 0.06))

        // Harness (pink for Willow) with a D-ring on top
        let harn = Mat.fur(coat.harness, 0.6)
        let strap = part(bp, Mesh.torus(R: 0.132, r: 0.011), harn, SIMD3<Float>(0, 0.015, 0.215))
        strap.scale = SIMD3<Float>(1, 1.05, 1)
        part(bp, .generateBox(size: SIMD3<Float>(0.034, 0.012, 0.15), cornerRadius: 0.005), harn, SIMD3<Float>(0, 0.142, 0.15))
        let dring = part(bp, Mesh.torus(R: 0.014, r: 0.0035, segments: 16, tube: 6),
                         SimpleMaterial(color: UIColor(white: 0.8, alpha: 1), roughness: .float(0.3), isMetallic: true),
                         SIMD3<Float>(0, 0.156, 0.215))
        dring.orientation = qy(.pi / 2)
        ring.position = SIMD3<Float>(0, 0.166, 0.215)
        bp.addChild(ring)

        // Head
        head.position = SIMD3<Float>(0, 0.14, 0.375)
        bp.addChild(head)
        part(head, S, cream, SIMD3<Float>(0, 0.006, -0.02), SIMD3<Float>(0.094, 0.086, 0.078))   // fluffy cream back of head
        part(head, S, point, SIMD3<Float>(0, -0.002, 0.012), SIMD3<Float>(0.083, 0.076, 0.072))  // seal mask
        for s in [Float(-1), 1] {                                                                 // cream cheek ruff
            part(head, S, cream, SIMD3<Float>(s * 0.066, -0.03, -0.005), SIMD3<Float>(0.04, 0.045, 0.05))
        }
        // White blaze: thin stripe between the eyes widening into a white muzzle
        let bo = coat.blazeOffset
        part(head, S, white, SIMD3<Float>(bo * 0.3, 0.03, 0.073), SIMD3<Float>(0.006, 0.03, 0.01))
        part(head, S, white, SIMD3<Float>(bo * 0.6, 0.0, 0.08), SIMD3<Float>(0.009, 0.022, 0.009))
        part(head, S, white, SIMD3<Float>(bo, -0.03, 0.074), SIMD3<Float>(0.03, 0.022, 0.02))
        for s in [Float(-1), 1] {
            part(head, S, white, SIMD3<Float>(s * 0.019 + bo, -0.03, 0.071), SIMD3<Float>(0.024, 0.019, 0.019))
        }
        part(head, S, white, SIMD3<Float>(0, -0.05, 0.055), SIMD3<Float>(0.02, 0.014, 0.018))      // chin
        part(head, S, Mat.fur(coat.nose, 0.5), SIMD3<Float>(bo * 0.8, -0.014, 0.086), SIMD3<Float>(0.011, 0.008, 0.007))

        let earMesh = Mesh.cone(radius: 0.036, height: 0.072)
        let innerMesh = Mesh.cone(radius: 0.024, height: 0.052)
        for s in [Float(-1), 1] {
            let eg = Entity()
            eg.position = SIMD3<Float>(s * 0.049, 0.055, -0.005)
            head.addChild(eg)
            part(eg, earMesh, point, SIMD3<Float>(0, 0, 0), SIMD3<Float>(1, 1, 0.55))
            part(eg, innerMesh, Mat.fur(coat.inner, 0.9), SIMD3<Float>(0, 0.002, 0.01), SIMD3<Float>(1, 1, 0.3))
            ears.append((e: eg, s: s))

            let yg = Entity()
            yg.position = SIMD3<Float>(s * 0.034, 0.012, 0.064)
            yg.orientation = qy(s * 0.28)
            head.addChild(yg)
            part(yg, S, Mat.glossy(coat.eye), SIMD3<Float>(0, 0, 0), SIMD3<Float>(repeating: 0.0158))
            part(yg, S, Mat.glossy(UIColor(hex: 0x0b0b0d)), SIMD3<Float>(0, 0, 0.0108), SIMD3<Float>(0.0046, 0.0128, 0.0042))
            part(yg, S, Mat.unlit(.white), SIMD3<Float>(0.004, 0.0055, 0.0148), SIMD3<Float>(repeating: 0.0034))
            eyes.append(yg)
        }

        // Legs: seal-ish legs with white mitts (Willow), white legs (Cirrus)
        let legDefs: [(Float, Float, Bool)] = [(-0.06, 0.26, true), (0.06, 0.26, true), (-0.066, 0, false), (0.066, 0, false)]
        for (x, z, front) in legDefs {
            let piv = Entity(); piv.position = SIMD3<Float>(x, 0, z); bp.addChild(piv)
            let inner = Entity(); piv.addChild(inner)
            let w: Float = front ? 0.052 : 0.06
            part(inner, .generateBox(size: SIMD3<Float>(w, 0.17, w), cornerRadius: w * 0.48), legM, SIMD3<Float>(0, -0.09, 0))
            part(inner, S, white, SIMD3<Float>(0, -0.18, 0.01), SIMD3<Float>(0.032, 0.021, 0.042))
            if !front {
                part(inner, S, body, SIMD3<Float>(0, -0.025, 0), SIMD3<Float>(0.055, 0.075, 0.072))
            } else {
                part(inner, S, cream, SIMD3<Float>(0, -0.02, 0.004), SIMD3<Float>(0.04, 0.05, 0.045))
            }
            legs.append(Leg(piv: piv, inner: inner, front: front, side: x > 0 ? 1 : -1))
        }

        // Bushy seal tail
        var parent: Entity = Entity()
        parent.position = SIMD3<Float>(0, 0.05, -0.1)
        bp.addChild(parent)
        for i in 0..<8 {
            let g = Entity()
            if i > 0 { g.position = SIMD3<Float>(0, 0, -0.054) }
            parent.addChild(g)
            let r = 0.034 + sin(Float(i) / 7 * .pi) * 0.02
            let col = i < 2 ? coat.bodyDark : coat.point
            part(g, S, Mat.fur(col), SIMD3<Float>(0, 0, -0.03), SIMD3<Float>(r, r, r * 1.5))
            tail.append(g)
            parent = g
        }
        root.scale = SIMD3<Float>(repeating: coat.scale)
    }

    // MARK: animate

    func animate(pose: Pose, state: CatState, stateT: Float, time: Float, dt: Float, speed: Float,
                 phase: Float, blinkOpen: Float, lookT: Float, camWorld: SIMD3<Float>) {
        var rollZ = pose.roll
        if state == .wiggle { rollZ = sin(time * 14) * 0.06 }
        roll.orientation = qz(rollZ)
        roll.position = SIMD3<Float>(0, sin(pose.roll) * 0.075, 0)

        let amp = min(0.62, speed * 1.25)
        let bob = abs(sin(phase)) * 0.007 * min(1, amp * 2)
        var crouch = pose.crouch
        if state == .eat { crouch += sin(time * 9) * 0.004 }
        let bpY: Float = 0.2 + crouch + bob
        bp.position = SIMD3<Float>(0, bpY, -0.13)
        bp.orientation = qx(pose.pitch)

        // head: blend toward looking at the camera
        var hp = pose.hp, hy = pose.hy
        if pose.lookCam > 0.01 {
            let loc = bp.convert(position: camWorld, from: nil) - head.position
            var yc = atan2(loc.x, loc.z)
            var pc = -atan2(loc.y, len2(loc.x, loc.z))
            if abs(yc) > 1.9 { yc = 0; pc = 0 }
            hy = lerpf(hy, clampf(yc, -1.2, 1.2), pose.lookCam)
            hp = lerpf(hp, clampf(pc, -0.75, 0.5), pose.lookCam)
        }
        if state == .eat { hp += sin(time * 9) * 0.1 }
        if state == .sniff { hy += sin(time * 2.3) * 0.3 }
        if state == .pet { hy += sin(time * 1.7) * 0.15 }
        let tilt: Float = (state == .lookback || state == .ask) ? sin(time * 1.2) * 0.12 : 0
        head.orientation = qy(hy) * qx(hp) * qz(tilt)

        for e in ears {
            var x = -0.1 + pose.ears * 0.6
            if chance(dt * 0.3) { x += 0.3 }
            let z = -e.s * (0.32 - min(0, pose.ears) * 0.9)
            e.e.orientation = qx(x) * qz(z)
        }

        var eo = pose.eyes * (blinkOpen < 0.5 ? 0.1 : 1)
        if state == .lookback && lookT > 0.6 && lookT < 1.5 { eo = 0.15 }   // slow blink
        for y in eyes { y.scale = SIMD3<Float>(1, max(0.08, eo), 1) }

        // legs: keep paws on the ground by stretching each leg to the pivot height
        let shoulderY = bpY - 0.26 * sin(pose.pitch), hipY = bpY, LL: Float = 0.2
        let offs: [Float] = [0, .pi, .pi * 1.5, .pi * 0.5]
        let k = 1 - exp(-10 * dt)
        for i in 0..<legs.count {
            var L = legs[i]
            let h = L.front ? shoulderY : hipY
            var sw: Float = 0, sc: Float = 1, sz: Float = 0
            switch pose.legs {
            case .gait, .stand:
                let ph = phase + offs[i]
                sw = pose.legs == .gait ? sin(ph) * amp : 0
                let lift: Float = pose.legs == .gait ? max(0, -cos(ph)) * 0.03 * min(1, amp * 3) : 0
                sc = (h - lift) / max(0.3, cos(sw)) / LL
            case .sit, .swat:
                if L.front {
                    sw = 0; sc = h / LL
                    if pose.legs == .swat && i == 1 && stateT < 0.45 { sw = -2.0; sc = 0.85 }
                } else { sw = -1.25; sc = 0.55 }
            case .fold:
                sw = L.front ? -1.45 : -1.35; sc = 0.55
            case .splay:
                sw = L.front ? -0.5 : 0.6; sc = 0.95; sz = 0.35 + sin(time * 0.8 + Float(i)) * 0.05
            case .reach:
                sw = L.front ? -1.1 : 0.12; sc = h / max(0.3, cos(sw)) / LL
            case .scratch:
                if L.front { sw = -1.45 + L.side * sin(time * 11) * 0.28; sc = 0.95 } else { sw = 0.05; sc = h / LL }
            }
            sc = clampf(sc, 0.3, 1.6)
            L.sw = lerpf(L.sw, sw, k); L.sc = lerpf(L.sc, sc, k); L.sz = lerpf(L.sz, sz, k)
            L.piv.orientation = qx(L.sw - pose.pitch) * qz(L.sz * L.side)
            L.inner.scale = SIMD3<Float>(1, L.sc, 1)
            legs[i] = L
        }

        let n = tail.count
        for (i, g) in tail.enumerated() {
            let up: Float = i == 0 ? pose.tailUp : (i >= n - 3 ? pose.tailCurl : 0.1)
            let x = up + (i == 0 ? sin(time * 0.7) * 0.05 : 0)
            let y = sin(time * pose.tailFreq * .pi - Float(i) * 0.55) * pose.tailAmp * (0.25 + Float(i) * 0.12)
            g.orientation = qx(x) * qy(y)
        }
    }
}
