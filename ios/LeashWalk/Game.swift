import SwiftUI
import RealityKit
import ARKit
import Vision
import Combine

enum CatState: Hashable {
    case explore, trot, follow, goSniff, sniff, goScratch, scratch, stretch, sit, loaf, flop
    case ask, goEat, eat, stalk, wiggle, pounce, proud, lookback, pet, swat, plant
}

struct HandReading {
    let center: CGPoint
    let size: CGFloat
    let open: Float
}

enum HandGrip { case none, fist, open }

final class Game: NSObject, ObservableObject, ARSessionDelegate {

    // MARK: - HUD state (published, throttled)
    @Published var started = false
    @Published var ended = false
    @Published var endTitle = ""
    @Published var endText = ""
    @Published var catKey = "willow"
    @Published var trust = 60
    @Published var treats = 8
    @Published var distance = 0
    @Published var moments = 0
    @Published var message = ""
    @Published var placed = false
    @Published var handStatus = "Hand: not seen"
    @Published var handTracked = false
    @Published var locked = false
    @Published var soundOn = true
    @Published var best = UserDefaults.standard.integer(forKey: "leashwalk.best")

    var coat: Coat { catKey == "cirrus" ? Coat.cirrus : Coat.willow }

    // MARK: - Scene
    private(set) var arView: ARView?
    private let worldAnchor = AnchorEntity(world: SIMD3<Float>(0, 0, 0))
    private let floorRoot = Entity()
    private var model: CatModel?
    private var leash: Leash?
    private var updateSub: Cancellable?
    private let synth = Synth()
    private let hapLight = UIImpactFeedbackGenerator(style: .light)
    private let hapHeavy = UIImpactFeedbackGenerator(style: .heavy)
    private let bubble = PaddedLabel()
    private let arrow = UIImageView(image: UIImage(systemName: "chevron.right.circle.fill"))
    private let ring = UIView()

    // MARK: - Simulation state
    private var time: Float = 0
    private var trustF: Float = 60, annoy: Float = 0, distF: Float = 0, treatRegen: Float = 0, full: Float = 0, petBonus: Float = 0
    private var momentsN = 0, treatsN = 8
    private var hudT: Float = 0, msgT: Float = 0, bubbleT: Float = 0
    private var tips = Set<String>()
    private var floorY: Float = 0
    private var camM = matrix_identity_float4x4
    private var camWorld = SIMD3<Float>(0, 0, 0)
    private var camPos = SIMD3<Float>(0, 0, 0)     // floor-local
    private var prevCamPos: SIMD3<Float>?
    private var lastMoveT: Float = -10
    private var focal: Float = 1400

    // hand
    private var handLocal = SIMD3<Float>(0.08, -0.25, -0.45)  // camera space
    private var handPos = SIMD3<Float>(0, 1, 0)               // floor-local
    private var handPrev = SIMD3<Float>(0, 1, 0)
    private var handVel = SIMD3<Float>(0, 0, 0)
    private var grip: HandGrip = .none
    private var handScreen = CGPoint(x: -100, y: -100)
    private var handDepth: Float = 0.45
    private var lastHandT: Float = -10
    private var petScreen = CGPoint(x: -100, y: -100)
    private var petSpeed: Float = 0
    private var petOpen = false
    private var lastPetSample: CFTimeInterval = 0
    private var petting = false
    private var touching = false
    private var touchPoint = CGPoint.zero
    private var frameCount = 0
    private var handBusy = false
    private let visionQueue = DispatchQueue(label: "leashwalk.vision", qos: .userInitiated)

    // reel
    private var reelHeld = false
    private var reelDownT: Float = 0
    private var slack: Float = 0
    private let maxLen: Float = 3.4
    private let minLen: Float = 0.75

    // cat
    private var cx: Float = 0, cz: Float = -1.4, yaw: Float = .pi, spd: Float = 0, want: Float = 0
    private var state: CatState = .sit
    private var st: Float = 0, dur: Float = 3
    private var focus: Item?
    private var target = SIMD2<Float>(0, 0)
    private var pose = Pose()
    private var phase: Float = 0, blinkT: Float = 2, blink: Float = 1, meowT: Float = 0, lookT: Float = 0
    private var pulling: Float = 0, pullT: Float = 0, pullDir = SIMD2<Float>(0, -1)
    private var petT: Float = 0, petIdle: Float = 0, petCd: Float = 0, petLimit: Float = 8
    private var scratchCd: Float = 6, askTimer: Float = 30, dragAcc: Float = 0, yankCd: Float = 0
    private var wasAsking = false
    private var items: [Item] = []
    private var spawnT: Float = 0

    private let resistStates: Set<CatState> = [.sniff, .eat, .scratch, .flop, .sit, .loaf, .plant, .ask, .pet, .stretch, .wiggle, .lookback, .proud, .swat]
    private let focusStates: Set<CatState> = [.goSniff, .sniff, .goScratch, .scratch, .stalk, .wiggle, .goEat, .eat]

    // MARK: - Setup

    func makeView() -> ARView {
        if let v = arView { return v }
        let v = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        arView = v
        v.renderOptions.insert(.disableMotionBlur)
        v.scene.addAnchor(worldAnchor)
        worldAnchor.addChild(floorRoot)
        setupOverlays(v)
        let touch = UILongPressGestureRecognizer(target: self, action: #selector(onTouch(_:)))
        touch.minimumPressDuration = 0
        touch.cancelsTouchesInView = false
        v.addGestureRecognizer(touch)
        buildCat()
        updateSub = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in
            self?.update(dt: Float(e.deltaTime))
        }
        startSession()
        return v
    }

