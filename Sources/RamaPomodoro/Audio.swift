import Foundation
import AVFoundation

// MARK: - Kinds

enum AmbientKind: String, CaseIterable, Identifiable {
    case off, rain, forest, pad, cafe, white, brown
    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "Off"
        case .rain: return "Rain"
        case .forest: return "Forest"
        case .pad: return "Warm pad"
        case .cafe: return "Cafe"
        case .white: return "White noise"
        case .brown: return "Brown noise"
        }
    }

    var blurb: String {
        switch self {
        case .off: return "No background sound"
        case .rain: return "Soft, low rainfall built from brown noise"
        case .forest: return "Airy canopy hush built from pink noise"
        case .pad: return "Slow, drifting chords for deep work"
        case .cafe: return "Muffled cafe ambience with gentle crowd noise"
        case .white: return "Flat frequency noise for blocking distractions"
        case .brown: return "Deep, low-frequency rumble for relaxation"
        }
    }
}

// MARK: - DSP

private struct Biquad {
    var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    var z1: Float = 0, z2: Float = 0

    mutating func process(_ x: Float) -> Float {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }

    mutating func lowpass(freq: Float, q: Float = 0.7071, sampleRate: Float) {
        let w = 2 * Float.pi * freq / sampleRate
        let c = cosf(w), alpha = sinf(w) / (2 * q)
        let a0 = 1 + alpha
        b0 = ((1 - c) / 2) / a0; b1 = (1 - c) / a0; b2 = b0
        a1 = (-2 * c) / a0; a2 = (1 - alpha) / a0
    }

    mutating func bandpass(freq: Float, q: Float, sampleRate: Float) {
        let w = 2 * Float.pi * freq / sampleRate
        let c = cosf(w), alpha = sinf(w) / (2 * q)
        let a0 = 1 + alpha
        b0 = alpha / a0; b1 = 0; b2 = -alpha / a0
        a1 = (-2 * c) / a0; a2 = (1 - alpha) / a0
    }
}

private struct NoiseChannel {
    var rng: UInt32
    var brown: Float = 0
    var p0: Float = 0, p1: Float = 0, p2: Float = 0, p3: Float = 0, p4: Float = 0, p5: Float = 0, p6: Float = 0
    var filter = Biquad()

    init(seed: UInt32) { rng = seed }

    mutating func white() -> Float {
        rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5          // xorshift32
        return Float(Int32(bitPattern: rng)) / 2_147_483_648.0
    }

    mutating func brownNoise() -> Float {
        brown = (brown + 0.02 * white()) / 1.02
        return brown * 3.5
    }

    mutating func pinkNoise() -> Float {                              // Paul Kellet's approximation
        let w = white()
        p0 = 0.99886 * p0 + w * 0.0555179
        p1 = 0.99332 * p1 + w * 0.0750759
        p2 = 0.969 * p2 + w * 0.153852
        p3 = 0.8665 * p3 + w * 0.3104856
        p4 = 0.55 * p4 + w * 0.5329522
        p5 = -0.7616 * p5 - w * 0.016898
        let out = (p0 + p1 + p2 + p3 + p4 + p5 + p6 + w * 0.5362) * 0.11
        p6 = w * 0.115926
        return out
    }
}

/// Real-time generator for every background sound (nothing is shipped as an audio file).
final class AmbientSynth {
    // Written from the main thread, read on the audio thread. Aligned scalar reads are fine here.
    var kind: AmbientKind = .off
    private var targetGain: Float = 0
    private var gainCoeff: Float = 0.0001
    private var gain: Float = 0
    private var sampleRate: Float = 44_100

    private var configured: AmbientKind = .off
    private var left = NoiseChannel(seed: 0x9E3779B9)
    private var right = NoiseChannel(seed: 0x85EBCA6B)
    private var time: Float = 0
    private var coefCounter = 0

