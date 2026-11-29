import UIKit
import RealityKit
import simd

/// Springy verlet rope from the hand (reel handle) to the harness ring, plus the retractable reel handle.
final class Leash {
    static let N = 30
    var p = [SIMD3<Float>](repeating: SIMD3<Float>(0, 0, 0), count: Leash.N)
    var o = [SIMD3<Float>](repeating: SIMD3<Float>(0, 0, 0), count: Leash.N)
    var len: Float = 1.7
    var locked = false
    var initialized = false
    private var segs: [ModelEntity] = []
    let handle = Entity()
    private let light: ModelEntity
    private let freeMat = UnlitMaterial(color: UIColor(hex: 0x7fd36b))
    private let lockMat = UnlitMaterial(color: UIColor(hex: 0xe7b54a))

    init(parent: Entity, color: UIColor) {
        light = ModelEntity(mesh: .generateSphere(radius: 0.005), materials: [UnlitMaterial(color: UIColor(hex: 0x7fd36b))])
        let mat = SimpleMaterial(color: color, roughness: .float(0.55), isMetallic: false)
        for _ in 0..<(Leash.N - 1) {
            let e = ModelEntity(mesh: Mesh.cube, materials: [mat])
            parent.addChild(e)
            segs.append(e)
        }
        let body = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.036, 0.036, 0.08), cornerRadius: 0.016),
                               materials: [SimpleMaterial(color: UIColor(hex: 0x2c312c), roughness: .float(0.5), isMetallic: false)])
        body.position = SIMD3<Float>(0, -0.004, -0.045)
        handle.addChild(body)
        let reel = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.024, 0.052, 0.052), cornerRadius: 0.012),
                               materials: [SimpleMaterial(color: color, roughness: .float(0.5), isMetallic: false)])
        reel.position = SIMD3<Float>(0, 0, -0.016)
        handle.addChild(reel)
        light.position = SIMD3<Float>(0, 0.028, -0.016)
        handle.addChild(light)
        parent.addChild(handle)
    }

    func setVisible(_ v: Bool) {
        for s in segs { s.isEnabled = v }
        handle.isEnabled = v
        if !v { initialized = false }
    }

    func setLocked(_ l: Bool) {
        locked = l
        light.model?.materials = [l ? lockMat : freeMat]
    }

    func reset(_ a: SIMD3<Float>, _ b: SIMD3<Float>) {
        for i in 0..<Leash.N {
            let t = Float(i) / Float(Leash.N - 1)
            p[i] = a + (b - a) * t
            o[i] = p[i]
        }
        initialized = true
    }

    func step(_ dt: Float, _ a: SIMD3<Float>, _ b: SIMD3<Float>) {
        let n = Leash.N
        let seg = len / Float(n - 1)
        let g: Float = -9.8 * dt * dt
        p[0] = a; p[n - 1] = b
        for i in 1..<(n - 1) {
            let v = (p[i] - o[i]) * 0.986
            o[i] = p[i]
            p[i] += v + SIMD3<Float>(0, g, 0)
        }
        for _ in 0..<14 {
            for i in 0..<(n - 1) {
                let d = p[i + 1] - p[i]
                let dist = length(d)
                if dist <= seg || dist < 1e-6 { continue }
                let wa: Float = i == 0 ? 0 : 1
                let wb: Float = i + 1 == n - 1 ? 0 : 1
                let s = wa + wb
                if s == 0 { continue }
                let f = (dist - seg) / dist * 0.92 / s
                p[i] += d * (f * wa)
                p[i + 1] -= d * (f * wb)
            }
            for i in 1..<(n - 1) where p[i].y < 0.006 {
                p[i].y = 0.006
                o[i].x = lerpf(o[i].x, p[i].x, 0.4)
                o[i].z = lerpf(o[i].z, p[i].z, 0.4)
            }
        }
    }

    func render(thickness: Float = 0.0075) {
        for i in 0..<(Leash.N - 1) {
            let a = p[i], b = p[i + 1]
            let d = b - a
            let l = length(d)
            let e = segs[i]
            e.position = (a + b) * 0.5
            if l > 1e-5 { e.orientation = simd_quatf(from: SIMD3<Float>(0, 0, 1), to: d / l) }
            e.scale = SIMD3<Float>(thickness, thickness, max(l * 1.12, 0.0005))
        }
        let dir = p[3] - p[0]
        handle.position = p[0]
        if length(dir) > 1e-4 { handle.orientation = simd_quatf(from: SIMD3<Float>(0, 0, 1), to: normalize(dir)) }
    }
}
