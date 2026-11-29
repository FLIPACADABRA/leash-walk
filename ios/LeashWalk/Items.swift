import UIKit
import RealityKit
import simd

enum ItemType { case flower, stump, butterfly, treat }

final class Item {
    let type: ItemType
    var pos: SIMD3<Float>
    let entity: Entity
    var shadow: ModelEntity?
    var age: Float = 0
    let ph: Float = rnd(0, 9)
    var home: SIMD3<Float>
    var vel = SIMD3<Float>(0, 0, 0)
    var landed = false, flee = false, gone = false, sniffed = false
    var fleeT: Float = 0
    var head: Entity?
    var wingL: Entity?
    var wingR: Entity?

    init(type: ItemType, pos: SIMD3<Float>, entity: Entity) {
        self.type = type
        self.pos = pos
        self.entity = entity
        self.home = pos
    }
}

enum ItemFactory {
    static func make(_ type: ItemType, at pos: SIMD3<Float>, parent: Entity) -> Item {
        let root = Entity()
        let item = Item(type: type, pos: pos, entity: root)
        switch type {
        case .flower:
            let hues: [CGFloat] = [0.0, 0.08, 0.12, 0.6, 0.75, 0.95]
            let pc = UIColor(hue: hues.randomElement() ?? 0, saturation: 0.6, brightness: 0.95, alpha: 1)
            part(root, .generateBox(size: SIMD3<Float>(0.007, 0.17, 0.007), cornerRadius: 0.003), Mat.fur(UIColor(hex: 0x5b7d3a), 0.8), SIMD3<Float>(0, 0.085, 0))
            for i in 0..<3 {
                let leaf = part(root, Mesh.sphere, Mat.fur(UIColor(hex: 0x6a8f40), 0.8),
                                SIMD3<Float>(cos(Float(i) * 2.1) * 0.016, 0.03 + Float(i) * 0.03, sin(Float(i) * 2.1) * 0.016),
                                SIMD3<Float>(0.03, 0.004, 0.012))
                leaf.orientation = qy(Float(i) * 2.1)
            }
            let hd = Entity(); hd.position = SIMD3<Float>(0, 0.17, 0); root.addChild(hd)
            for i in 0..<6 {
                let a = Float(i) / 6 * 2 * .pi
                let pet = part(hd, Mesh.sphere, Mat.fur(pc, 0.6), SIMD3<Float>(cos(a) * 0.02, 0, sin(a) * 0.02), SIMD3<Float>(0.024, 0.006, 0.012))
                pet.orientation = qy(-a)
            }
            part(hd, Mesh.sphere, Mat.fur(UIColor(hex: 0xf0c040), 0.7), SIMD3<Float>(0, 0.002, 0), SIMD3<Float>(repeating: 0.01))
            item.head = hd
            root.orientation = qy(rnd(0, 6))
        case .stump:
            part(root, Mesh.cylinder(rBottom: 0.15, rTop: 0.11, height: 0.44), Mat.fur(UIColor(hex: 0x5a412e), 1), SIMD3<Float>(0, 0, 0))
            part(root, Mesh.disc(radius: 0.111), Mat.fur(UIColor(hex: 0xcaa57a), 1), SIMD3<Float>(0, 0.44, 0))
            for i in 0..<3 {
                part(root, Mesh.torus(R: 0.03 + Float(i) * 0.026, r: 0.002, segments: 24, tube: 4), Mat.fur(UIColor(hex: 0x9b7a52), 1),
                     SIMD3<Float>(0, 0.441, 0)).orientation = qx(.pi / 2)
            }
            for i in 0..<5 {    // bark ridges / scratch marks
                let a = Float(i) / 5 * 2 * .pi + 0.3
                let r = part(root, .generateBox(size: SIMD3<Float>(0.012, 0.34, 0.01), cornerRadius: 0.004), Mat.fur(UIColor(hex: 0x3e2c1f), 1),
                             SIMD3<Float>(cos(a) * 0.128, 0.2, sin(a) * 0.128))
                r.orientation = qy(-a)
            }
            root.addChild(blobShadow(width: 0.5, depth: 0.5, opacity: 0.8))
            root.orientation = qy(rnd(0, 6))
        case .butterfly:
            let cols: [UInt32] = [0xf0a33a, 0x8fb7e8, 0xf2e6c4, 0xe0784f]
            let wm = Mat.fur(UIColor(hex: cols.randomElement() ?? 0xf0a33a), 0.6)
            let L = Entity(), R = Entity()
            part(L, Mesh.sphere, wm, SIMD3<Float>(-0.024, 0, 0.004), SIMD3<Float>(0.026, 0.0015, 0.022))
            part(R, Mesh.sphere, wm, SIMD3<Float>(0.024, 0, 0.004), SIMD3<Float>(0.026, 0.0015, 0.022))
            root.addChild(L); root.addChild(R)
            part(root, Mesh.sphere, Mat.fur(UIColor(hex: 0x2a2420), 0.7), SIMD3<Float>(0, 0, 0), SIMD3<Float>(0.004, 0.004, 0.018))
            item.wingL = L; item.wingR = R
            let sh = blobShadow(width: 0.07, depth: 0.07, opacity: 0.5)
            parent.addChild(sh); item.shadow = sh
        case .treat:
            part(root, Mesh.sphere, Mat.fur(UIColor(hex: 0xa8642f), 0.7), SIMD3<Float>(0, 0, 0), SIMD3<Float>(0.013, 0.009, 0.019))
            let sh = blobShadow(width: 0.06, depth: 0.06, opacity: 0.6)
            parent.addChild(sh); item.shadow = sh
        }
        root.position = pos
        parent.addChild(root)
        return item
    }

    static func remove(_ it: Item) {
        it.gone = true
        it.entity.removeFromParent()
        it.shadow?.removeFromParent()
    }
}