    // Warm pad: 4 chord notes x 2 detuned triangle oscillators.
    private let padCount = 8
    private let phases = UnsafeMutablePointer<Float>.allocate(capacity: 8)
    private let incs = UnsafeMutablePointer<Float>.allocate(capacity: 8)
    private var padFilter = Biquad()

    // Cafe "voice" formant.
    private var formantPhase: Float = 0

    init() {
        phases.initialize(repeating: 0, count: 8)
        incs.initialize(repeating: 0, count: 8)
    }

    deinit {
        phases.deallocate()
        incs.deallocate()
    }

    func setSampleRate(_ sr: Float) { sampleRate = sr }

    func setTarget(_ value: Float, timeConstant: Float) {
        targetGain = value
        gainCoeff = 1 - expf(-1 / max(0.01, timeConstant * sampleRate))
    }

    private func configure() {
        configured = kind
        left = NoiseChannel(seed: left.rng)
        right = NoiseChannel(seed: right.rng)
        let sr = sampleRate
        switch kind {
        case .rain: left.filter.lowpass(freq: 1400, sampleRate: sr); right.filter.lowpass(freq: 1400, sampleRate: sr)
        case .brown: left.filter.lowpass(freq: 800, sampleRate: sr); right.filter.lowpass(freq: 800, sampleRate: sr)
        case .forest: left.filter.lowpass(freq: 3200, sampleRate: sr); right.filter.lowpass(freq: 3200, sampleRate: sr)
        case .white: left.filter.lowpass(freq: 4000, sampleRate: sr); right.filter.lowpass(freq: 4000, sampleRate: sr)
        case .cafe:
            left.filter.bandpass(freq: 1200, q: 1.5, sampleRate: sr)
            right.filter.bandpass(freq: 1200, q: 1.5, sampleRate: sr)
        case .pad:
            let notes: [Float] = [130.81, 164.81, 196.0, 246.94]
            var i = 0
            for f in notes {
                for cents in [Float(-6), Float(6)] {
                    incs[i] = f * powf(2, cents / 1200) / sr
                    phases[i] = 0
                    i += 1
                }
            }
            padFilter = Biquad()
            padFilter.lowpass(freq: 900, sampleRate: sr)
        case .off: break
        }
    }

    @inline(__always) private func triangle(_ phase: Float) -> Float {
        4 * abs(phase - floorf(phase + 0.5)) - 1
    }

    func render(frames: Int, left outL: UnsafeMutablePointer<Float>, right outR: UnsafeMutablePointer<Float>) {
        if configured != kind { configure() }
        let sr = sampleRate
        for n in 0..<frames {
            gain += (targetGain - gain) * gainCoeff
            var l: Float = 0, r: Float = 0

            switch kind {
            case .rain, .brown:
                l = left.filter.process(left.brownNoise()); r = right.filter.process(right.brownNoise())
            case .forest:
                l = left.filter.process(left.pinkNoise()); r = right.filter.process(right.pinkNoise())
            case .white:
                l = left.filter.process(left.white() * 0.5); r = right.filter.process(right.white() * 0.5)
            case .cafe:
                l = left.filter.process(left.pinkNoise()); r = right.filter.process(right.pinkNoise())
                let freq = 800 + 400 * sinf(2 * Float.pi * 0.3 * time)
                formantPhase += 2 * Float.pi * freq / sr
                if formantPhase > 2 * Float.pi { formantPhase -= 2 * Float.pi }
                let v = sinf(formantPhase) * 0.08
                l += v; r += v
            case .pad:
                coefCounter += 1
                if coefCounter >= 64 {                                  // sweep the filter slowly
                    coefCounter = 0
                    padFilter.lowpass(freq: 900 + 250 * sinf(2 * Float.pi * 0.07 * time), sampleRate: sr)
                }
                var sum: Float = 0
                for i in 0..<padCount {
                    sum += triangle(phases[i]) * 0.09
                    var p = phases[i] + incs[i]
                    if p >= 1 { p -= 1 }
                    phases[i] = p
                }
                let s = padFilter.process(sum)
                l = s; r = s
            case .off:
                break
            }

            time += 1 / sr
            if time > 100_000 { time = 0 }
            outL[n] = tanhf(l * gain)
            outR[n] = tanhf(r * gain)
        }
    }
}