    private func startSession() {
        guard let v = arView else { return }
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal]
        config.environmentTexturing = .automatic
        // Lets your real hand pass in front of the cat and hide it, like a real object.
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        }
        v.session.delegate = self
        v.session.run(config, options: [.resetTracking, .removeExistingAnchors])
    }

    private func setupOverlays(_ v: ARView) {
        let coach = ARCoachingOverlayView()
        coach.session = v.session
        coach.goal = .horizontalPlane
        coach.activatesAutomatically = true
        coach.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        coach.frame = v.bounds
        v.addSubview(coach)

        bubble.backgroundColor = UIColor(hex: 0xfffaf0)
        bubble.layer.cornerRadius = 14
        bubble.layer.masksToBounds = true
        bubble.isHidden = true
        v.addSubview(bubble)

        arrow.tintColor = UIColor(hex: 0xd2553a)
        arrow.frame = CGRect(x: 0, y: 0, width: 46, height: 46)
        arrow.isHidden = true
        v.addSubview(arrow)

        ring.frame = CGRect(x: 0, y: 0, width: 56, height: 56)
        ring.layer.cornerRadius = 28
        ring.layer.borderWidth = 3
        ring.layer.borderColor = UIColor.white.withAlphaComponent(0.7).cgColor
        ring.isHidden = true
        ring.isUserInteractionEnabled = false
        v.addSubview(ring)
    }

    private func buildCat() {
        model?.root.removeFromParent()
        model?.shadow.removeFromParent()
        leash?.setVisible(false)
        let m = CatModel(coat: coat)
        floorRoot.addChild(m.root)
        floorRoot.addChild(m.shadow)
        model = m
        if leash == nil { leash = Leash(parent: floorRoot, color: UIColor(hex: catKey == "willow" ? 0xefb7d3 : 0xd2553a)) }
        leash?.setVisible(started)
        m.root.isEnabled = placed
        m.shadow.isEnabled = placed
    }

    // MARK: - UI actions

    func chooseCat(_ key: String) {
        guard key != catKey else { return }
        catKey = key
        leash?.setVisible(false)
        leash = nil
        rebuildLeashAndCat()
        synth.meow(short: true, pitch: coat.voice)
        setState(.lookback, 2.5)
    }

    private func rebuildLeashAndCat() {
        // remove old leash entities by rebuilding the floor root's leash
        let kids = Array(floorRoot.children)
        for child in kids where child !== model?.root && child !== model?.shadow {
            if !items.contains(where: { $0.entity === child || $0.shadow === child }) { child.removeFromParent() }
        }
        buildCat()
    }

    func startWalk() {
        trustF = 60; annoy = 0; distF = 0; treatsN = 8; momentsN = 0; full = 0; petBonus = 0; tips = []
        treatRegen = 0; askTimer = rnd(22, 35); scratchCd = 5; petCd = 0; focus = nil
        ended = false
        started = true
        leash?.len = 1.7
        leash?.setLocked(false); locked = false
        if placed { placeCatInFront(distance: 1.3) }
        leash?.setVisible(true)
        setState(.sit, 1.5)
        hapLight.prepare(); hapHeavy.prepare()
        tip("start", placed ? "Hold your other hand out in a fist. The leash clips to it." : "Point at the floor and move the phone slowly.")
        publishHUD(force: true)
    }

    func endWalk(reason: String) {
        guard started else { return }
        started = false
        synth.purr(false)
        leash?.setVisible(false)
        let d = Int(distF)
        let n = coat.name
        if reason == "trust" {
            endTitle = "\(n) is done"
            endText = "She sat down and refused to go another step. Fewer yanks, more following, and treats when she asks."
        } else {
            endTitle = "Nice walk with \(n)"
            endText = "You covered \(d) m together."
        }
        if d > best { best = d; UserDefaults.standard.set(d, forKey: "leashwalk.best") }
        distance = d; moments = momentsN; trust = Int(trustF)
        ended = true
        setState(.sit, 2)
    }

    func backToMenu() { ended = false }

    func recenter() {
        if placed { placeCatInFront(distance: 1.3) } else { say("Point at the floor first.") }
    }

    func setSound(_ on: Bool) { soundOn = on; synth.enabled = on; if !on { synth.purr(false) } }

    func reelDown() { reelHeld = true; reelDownT = 0 }
    func reelUp() {
        if reelHeld && reelDownT < 0.35 {
            let l = !(leash?.locked ?? false)
            leash?.setLocked(l); locked = l
            say(l ? "Reel locked. The leash stays this length." : "Reel free. It lets out line and winds back in.")
        }
        reelHeld = false
    }

    func tossTreat() {
        guard started, placed else { return }
        if treatsN <= 0 { say("Out of treats. One refills every 20 seconds."); return }
        treatsN -= 1
        let f = SIMD3<Float>(sin(yaw), 0, cos(yaw))
        let tgt = SIMD3<Float>(cx + f.x * 0.25, 0.009, cz + f.z * 0.25)
        let start = handPos
        let tt: Float = 0.65
        let it = ItemFactory.make(.treat, at: start, parent: floorRoot)
        it.vel = SIMD3<Float>((tgt.x - start.x) / tt, (tgt.y - start.y) / tt + 0.5 * 9.8 * tt, (tgt.z - start.z) / tt)
        items.append(it)
        synth.blip()
        publishHUD(force: true)
    }

    @objc private func onTouch(_ g: UILongPressGestureRecognizer) {
        let p = g.location(in: g.view)
        switch g.state {
        case .began:
            touching = true; touchPoint = p; lastPetSample = CACurrentMediaTime()
        case .changed:
            let now = CACurrentMediaTime(), dtp = max(0.016, now - lastPetSample)
            let sp = Float(hypot(p.x - touchPoint.x, p.y - touchPoint.y) / CGFloat(dtp))
            if !handRecentlyTracked { petSpeed = lerpf(petSpeed, sp, 0.35); petScreen = p }
            touchPoint = p; lastPetSample = now
        default:
            touching = false
        }
    }

    private var handRecentlyTracked: Bool { time - lastHandT < 0.6 }

    // MARK: - ARSessionDelegate

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        frameCount += 1
        guard started, !handBusy, frameCount % 2 == 0, let v = arView else { return }
        let size = v.bounds.size
        guard size.width > 0 else { return }
        handBusy = true
        let buffer = frame.capturedImage
        let tf = frame.displayTransform(for: .portrait, viewportSize: size)
        visionQueue.async { [weak self] in
            let req = VNDetectHumanHandPoseRequest()
            req.maximumHandCount = 2
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
            var readings: [HandReading] = []
            if (try? handler.perform([req])) != nil, let results = req.results {
                for obs in results {
                    guard let pts = try? obs.recognizedPoints(.all) else { continue }
                    func sp(_ j: VNHumanHandPoseObservation.JointName) -> CGPoint? {
                        guard let rp = pts[j], rp.confidence > 0.3 else { return nil }
                        let n = CGPoint(x: rp.location.x, y: 1 - rp.location.y).applying(tf)
                        return CGPoint(x: n.x * size.width, y: n.y * size.height)
                    }
                    guard let w = sp(.wrist), let m = sp(.middleMCP) else { continue }
                    let palmJ: [VNHumanHandPoseObservation.JointName] = [.wrist, .indexMCP, .middleMCP, .ringMCP, .littleMCP]
                    let palm = palmJ.compactMap { sp($0) }
                    let cxp = palm.map { $0.x }.reduce(0, +) / CGFloat(max(1, palm.count))
                    let cyp = palm.map { $0.y }.reduce(0, +) / CGFloat(max(1, palm.count))
                    let hsz = max(1, hypot(m.x - w.x, m.y - w.y))
                    let tipsJ: [VNHumanHandPoseObservation.JointName] = [.indexTip, .middleTip, .ringTip, .littleTip]
                    let tips = tipsJ.compactMap { sp($0) }
                    guard !tips.isEmpty else { continue }
                    let open = tips.map { Float(hypot($0.x - w.x, $0.y - w.y) / hsz) }.reduce(0, +) / Float(tips.count)
                    readings.append(HandReading(center: CGPoint(x: cxp, y: cyp), size: hsz, open: open))
                }
            }
            let found = readings
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.handBusy = false
                self.applyHands(found)
            }
        }
    }

    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) { refineFloor(anchors) }
    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) { refineFloor(anchors) }

    private func refineFloor(_ anchors: [ARAnchor]) {
        guard placed else { return }
        for a in anchors {
            guard let p = a as? ARPlaneAnchor, p.alignment == .horizontal else { continue }
            let y = p.transform.columns.3.y
            let area = p.planeExtent.width * p.planeExtent.height
            guard camWorld.y - y > 0.5, area > 0.4 else { continue }
            if abs(y - floorY) < 0.15 {
                floorY = lerpf(floorY, y, 0.5)
            } else if y < floorY - 0.15 {
                floorY = y        // found a lower, real floor (we first landed on a table or step)
            }
            floorRoot.position = SIMD3<Float>(0, floorY, 0)
        }
    }

    private func applyHands(_ hands: [HandReading]) {
        guard let v = arView, !hands.isEmpty else { return }
        lastHandT = time
        guard let lh = hands.min(by: { $0.open < $1.open }) else { return }
        if lh.open < 1.38 { grip = .fist } else if lh.open > 1.62 { grip = .open } else if grip == .none { grip = .fist }
        let d = clampf(0.085 * focal / Float(lh.size) / 1.08, 0.2, 0.85)
        handDepth = lerpf(handDepth, d, 0.3)
        if handScreen.x < 0 { handScreen = lh.center }
        handScreen = CGPoint(x: handScreen.x + (lh.center.x - handScreen.x) * 0.55, y: handScreen.y + (lh.center.y - handScreen.y) * 0.55)
        if let r = v.ray(through: handScreen) {
            let w = r.origin + r.direction * handDepth
            handLocal = (camM.inverse * SIMD4<Float>(w.x, w.y, w.z, 1)).xyz
        }
        if let ph = hands.max(by: { $0.open < $1.open }), ph.open > 1.55 {
            let now = CACurrentMediaTime(), dtp = max(0.016, now - lastPetSample)
            let sp = Float(hypot(ph.center.x - petScreen.x, ph.center.y - petScreen.y) / CGFloat(dtp))
            petSpeed = lerpf(petSpeed, sp, 0.3)
            petScreen = ph.center
            lastPetSample = now
            petOpen = true
        } else {
            petOpen = false
        }
    }

    // MARK: - Frame update

    private func update(dt rawDt: Float) {
        guard let v = arView, let m = model else { return }
        let dt = min(0.05, max(0.001, rawDt))
        time += dt
        let ct = v.cameraTransform
        camM = ct.matrix
        camWorld = ct.translation
        camPos = SIMD3<Float>(camWorld.x, camWorld.y - floorY, camWorld.z)
        focal = estimateFocal(v)

        if !placed { tryPlace(v); updateOverlays(v, dt: dt); return }

        // player movement (real walking, tracked by ARKit)
        if let pc = prevCamPos {
            let dx = camPos.x - pc.x, dz = camPos.z - pc.z, d = len2(dx, dz)
            if started && d < 0.5 {
                distF += d
                if d > 0.0008 { lastMoveT = time }
                if d > 0.0005 {
                    let mv = SIMD2<Float>(dx / d, dz / d)
                    if pulling > 0.3 && simd_dot(mv, pullDir) > 0.4 { trustF += 1.4 * d; pullT = max(0, pullT - d * 2) }
                    else if [.explore, .trot, .follow, .goSniff, .goScratch].contains(state) { trustF += 0.5 * d }
                }
            }
        }
        prevCamPos = camPos

        // hand position: tracked hand, else finger, else last known spot relative to the phone
        if !handRecentlyTracked && touching {
            if let r = v.ray(through: touchPoint) {
                let w = r.origin + r.direction * 0.45
                handLocal = (camM.inverse * SIMD4<Float>(w.x, w.y, w.z, 1)).xyz
            }
        }
        let hw = (camM * SIMD4<Float>(handLocal.x, handLocal.y, handLocal.z, 1)).xyz
        handPrev = handPos
        handPos = SIMD3<Float>(hw.x, hw.y - floorY, hw.z)
        handVel = handVel + ((handPos - handPrev) / dt - handVel) * 0.3

        if started {
            treatRegen += dt
            if treatRegen > 20 { treatRegen = 0; if treatsN < 10 { treatsN += 1 } }
            full = max(0, full - dt / 35)
            annoy = clampf(annoy - dt * 0.02, 0, 1)
        }

        catAI(dt)
        if started { petCheck(v, dt) }
        physics(dt)
        if started && trustF <= 0 { endWalk(reason: "trust") }
        if started { spawner(dt) }
        updateItems(dt)

        // animate
        let tp = Pose.forState(state)
        pose.blend(to: tp, 1 - exp(-6 * dt))
        phase += dt * abs(spd) / 0.3 * 2 * .pi
        blinkT -= dt
        if blinkT < 0 { blink = 0; blinkT = rnd(2, 5) }
        blink = min(1, blink + dt * 8)
        if state == .lookback { lookT += dt }
        m.root.position = SIMD3<Float>(cx, 0, cz)
        m.root.orientation = qy(yaw)
        m.animate(pose: pose, state: state, stateT: st, time: time, dt: dt, speed: abs(spd), phase: phase,
                  blinkOpen: blink, lookT: lookT, camWorld: camWorld)
        m.shadow.position = SIMD3<Float>(cx + sin(yaw) * 0.02, 0.003, cz + cos(yaw) * 0.02)
        m.shadow.orientation = qy(yaw)
        m.shadow.scale = SIMD3<Float>(1 + sin(pose.roll) * 0.5, 1, 1)

        // leash
        if started, let l = leash {
            let ringP = m.ring.position(relativeTo: floorRoot)
            if !l.initialized { l.reset(handPos, ringP) }
            l.step(dt / 2, handPos, ringP)
            l.step(dt / 2, handPos, ringP)
            l.render()
        }
        updateOverlays(v, dt: dt)
        publishHUD(force: false)
    }

    private func estimateFocal(_ v: ARView) -> Float {
        let c = CGPoint(x: v.bounds.midX, y: v.bounds.midY)
        guard let r1 = v.ray(through: c), let r2 = v.ray(through: CGPoint(x: c.x, y: c.y + 100)) else { return focal }
        let a = acos(clampf(simd_dot(normalize(r1.direction), normalize(r2.direction)), -1, 1))
        return a > 1e-4 ? 100 / tan(a) : focal
    }

    private func flatForward() -> SIMD2<Float> {
        let f = -camM.columns.2
        let v = SIMD2<Float>(f.x, f.z)
        let l = simd_length(v)
        return l > 1e-3 ? v / l : SIMD2<Float>(0, -1)
    }

    private func tryPlace(_ v: ARView) {
        guard v.bounds.width > 0 else { return }
        let c = CGPoint(x: v.bounds.midX, y: v.bounds.midY * 1.15)
        guard let hit = v.raycast(from: c, allowing: .estimatedPlane, alignment: .horizontal).first else { return }
        let p = hit.worldTransform.columns.3
        guard camWorld.y - p.y > 0.4 else { return }
        floorY = p.y
        floorRoot.position = SIMD3<Float>(0, floorY, 0)
        camPos = SIMD3<Float>(camWorld.x, camWorld.y - floorY, camWorld.z)
        prevCamPos = camPos
        placed = true
        placeCatInFront(distance: 1.3)
        model?.root.isEnabled = true
        model?.shadow.isEnabled = true
        synth.meow(short: true, pitch: coat.voice)
        if started { tip("start", "Hold your other hand out in a fist. The leash clips to it.") }
    }

    private func placeCatInFront(distance: Float) {
        let f = flatForward()
        cx = camPos.x + f.x * distance
        cz = camPos.z + f.y * distance
        yaw = atan2(f.x, f.y)
        spd = 0; want = 0
        leash?.initialized = false
    }

    // MARK: - Cat AI

    private func setState(_ s: CatState, _ d: Float = 3) {
        state = s; st = 0; dur = d
        switch s {
        case .ask:
            showBubble("fish.fill", "mrrp?", 3)
            synth.meow(short: false, pitch: coat.voice)
        case .flop:
            if started { showBubble("zzz", "", 1.5) }
        case .plant:
            showBubble("exclamationmark", "", 1.4)
        case .lookback:
            lookT = 0
        default: break
        }
    }

    private func nearest(_ t: ItemType, _ r: Float) -> Item? {
        var best: Item?
        var bd = r
        for it in items where it.type == t && !it.gone {
            let d = len2(it.pos.x - cx, it.pos.z - cz)
            if d < bd { bd = d; best = it }
        }
        return best
    }

    private func nextState() {
        if !started {
            let r = Float.random(in: 0..<1)
            if r < 0.3 { setState(.sit, rnd(3, 5)) }
            else if r < 0.5 { setState(.loaf, rnd(4, 6)) }
            else if r < 0.65 { setState(.stretch, 2.4) }
            else if r < 0.85 { setState(.lookback, 2.5) }
            else { setState(.proud, 3) }
            return
        }
        if askTimer <= 0 { askTimer = rnd(40, 65); setState(.ask, 11); return }
        if annoy > 0.6 && chance(0.45) { setState(.flop, rnd(4, 8)); return }
        if let bf = nearest(.butterfly, 3.6), !bf.flee, chance(0.6) { focus = bf; setState(.stalk, 9); return }
        if let post = nearest(.stump, 5), scratchCd <= 0, chance(0.65) { focus = post; setState(.goScratch, 12); return }
        if let fl = nearest(.flower, 4.5), !fl.sniffed, chance(0.6) { focus = fl; setState(.goSniff, 10); return }
        let r = Float.random(in: 0..<1)
        if r < 0.08 { setState(.stretch, 2.4); return }
        if r < 0.15 { setState(.sit, rnd(2, 4)); return }
        if r < 0.22 { setState(.lookback, 2.4); return }
        if r < 0.26 + annoy * 0.2 { setState(.flop, rnd(3, 7)); return }
        if r < 0.3 { setState(.loaf, rnd(3, 6)); return }
        let f = flatForward()
        let base = atan2(f.x, f.y) + rnd(-1.1, 1.1)
        let d = rnd(1.6, 4.0)
        target = SIMD2<Float>(cx + sin(base) * d, cz + cos(base) * d)
        setState(chance(0.25) ? .trot : .explore, rnd(5, 9))
    }

    @discardableResult
    private func moveTo(_ px: Float, _ pz: Float, _ speed: Float, _ stop: Float, _ dt: Float) -> Float {
        let dx = px - cx, dz = pz - cz, d = len2(dx, dz)
        if d <= stop { want = 0; return d }
        let dy = angDiff(yaw, atan2(dx, dz))
        yaw += clampf(dy, -4 * dt, 4 * dt)
        want = speed * clampf(cos(dy) * 1.4 - 0.2, 0, 1) * clampf((d - stop) / 0.25, 0.3, 1)
        return d
    }

    private func face(_ px: Float, _ pz: Float, _ dt: Float) {
        let dy = angDiff(yaw, atan2(px - cx, pz - cz))
        yaw += clampf(dy, -3 * dt, 3 * dt)
        want = 0
    }

    private func moment(_ txt: String) {
        guard started else { return }
        momentsN += 1
        trustF += 2
        say("\(coat.name) \(txt).")
    }

    private func catAI(_ dt: Float) {
        st += dt
        if started { askTimer -= dt }
        scratchCd -= dt; petCd -= dt
        if focusStates.contains(state) && (focus == nil || focus?.gone == true) { focus = nil; nextState(); return }
        let fp = focus?.pos ?? SIMD3<Float>(cx, 0, cz)
        switch state {
        case .explore, .trot:
            let d = moveTo(target.x, target.y, state == .trot ? 1.05 : 0.42, 0.12, dt)
            if d < 0.15 || st > dur { nextState() }
        case .follow:
            let f = flatForward()
            moveTo(handPos.x + f.x * 0.2, handPos.z + f.y * 0.2, 1.25, 0.55, dt)
            if time - lastMoveT > 2.2 && st > 1.5 { nextState() }
        case .goSniff:
            let d = moveTo(fp.x, fp.z, 0.45, 0.2, dt)
            if d < 0.23 { setState(.sniff, rnd(2.5, 4)) } else if st > dur { nextState() }
        case .sniff:
            face(fp.x, fp.z, dt)
            if st > dur { focus?.sniffed = true; moment("sniffed a flower"); nextState() }
        case .goScratch:
            let d = moveTo(fp.x, fp.z, 0.5, 0.3, dt)
            if d < 0.34 { setState(.scratch, rnd(2.6, 4)) } else if st > dur { nextState() }
        case .scratch:
            face(fp.x, fp.z, dt)
            if chance(dt * 3) { synth.scratch() }
            if st > dur { scratchCd = rnd(35, 50); moment("scratched a stump"); setState(.stretch, 2.4) }
        case .goEat:
            let d = moveTo(fp.x, fp.z, 0.75, 0.13, dt)
            if d < 0.17 { setState(.eat, 2.2) } else if st > 8 { nextState() }
        case .eat:
            face(fp.x, fp.z, dt)
            if chance(dt * 4) { synth.crunch() }
            if st > dur { finishTreat() }
        case .stalk:
            let d = moveTo(fp.x, fp.z, 0.22, 1.15, dt)
            if d < 1.25 { setState(.wiggle, rnd(0.9, 1.6)) } else if st > dur || focus?.flee == true { nextState() }
        case .wiggle:
            face(fp.x, fp.z, dt)
            if st > dur { target = SIMD2<Float>(fp.x, fp.z); setState(.pounce, 0.6) }
        case .pounce:
            moveTo(target.x, target.y, 3.0, 0.05, dt)
            if let f = focus, len2(f.pos.x - cx, f.pos.z - cz) < 0.9 { f.flee = true }
            if st > dur {
                if focus != nil { moment("chased a butterfly"); trustF += 4 }
                focus = nil
                setState(.proud, 2)
            }
        case .ask:
            face(camPos.x, camPos.z, dt)
            meowT += dt
            if meowT > 2.7 {
                meowT = 0
                synth.meow(short: chance(0.5), pitch: coat.voice)
                showBubble("fish.fill", ["mrrp?", "mew", "mrrrow"].randomElement() ?? "mew", 2.2)
            }
            if st > dur {
                if started { trustF -= 6; annoy += 0.25; say("\(coat.name) gave up on that treat.") }
                setState(.plant, 3)
            }
        case .lookback:
            want = 0
            if st > dur { if started { trustF += 2; showBubble("heart.fill", "", 1.2) }; nextState() }
        case .pet:
            want = 0
            if !petting {
                petIdle += dt
                if petIdle > 1.4 { synth.purr(false); setState(.loaf, rnd(1.5, 3)) }
            } else { petIdle = 0 }
        case .swat:
            want = 0
            if st > dur { setState(.sit, 1.6) }
        case .flop:
            want = 0
            if (st > dur && slack > 0.05) || st > dur + 5 { nextState() }
        default:
            want = 0
            if st > dur { nextState() }
        }
    }

    private func finishTreat() {
        if let it = focus { ItemFactory.remove(it) }
        focus = nil
        full += 1
        if wasAsking { trustF += 12; moment("got the treat she asked for"); showBubble("heart.fill", "", 1.6) }
        else { trustF += 4; showBubble("heart.fill", "", 1.1) }
        wasAsking = false
        annoy = max(0, annoy - 0.2)
        setState(chance(0.5) ? .sit : .lookback, 2.2)
    }

    private func treatLanded(_ it: Item) {
        guard started, ![.pounce, .eat, .goEat].contains(state) else { return }
        if full >= 4 {
            showBubble("minus", "full", 1.6)
            say("\(coat.name) sniffs it. She's had enough treats for now.")
            return
        }
        wasAsking = state == .ask
        focus = it
        if state == .pet { synth.purr(false) }
        setState(.goEat, 8)
    }

    // MARK: - Petting

    private func petCheck(_ v: ARView, _ dt: Float) {
        petting = false
        let center = SIMD3<Float>(cx, 0.2 * coat.scale + floorY, cz)
        guard let c = v.project(center) else { return }
        let dist = max(0.3, simd_length(center - camWorld))
        let rad = CGFloat(0.24 * focal / dist)
        let over = hypot(petScreen.x - c.x, petScreen.y - c.y) < rad
        let active = handRecentlyTracked ? (petOpen && over && petSpeed > 45) : (touching && over && petSpeed > 45)
        petSpeed *= pow(0.02, dt)
        if !active || petCd > 0 || [.pounce, .eat, .goEat, .swat].contains(state) { return }
        petting = true
        if state != .pet {
            setState(.pet, 99)
            petT = 0; petIdle = 0; petLimit = rnd(6, 10)
            synth.purr(true)
            tip("pet", "Purring. Cats like it short and sweet.")
        }
        petT += dt
        if petBonus < 25 { trustF += 4 * dt; petBonus += 4 * dt }
        if petT > petLimit {
            synth.purr(false)
            petCd = 6; annoy += 0.2; trustF -= 3
            say("Swat! \(coat.name) was done being petted.")
            showBubble("exclamationmark", "", 1.2)
            synth.meow(short: true, pitch: coat.voice)
            hapLight.impactOccurred()
            setState(.swat, 0.7)
        }
    }

    // MARK: - Leash physics & constraints

    private func physics(_ dt: Float) {
        guard let l = leash else { return }
        let ringY = 0.35 * coat.scale
        let dy = max(0, handPos.y - ringY)
        if reelHeld {
            reelDownT += dt
            if reelDownT > 0.35 { l.len = max(max(minLen, dy + 0.12), l.len - 0.9 * dt) }
        }
        func R() -> Float { (max(l.len * l.len - dy * dy, 0.04)).squareRoot() }
        pulling = max(0, pulling - dt * 2)

        if started {
            // 1) the person (walking, hand, reel) pulls the cat
            let dx = cx - handPos.x, dz = cz - handPos.z, d = len2(dx, dz)
            if d > R() {
                let over = d - R()
                if !l.locked && !reelHeld && l.len < maxLen {
                    l.len = min(maxLen, l.len + over * 1.02)
                } else {
                    let ov = max(0, d - R())
                    cx -= dx / d * ov; cz -= dz / d * ov
                    if resistStates.contains(state) {
                        dragAcc += ov; trustF -= ov * 5; annoy += ov * 0.25
                        if dragAcc > 0.35 {
                            dragAcc = 0
                            if state == .pet { synth.purr(false) }
                            if annoy > 0.5 && state != .flop {
                                setState(.flop, rnd(4, 7)); say("\(coat.name) flopped. Give her slack and wait.")
                            } else if state != .flop && state != .plant {
                                setState(.plant, 2.5); tip("drag", "Dragging her makes her plant. Give her a second.")
                            }
                        }
                    } else if [.explore, .trot, .goSniff, .goScratch, .stalk].contains(state) {
                        dragAcc += ov
                        if dragAcc > 0.3 { dragAcc = 0; setState(.follow, 6) }
                    }
                }
            } else { dragAcc = max(0, dragAcc - dt * 0.2) }
        }

        // 2) the cat moves, and pulls when the leash runs out
        let acc: Float = state == .pounce ? 20 : 3
        spd += clampf(want - spd, -acc * dt * 2, acc * dt)
        var nx = cx + sin(yaw) * spd * dt
        var nz = cz + cos(yaw) * spd * dt
        if started {
            let dx = nx - handPos.x, dz = nz - handPos.z, d = len2(dx, dz)
            if d > R() && !l.locked && !reelHeld && l.len < maxLen { l.len = min(maxLen, l.len + (d - R()) * 1.02) }
            if d > R() {
                let r = R()
                nx = handPos.x + dx / d * r; nz = handPos.z + dz / d * r
                pulling = 1; pullDir = SIMD2<Float>(dx / d, dz / d); pullT += dt
                if chance(dt * 2) { hapLight.impactOccurred(intensity: 0.6) }
                tip("pull", "\(coat.name) wants to go that way. Walk with her.")
                if pullT > 4.5 {
                    pullT = 0; annoy += 0.15
                    let r2 = Float.random(in: 0..<1)
                    if r2 < 0.45 { setState(.plant, 2.5); trustF -= 3 } else if r2 < 0.7 { setState(.flop, rnd(3, 6)) } else { nextState() }
                }
            } else { pullT = max(0, pullT - dt * 0.5) }

            // reel winds in slack when free
            let dist3 = simd_length(SIMD3<Float>(nx, ringY, nz) - handPos)
            slack = l.len - dist3
            if !l.locked && !reelHeld && slack > 0.06 { l.len = max(max(minLen, dist3 + 0.05), l.len - 1.6 * dt) }

            // keep the cat out from under your feet
            let pd = len2(nx - camPos.x, nz - camPos.z)
            if pd < 0.42 && pd > 1e-4 { nx = camPos.x + (nx - camPos.x) / pd * 0.42; nz = camPos.z + (nz - camPos.z) / pd * 0.42 }

            // yank detection: fast hand motion away from the cat while taut
            yankCd -= dt
            if slack < 0.03 && yankCd <= 0 {
                var away = SIMD2<Float>(handPos.x - cx, handPos.z - cz)
                let al = simd_length(away)
                if al > 1e-3 { away /= al }
                let sp = simd_dot(away, SIMD2<Float>(handVel.x, handVel.z))
                if sp > 1.8 {
                    yankCd = 1.2; trustF -= 8; annoy += 0.3
                    hapHeavy.impactOccurred()
                    say("Yank! Ease off the leash.")
                    if state == .pet { synth.purr(false) }
                    setState(annoy > 0.5 ? .flop : .plant, rnd(2.5, 4))
                }
            }
        }
        cx = nx; cz = nz
    }

    // MARK: - Items

    private func spawner(_ dt: Float) {
        spawnT -= dt
        if spawnT > 0 { return }
        spawnT = 1
        for it in items where !it.gone && it.type != .treat && len2(it.pos.x - camPos.x, it.pos.z - camPos.z) > 11 { ItemFactory.remove(it) }
        items.removeAll { $0.gone }
        func count(_ t: ItemType) -> Int { items.filter { $0.type == t && !$0.flee }.count }
        let f = flatForward()
        let fa = atan2(f.x, f.y)
        func place(_ d0: Float, _ d1: Float) -> SIMD3<Float>? {
            for _ in 0..<8 {
                let a = fa + rnd(-1.25, 1.25), d = rnd(d0, d1)
                let p = SIMD3<Float>(camPos.x + sin(a) * d, 0, camPos.z + cos(a) * d)
                if len2(p.x - cx, p.z - cz) > 0.9 && items.allSatisfy({ $0.gone || len2($0.pos.x - p.x, $0.pos.z - p.z) > 0.6 }) { return p }
            }
            return nil
        }
        if count(.flower) < 5, let p = place(1.8, 6.5) { items.append(ItemFactory.make(.flower, at: p, parent: floorRoot)) }
        if count(.stump) < 1, let p = place(2.8, 6) { items.append(ItemFactory.make(.stump, at: p, parent: floorRoot)) }
        if count(.butterfly) < 2, chance(0.5), var p = place(2, 6) { p.y = 0.4; items.append(ItemFactory.make(.butterfly, at: p, parent: floorRoot)) }
    }

    private func updateItems(_ dt: Float) {
        for it in items where !it.gone {
            it.age += dt
            switch it.type {
            case .butterfly:
                if it.flee {
                    it.vel.y = lerpf(it.vel.y, 1.0, dt)
                    it.vel.x = lerpf(it.vel.x, sin(it.ph) * 1.3, dt)
                    it.vel.z = lerpf(it.vel.z, cos(it.ph) * 1.3, dt)
                    it.pos += it.vel * dt
                    it.fleeT += dt
                    if it.fleeT > 4 { ItemFactory.remove(it); continue }
                } else {
                    it.home.x += sin(it.age * 0.3 + it.ph) * 0.15 * dt
                    it.home.z += cos(it.age * 0.23 + it.ph) * 0.15 * dt
                    it.pos = SIMD3<Float>(it.home.x + sin(it.age * 0.9 + it.ph) * 0.45,
                                          0.32 + sin(it.age * 2.2) * 0.12 + sin(it.age * 5.1) * 0.03,
                                          it.home.z + cos(it.age * 0.7 + it.ph) * 0.45)
                    if len2(it.pos.x - cx, it.pos.z - cz) < 0.45 && state != .stalk && state != .wiggle { it.flee = true }
                }
                let mv = it.pos - it.entity.position
                if simd_length(mv) > 1e-5 { it.entity.orientation = qy(atan2(mv.x, mv.z)) }
                it.entity.position = it.pos
                let fl = sin(it.age * 28)
                it.wingL?.orientation = qz(fl)
                it.wingR?.orientation = qz(-fl)
                it.shadow?.position = SIMD3<Float>(it.pos.x, 0.003, it.pos.z)
            case .treat:
                if !it.landed {
                    it.vel.y -= 9.8 * dt
                    it.pos += it.vel * dt
                    if it.pos.y <= 0.009 { it.pos.y = 0.009; it.landed = true; it.vel = SIMD3<Float>(0, 0, 0); treatLanded(it) }
                    it.entity.orientation = qy(it.age * 8)
                }
                it.entity.position = it.pos
                it.shadow?.position = SIMD3<Float>(it.pos.x, 0.003, it.pos.z)
                if it.landed && it.age > 14 && focus !== it { ItemFactory.remove(it) }
            case .flower:
                it.head?.orientation = qz(sin(time * 1.3 + it.ph) * 0.08)
            case .stump:
                break
            }
        }
    }

    // MARK: - Overlays & HUD

    private func showBubble(_ symbol: String?, _ text: String, _ d: Float) {
        let s = NSMutableAttributedString()
        if let sym = symbol, let img = UIImage(systemName: sym)?.withTintColor(UIColor(hex: 0xd2553a), renderingMode: .alwaysOriginal) {
            let a = NSTextAttachment()
            a.image = img
            s.append(NSAttributedString(attachment: a))
            if !text.isEmpty { s.append(NSAttributedString(string: " ")) }
        }
        s.append(NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 17, weight: .heavy),
                                                               .foregroundColor: UIColor(hex: 0x2a1f17)]))
        bubble.attributedText = s
        bubble.bounds = CGRect(origin: .zero, size: bubble.intrinsicContentSize)
        bubbleT = d
    }

    private func updateOverlays(_ v: ARView, dt: Float) {
        guard let m = model else { return }
        bubbleT -= dt
        if bubbleT > 0 && placed, let p = v.project(m.head.position(relativeTo: nil) + SIMD3<Float>(0, 0.17, 0)) {
            bubble.center = CGPoint(x: p.x, y: p.y - bubble.bounds.height / 2)
            bubble.isHidden = false
        } else { bubble.isHidden = true }

        if msgT > 0 { msgT -= dt; if msgT <= 0 { message = "" } }

        // edge arrow when the cat is off screen
        if started && placed {
            let cw = SIMD3<Float>(cx, 0.15 + floorY, cz)
            let local = (camM.inverse * SIMD4<Float>(cw.x, cw.y, cw.z, 1)).xyz
            let W = v.bounds.width, H = v.bounds.height
            var off = local.z > 0
            var sp = CGPoint(x: W / 2, y: H / 2)
            if !off, let p = v.project(cw) { sp = p; off = p.x < 0 || p.x > W || p.y < 0 || p.y > H }
            if off {
                var dx = CGFloat(local.x), dy = CGFloat(-local.y)
                if local.z <= 0 { dx = sp.x - W / 2; dy = sp.y - H / 2 }
                let a = atan2(dy, dx)
                let mm = min((W / 2 - 40) / max(abs(cos(a)), 0.001), (H / 2 - 110) / max(abs(sin(a)), 0.001))
                arrow.center = CGPoint(x: W / 2 + cos(a) * mm, y: H / 2 + sin(a) * mm)
                arrow.transform = CGAffineTransform(rotationAngle: a)
                arrow.isHidden = false
            } else { arrow.isHidden = true }
        } else { arrow.isHidden = true }

        if started && handRecentlyTracked {
            ring.center = handScreen
            ring.layer.borderColor = (grip == .fist ? UIColor(hex: 0x7fd36b) : UIColor(hex: 0x7fb8e8)).cgColor
            ring.isHidden = false
        } else { ring.isHidden = true }
    }

    private func say(_ s: String) { message = s; msgT = 3.2 }
    private func tip(_ key: String, _ s: String) {
        guard started, !tips.contains(key) else { return }
        tips.insert(key)
        say(s)
    }

    private func publishHUD(force: Bool) {
        hudT -= 1 / 60
        if !force && hudT > 0 { return }
        hudT = 0.2
        trustF = clampf(trustF, 0, 100)
        let t = Int(trustF.rounded())
        if t != trust { trust = t }
        if treatsN != treats { treats = treatsN }
        let d = Int(distF)
        if d != distance { distance = d }
        if momentsN != moments { moments = momentsN }
        let tracked = handRecentlyTracked
        if tracked != handTracked { handTracked = tracked }
        let hs = !tracked ? (touching ? "Finger is the leash hand" : "Hand: not seen") : (grip == .open ? "Hand open: pet her" : "Gripping the leash")
        if hs != handStatus { handStatus = hs }
    }
}
