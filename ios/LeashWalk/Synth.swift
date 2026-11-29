import AVFoundation

/// Tiny procedural synth: meows, purring, crunches, scratching. No audio files needed.
final class Synth {
    private let engine = AVAudioEngine()
    private var node: AVAudioSourceNode?
    private var sr: Float = 44100
    var enabled = true

    // Written on the main thread, read on the audio thread (benign races for simple floats).
    private var meowT: Float = 10, meowDur: Float = 0.6, meowBase: Float = 520
    private var purrLevel: Float = 0, purrTarget: Float = 0
    private var burstT: Float = 10, burstDur: Float = 0.06, burstVol: Float = 0
    private var ph: Float = 0, lfo: Float = 0, lp: Float = 0, prevN: Float = 0
    private var seed: UInt32 = 22222

    init() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        let outRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        sr = Float(outRate > 0 ? outRate : 44100)
        let fmt = AVAudioFormat(standardFormatWithSampleRate: Double(sr), channels: 1)
        let n = AVAudioSourceNode { [weak self] _, _, frameCount, ablPtr -> OSStatus in
            guard let self = self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
            for f in 0..<Int(frameCount) {
                let s = self.sample()
                for b in abl {
                    if let data = b.mData { data.assumingMemoryBound(to: Float.self)[f] = s }
                }
            }
            return noErr
        }
        node = n
        engine.attach(n)
        engine.connect(n, to: engine.mainMixerNode, format: fmt)
        try? engine.start()
    }

    private func noise() -> Float {
        seed = seed &* 1664525 &+ 1013904223
        return Float(seed >> 8) / Float(1 << 24) * 2 - 1
    }

    private func sample() -> Float {
        let dt = 1 / sr
        var out: Float = 0
        if meowT < meowDur {
            let u = meowT / meowDur
            let f = meowBase * (u < 0.35 ? lerpf(0.8, 1.35, u / 0.35) : lerpf(1.35, 0.85, (u - 0.35) / 0.65))
            ph += f * dt
            if ph > 1 { ph -= 1 }
            let a = 2 * Float.pi * ph
            let bright = sin(Float.pi * u)
            var v = sin(a) + (0.35 + 0.4 * bright) * sin(2 * a)
            v += 0.25 * bright * sin(3 * a) + 0.12 * sin(4 * a)
            let env = min(1, meowT / 0.05) * min(1, (meowDur - meowT) / 0.15)
            out += v * env * 0.16
            meowT += dt
        }
        purrLevel += (purrTarget - purrLevel) * 0.0004
        if purrLevel > 0.001 {
            lp += (noise() - lp) * 0.025
            lfo += 25 * dt
            if lfo > 1 { lfo -= 1 }
            out += lp * (0.5 + 0.5 * sin(2 * Float.pi * lfo)) * purrLevel * 2.8
        }
        if burstT < burstDur {
            let nn = noise()
            out += (nn - prevN) * burstVol * (1 - burstT / burstDur)
            prevN = nn
            burstT += dt
        }
        return max(-1, min(1, out))
    }

    func meow(short: Bool, pitch: Float) {
        guard enabled else { return }
        meowBase = (short ? 640 : 520) * pitch
        meowDur = short ? 0.32 : 0.68
        meowT = 0
    }
    func purr(_ on: Bool) { purrTarget = (on && enabled) ? 1 : 0 }
    func crunch() { guard enabled else { return }; burstDur = 0.06; burstVol = 0.3; burstT = 0 }
    func scratch() { guard enabled else { return }; burstDur = 0.09; burstVol = 0.14; burstT = 0 }
    func blip() { guard enabled else { return }; burstDur = 0.03; burstVol = 0.2; burstT = 0 }
}