// MARK: - Players

/// Plays the chosen ambient sound while the timer runs. Safe to call at any time.
@MainActor
final class AmbientPlayer {
    private let synth = AmbientSynth()
    private var engine: AVAudioEngine?
    private var kind: AmbientKind = .off
    private var level: Float = 0.5
    private var active = false
    private var previewing = false
    private var previewWork: DispatchWorkItem?
    private var stopWork: DispatchWorkItem?

    func configure(kind: AmbientKind, volume: Double) {
        self.kind = kind
        level = Float(min(1, max(0, volume)))
        sync()
    }

    func setActive(_ on: Bool) {
        active = on
        sync()
    }

    /// Plays the chosen sound for a few seconds even when the timer is idle.
    func preview() {
        guard kind != .off else { return }
        previewing = true
        previewWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.previewing = false
                self?.sync()
            }
        }
        previewWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: work)
        sync()
    }

    private func ensureEngine() -> AVAudioEngine? {
        if let engine { return engine }
        let engine = AVAudioEngine()
        let output = engine.outputNode.inputFormat(forBus: 0)
        let sampleRate = output.sampleRate > 0 ? output.sampleRate : 44_100
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return nil }
        synth.setSampleRate(Float(sampleRate))
        let synth = self.synth
        let node = AVAudioSourceNode(format: format) { _, _, frames, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard buffers.count >= 2,
                  let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            synth.render(frames: Int(frames), left: l, right: r)
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        self.engine = engine
        return engine
    }

    private func sync() {
        stopWork?.cancel()
        let audible = (active || previewing) && kind != .off
        if audible {
            guard let engine = ensureEngine() else { return }
            synth.kind = kind
            synth.setTarget(level, timeConstant: 0.6)
            if !engine.isRunning { try? engine.start() }
        } else {
            synth.setTarget(0, timeConstant: 0.4)
            let work = DispatchWorkItem { [weak self] in
                Task { @MainActor in self?.engine?.stop() }
            }
            stopWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: work)
        }
    }
}

/// The soft three-note chime played at every phase change.
@MainActor
final class ChimePlayer {
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var buffer: AVAudioPCMBuffer?
    private var stopWork: DispatchWorkItem?

    private func makeBuffer(sampleRate: Double) -> AVAudioPCMBuffer? {
        let seconds = 1.7
        let frames = AVAudioFrameCount(sampleRate * seconds)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let data = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = frames
        for i in 0..<Int(frames) { data[i] = 0 }
        for (index, freq) in [660.0, 830.0, 990.0].enumerated() {
            let start = Double(index) * 0.22
            for i in 0..<Int(sampleRate) {                                   // each note lasts up to 1 s
                let t = Double(i) / sampleRate
                let gain: Double
                if t < 0.04 { gain = 0.0001 * pow(0.18 / 0.0001, t / 0.04) }
                else if t < 0.9 { gain = 0.18 * pow(0.0001 / 0.18, (t - 0.04) / 0.86) }
                else { gain = 0 }
                let idx = Int((start) * sampleRate) + i
                if idx < Int(frames) { data[idx] += Float(sin(2 * .pi * freq * t) * gain) }
            }
        }
        return buf
    }

    func play() {
        stopWork?.cancel()
        if engine == nil {
            let engine = AVAudioEngine()
            let player = AVAudioPlayerNode()
            let rate = engine.outputNode.inputFormat(forBus: 0).sampleRate
            guard let buffer = makeBuffer(sampleRate: rate > 0 ? rate : 44_100) else { return }
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: buffer.format)
            self.engine = engine; self.player = player; self.buffer = buffer
        }
        guard let engine, let player, let buffer else { return }
        if !engine.isRunning { try? engine.start() }
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        player.play()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.engine?.stop() }
        }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }
}
