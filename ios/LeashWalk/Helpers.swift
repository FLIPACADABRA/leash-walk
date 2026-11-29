import UIKit
import RealityKit
import simd

// MARK: - Math

@inline(__always) func clampf(_ v: Float, _ a: Float, _ b: Float) -> Float { min(max(v, a), b) }
@inline(__always) func lerpf(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
func rnd(_ a: Float, _ b: Float) -> Float { Float.random(in: a...b) }
func chance(_ p: Float) -> Bool { Float.random(in: 0..<1) < p }
func sstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clampf((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
}
func angDiff(_ a: Float, _ b: Float) -> Float {
    var d = b - a
    while d > .pi { d -= 2 * .pi }
    while d < -.pi { d += 2 * .pi }
    return d
}
func len2(_ x: Float, _ z: Float) -> Float { (x * x + z * z).squareRoot() }
func qx(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: SIMD3<Float>(1, 0, 0)) }
func qy(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: SIMD3<Float>(0, 1, 0)) }
func qz(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: SIMD3<Float>(0, 0, 1)) }

extension SIMD4 where Scalar == Float {
    var xyz: SIMD3<Float> { SIMD3<Float>(x, y, z) }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xff) / 255,
                  green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255,
                  alpha: alpha)
    }
}

// MARK: - Materials

enum Mat {
    static func fur(_ c: UIColor, _ rough: Float = 0.95) -> SimpleMaterial {
        SimpleMaterial(color: c, roughness: .float(rough), isMetallic: false)
    }
    static func glossy(_ c: UIColor) -> SimpleMaterial {
        SimpleMaterial(color: c, roughness: .float(0.12), isMetallic: false)
    }
    static func unlit(_ c: UIColor) -> UnlitMaterial { UnlitMaterial(color: c) }

    static let blobTexture: TextureResource? = {
        let size = 128
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: size * 4, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let colors = [UIColor(red: 0, green: 0, blue: 0, alpha: 0.6).cgColor,
                      UIColor(red: 0, green: 0, blue: 0, alpha: 0.28).cgColor,
                      UIColor(red: 0, green: 0, blue: 0, alpha: 0).cgColor] as CFArray
        let locs: [CGFloat] = [0, 0.55, 1]
        guard let g = CGGradient(colorsSpace: cs, colors: colors, locations: locs) else { return nil }
        let c = CGPoint(x: size / 2, y: size / 2)
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c,
                               endRadius: CGFloat(size / 2), options: [])
        guard let img = ctx.makeImage() else { return nil }
        return try? TextureResource.generate(from: img, options: .init(semantic: .color))
    }()

    static func blob(_ opacity: Float) -> UnlitMaterial {
        var m = UnlitMaterial()
        if let t = blobTexture {
            m.color = UnlitMaterial.BaseColor(tint: .white, texture: MaterialParameters.Texture(t))
        } else {
            m.color = UnlitMaterial.BaseColor(tint: UIColor(white: 0, alpha: 0.3))
        }
        m.blending = .transparent(opacity: .init(floatLiteral: opacity))
        return m
    }
}

/// Adds a child model entity and returns it.
@discardableResult
func part(_ parent: Entity, _ mesh: MeshResource, _ mat: RealityKit.Material,
          _ p: SIMD3<Float>, _ s: SIMD3<Float> = SIMD3<Float>(1, 1, 1)) -> ModelEntity {
    let m = ModelEntity(mesh: mesh, materials: [mat])
    m.position = p
    m.scale = s
    parent.addChild(m)
    return m
}

func blobShadow(width: Float, depth: Float, opacity: Float) -> ModelEntity {
    let m = ModelEntity(mesh: .generatePlane(width: width, depth: depth), materials: [Mat.blob(opacity)])
    m.position = SIMD3<Float>(0, 0.003, 0)
    return m
}

// MARK: - Procedural meshes

enum Mesh {
    static let sphere = MeshResource.generateSphere(radius: 1)
    static let cube = MeshResource.generateBox(size: 1)

    /// Builds a mesh. Each triangle is re-wound so it faces `outward[i]` (counter-clockwise front faces).
    static func build(_ name: String, _ pos: [SIMD3<Float>], _ nor: [SIMD3<Float>], _ tris: [(Int, Int, Int)]) -> MeshResource {
        var idx: [UInt32] = []
        idx.reserveCapacity(tris.count * 3)
        for (a, b, c) in tris {
            let face = cross(pos[b] - pos[a], pos[c] - pos[a])
            let want = nor[a] + nor[b] + nor[c]
            if dot(face, want) >= 0 {
                idx += [UInt32(a), UInt32(b), UInt32(c)]
            } else {
                idx += [UInt32(a), UInt32(c), UInt32(b)]
            }
        }
        var d = MeshDescriptor(name: name)
        d.positions = MeshBuffers.Positions(pos)
        d.normals = MeshBuffers.Normals(nor)
        d.primitives = .triangles(idx)
        if let m = try? MeshResource.generate(from: [d]) { return m }
        return MeshResource.generateSphere(radius: 0.01)
    }

