import AVFoundation

/// Tiny synthesiser for game sounds – bell-like tones generated in code, so no audio files are needed.
/// Fails silently if audio isn't available.
final class SoundFX {
    static let shared = SoundFX()

    struct Note {
        var frequency: Double   // Hz; 0 = rest
        var duration: Double    // seconds
    }

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
    private var cache: [String: AVAudioPCMBuffer] = [:]
    private var started = false

    private init() {
        guard let format else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        for _ in 0..<6 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }
        engine.mainMixerNode.outputVolume = 0.6
        do {
            try engine.start()
            started = true
        } catch {
            print("[PartyPack] audio unavailable: \(error)")
        }
    }

    // MARK: Game sounds

    func catchPresent() { play("present", [Note(frequency: 1318.5, duration: 0.12), Note(frequency: 1975.5, duration: 0.35)]) }
    func catchStar() {
        play("star", [Note(frequency: 1046.5, duration: 0.07), Note(frequency: 1318.5, duration: 0.07),
                      Note(frequency: 1568.0, duration: 0.07), Note(frequency: 2093.0, duration: 0.4)])
    }
    func hitCoal() { play("coal", [Note(frequency: 130.8, duration: 0.12), Note(frequency: 98.0, duration: 0.3)], brightness: 0.1) }
    func countdown() { play("beep", [Note(frequency: 880, duration: 0.15)]) }
    func go() { play("go", [Note(frequency: 1760, duration: 0.35)]) }

    /// The chorus opening of Jingle Bells (public domain).
    func jingleBells() {
        let e = 659.25, g = 783.99, c = 523.25, d = 587.33
        play("jingle", [
            Note(frequency: e, duration: 0.2), Note(frequency: e, duration: 0.2), Note(frequency: e, duration: 0.4),
            Note(frequency: e, duration: 0.2), Note(frequency: e, duration: 0.2), Note(frequency: e, duration: 0.4),
            Note(frequency: e, duration: 0.2), Note(frequency: g, duration: 0.2), Note(frequency: c, duration: 0.3),
            Note(frequency: d, duration: 0.1), Note(frequency: e, duration: 0.8),
        ])
    }

    // MARK: Synthesis

    private func play(_ key: String, _ notes: [Note], brightness: Double = 0.35) {
        guard started, !players.isEmpty else { return }
        let buffer: AVAudioPCMBuffer
        if let cached = cache[key] {
            buffer = cached
        } else {
            guard let made = render(notes, brightness: brightness) else { return }
            cache[key] = made
            buffer = made
        }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.stop()
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        player.play()
    }

    /// Bell-ish tone per note: fundamental plus an octave overtone, quick attack, exponential decay.
    private func render(_ notes: [Note], brightness: Double) -> AVAudioPCMBuffer? {
        guard let format else { return nil }
        let rate = format.sampleRate
        let tail = 0.25
        let total = notes.reduce(0) { $0 + $1.duration } + tail
        let frameCount = AVAudioFrameCount(total * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount
        for i in 0..<Int(frameCount) { data[i] = 0 }

        var start = 0.0
        for note in notes {
            if note.frequency > 0 {
                let length = note.duration + tail
                let first = Int(start * rate)
                let count = min(Int(length * rate), Int(frameCount) - first)
                if count > 0 {
                    for n in 0..<count {
                        let t = Double(n) / rate
                        let attack = min(t / 0.005, 1)
                        let envelope = attack * exp(-t * 6)
                        let phase = 2 * Double.pi * note.frequency * t
                        let sample = (sin(phase) + brightness * sin(2 * phase)) * envelope * 0.4
                        data[first + n] += Float(sample)
                    }
                }
            }
            start += note.duration
        }
        return buffer
    }
}
