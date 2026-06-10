import AVFoundation

/// Generates all game sounds procedurally (no audio files): short, soft,
/// cheerful blips synthesized into PCM buffers and played through one
/// AVAudioEngine. Kid-friendly — nothing harsh or loud.
@MainActor
final class SoundFactory {
    static let shared = SoundFactory()

    enum Effect {
        case bark, ding, whoosh, thunk, pop, sparkle, splash, happy
    }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private var started = false
    var isMuted = false

    private init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        prebuild()
    }

    private func start() {
        guard !started else { return }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        do {
            try engine.start()
            player.play()
            started = true
        } catch {
            // Audio is non-essential; never block play if it won't start.
        }
    }

    func play(_ effect: Effect) {
        guard !isMuted else { return }
        start()
        guard started, let buffer = buffers[effect] else { return }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
    }

    // MARK: - Synthesis

    private func prebuild() {
        buffers[.bark] = bark()
        buffers[.ding] = tone(freqs: [(1318, 0), (1760, 0.08)], duration: 0.22, kind: .bell)
        buffers[.whoosh] = whoosh()
        buffers[.thunk] = thunk()
        buffers[.pop] = pop()
        buffers[.sparkle] = tone(freqs: [(1568, 0), (2093, 0.05), (2637, 0.1)], duration: 0.3, kind: .bell)
        buffers[.splash] = whoosh(noisy: true)
        buffers[.happy] = tone(freqs: [(523, 0), (659, 0.09), (784, 0.18)], duration: 0.4, kind: .horn)
    }

    private enum Timbre { case bell, horn, soft }

    private func makeBuffer(_ duration: Double, _ fill: (Int, Double) -> Float) -> AVAudioPCMBuffer {
        let count = AVAudioFrameCount(duration * format.sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
        buffer.frameLength = count
        let data = buffer.floatChannelData![0]
        for i in 0..<Int(count) {
            data[i] = fill(i, Double(i) / format.sampleRate)
        }
        return buffer
    }

    /// A small chord/arpeggio with a soft attack-decay envelope.
    private func tone(freqs: [(Double, Double)], duration: Double, kind: Timbre) -> AVAudioPCMBuffer {
        makeBuffer(duration) { _, t in
            var sample = 0.0
            for (freq, start) in freqs where t >= start {
                let lt = t - start
                let env = exp(-lt * (kind == .horn ? 3 : 6))
                let base = sin(2 * .pi * freq * lt)
                let harm = kind == .bell ? 0.3 * sin(2 * .pi * freq * 2 * lt) : 0
                sample += (base + harm) * env
            }
            return Float(sample * 0.18)
        }
    }

    /// Two-tone friendly "woof".
    private func bark() -> AVAudioPCMBuffer {
        makeBuffer(0.22) { _, t in
            // Pitch drops then rises: woo-uff.
            let f = t < 0.09 ? 320.0 - 600 * t : 180.0 + 900 * (t - 0.09)
            let env = sin(.pi * min(t / 0.22, 1)) * exp(-t * 2)
            let growl = sin(2 * .pi * f * t) + 0.4 * sin(2 * .pi * f * 2.01 * t)
            return Float(growl * env * 0.22)
        }
    }

    private func whoosh(noisy: Bool = false) -> AVAudioPCMBuffer {
        var seed: UInt64 = 12345
        return makeBuffer(0.3) { _, t in
            seed = seed &* 6364136223846793005 &+ 1
            let noise = Double(Int64(bitPattern: seed)) / Double(Int64.max)
            let env = sin(.pi * min(t / 0.3, 1))
            let swoosh = sin(2 * .pi * (200 + 1200 * t) * t)
            let mix = noisy ? noise * 0.6 + swoosh * 0.2 : swoosh * 0.3 + noise * 0.1
            return Float(mix * env * 0.18)
        }
    }

    private func thunk() -> AVAudioPCMBuffer {
        makeBuffer(0.18) { _, t in
            let env = exp(-t * 22)
            let body = sin(2 * .pi * 120 * t) + 0.5 * sin(2 * .pi * 90 * t)
            return Float(body * env * 0.3)
        }
    }

    private func pop() -> AVAudioPCMBuffer {
        makeBuffer(0.14) { _, t in
            let env = exp(-t * 30)
            let f = 600.0 + 1400 * t
            return Float(sin(2 * .pi * f * t) * env * 0.25)
        }
    }
}