    /// Cone with its base on y = 0, tip at y = height.
    static func cone(radius: Float, height: Float, segments: Int = 18) -> MeshResource {
        var pos: [SIMD3<Float>] = [], nor: [SIMD3<Float>] = [], tris: [(Int, Int, Int)] = []
        for i in 0..<segments {
            let a0 = Float(i) / Float(segments) * 2 * .pi
            let a1 = Float(i + 1) / Float(segments) * 2 * .pi
            let am = (a0 + a1) / 2
            let base = pos.count
            pos += [SIMD3<Float>(cos(a0) * radius, 0, sin(a0) * radius),
                    SIMD3<Float>(cos(a1) * radius, 0, sin(a1) * radius),
                    SIMD3<Float>(0, height, 0)]
            nor += [normalize(SIMD3<Float>(cos(a0) * height, radius, sin(a0) * height)),
                    normalize(SIMD3<Float>(cos(a1) * height, radius, sin(a1) * height)),
                    normalize(SIMD3<Float>(cos(am) * height, radius, sin(am) * height))]
            tris.append((base, base + 1, base + 2))
        }
        return build("cone", pos, nor, tris)
    }

    /// Open-ended tapered cylinder, base at y = 0.
    static func cylinder(rBottom: Float, rTop: Float, height: Float, segments: Int = 20) -> MeshResource {
        var pos: [SIMD3<Float>] = [], nor: [SIMD3<Float>] = [], tris: [(Int, Int, Int)] = []
        let slope = (rBottom - rTop) / height
        for i in 0...segments {
            let a = Float(i) / Float(segments) * 2 * .pi
            let n = normalize(SIMD3<Float>(cos(a), slope, sin(a)))
            pos.append(SIMD3<Float>(cos(a) * rBottom, 0, sin(a) * rBottom)); nor.append(n)
            pos.append(SIMD3<Float>(cos(a) * rTop, height, sin(a) * rTop)); nor.append(n)
        }
        for i in 0..<segments {
            let b0 = i * 2, t0 = i * 2 + 1, b1 = i * 2 + 2, t1 = i * 2 + 3
            tris.append((b0, b1, t1)); tris.append((b0, t1, t0))
        }
        return build("cylinder", pos, nor, tris)
    }

    /// Flat disc facing +y at y = 0.
    static func disc(radius: Float, segments: Int = 24) -> MeshResource {
        var pos: [SIMD3<Float>] = [SIMD3<Float>(0, 0, 0)], nor: [SIMD3<Float>] = [SIMD3<Float>(0, 1, 0)]
        var tris: [(Int, Int, Int)] = []
        for i in 0...segments {
            let a = Float(i) / Float(segments) * 2 * .pi
            pos.append(SIMD3<Float>(cos(a) * radius, 0, sin(a) * radius)); nor.append(SIMD3<Float>(0, 1, 0))
        }
        for i in 1...segments { tris.append((0, i, i + 1)) }
        return build("disc", pos, nor, tris)
    }

    /// Torus lying in the XY plane (its axis is Z).
    static func torus(R: Float, r: Float, segments: Int = 36, tube: Int = 10) -> MeshResource {
        var pos: [SIMD3<Float>] = [], nor: [SIMD3<Float>] = [], tris: [(Int, Int, Int)] = []
        for i in 0...segments {
            let u = Float(i) / Float(segments) * 2 * .pi
            for j in 0...tube {
                let v = Float(j) / Float(tube) * 2 * .pi
                let n = SIMD3<Float>(cos(u) * cos(v), sin(u) * cos(v), sin(v))
                let c = SIMD3<Float>(cos(u) * R, sin(u) * R, 0)
                pos.append(c + n * r); nor.append(n)
            }
        }
        let w = tube + 1
        for i in 0..<segments {
            for j in 0..<tube {
                let a = i * w + j, b = (i + 1) * w + j, c = (i + 1) * w + j + 1, d = i * w + j + 1
                tris.append((a, b, c)); tris.append((a, c, d))
            }
        }
        return build("torus", pos, nor, tris)
    }
}

// MARK: - Overlay label

final class PaddedLabel: UILabel {
    var insets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + insets.left + insets.right, height: s.height + insets.top + insets.bottom)
    }
}
