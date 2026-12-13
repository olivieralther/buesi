import AVFoundation
import Foundation

/// Echte, kurze Katzenaufnahmen (CC0, BigSoundBank.com – Joseph Sardin).
/// Bewusst wenige Klänge: Miauen, Kätzchen-Fiepen, Schnurren. Alles andere bleibt leise.
final class SoundEngine {
    enum Sound: String, CaseIterable {
        case meow1, meow2, meow3, meow4, mew1, mew2, mew3, mew4, purr
    }

    private var players: [Sound: AVAudioPlayer] = [:]
    private var looping: Set<Sound> = []
    private var last: Sound?

    init() {
        for s in Sound.allCases {
            guard let url = Bundle.main.url(forResource: s.rawValue, withExtension: "wav"),
                  let p = try? AVAudioPlayer(contentsOf: url) else { continue }
            p.enableRate = true
            p.prepareToPlay()
            players[s] = p
        }
    }

    private var baseVolume: Float {
        guard Settings.soundEnabled else { return 0 }
        return Settings.volume
    }

    func play(_ s: Sound, volume: Float = 1, rate: Float = 1) {
        let v = baseVolume * volume
        guard v > 0, let p = players[s] else { return }
        p.volume = v
        p.rate = rate
        p.numberOfLoops = 0
        p.currentTime = 0
        p.play()
    }

    /// Nie zweimal dasselbe hintereinander, leicht variierte Tonhöhe.
    private func pick(_ from: [Sound]) -> Sound {
        let s = from.filter { $0 != last }.randomElement()!
        last = s
        return s
    }

    /// Miauen – meistens ein kurzes Miau, manchmal ein Kätzchen-Fiepen.
    func meow() {
        let s = pick(Bool.random() || Bool.random() ? [.meow1, .meow2, .meow3, .meow4] : [.mew1, .mew2, .mew3, .mew4])
        play(s, volume: 0.9, rate: Float.random(in: 0.95...1.08))
    }

    /// Kleines, erschrockenes Fiepen.
    func squeak() {
        play(pick([.mew1, .mew2, .mew3, .mew4]), volume: 0.7, rate: Float.random(in: 1.08...1.18))
    }

    /// Verschlafenes, langgezogenes Miau zum Gähnen.
    func yawn() {
        play(.meow3, volume: 0.45, rate: 0.72)
    }

    /// Schnurren sanft ein- und ausblenden.
    func setPurring(_ on: Bool, volume: Float = 1) {
        guard let p = players[.purr] else { return }
        let v = baseVolume * volume
        if on && v > 0 {
            if !looping.contains(.purr) {
                looping.insert(.purr)
                p.numberOfLoops = -1
                p.volume = 0
                p.rate = 1
                if !p.isPlaying { p.currentTime = .random(in: 0..<p.duration); p.play() }
            }
            p.setVolume(v, fadeDuration: 0.6)
        } else if looping.contains(.purr) {
            looping.remove(.purr)
            p.setVolume(0, fadeDuration: 0.8)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { [weak self] in
                guard let self = self, !self.looping.contains(.purr) else { return }
                p.stop()
            }
        }
    }

    /// Glöggli am Halsband – ein kurzer, heller Ton, im Code erzeugt (keine Aufnahme nötig)
    private lazy var bellPlayer: AVAudioPlayer? = {
        let rate = 44100, n = rate * 7 / 10
        var pcm = [Int16](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / Double(rate)
            let f = 2350.0
            var v = sin(2 * .pi * f * t) * exp(-t * 7)
            v += 0.5 * sin(2 * .pi * f * 2.76 * t) * exp(-t * 11)
            v += 0.25 * sin(2 * .pi * f * 5.40 * t) * exp(-t * 16)
            v *= min(1, t * 400)                       // kein Knacksen am Anfang
            pcm[i] = Int16(max(-1, min(1, v * 0.45)) * 32767)
        }
        var data = Data()
        func u32(_ x: UInt32) { var v = x.littleEndian; data.append(Data(bytes: &v, count: 4)) }
        func u16(_ x: UInt16) { var v = x.littleEndian; data.append(Data(bytes: &v, count: 2)) }
        data.append("RIFF".data(using: .ascii)!); u32(UInt32(36 + n * 2)); data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        data.append("data".data(using: .ascii)!); u32(UInt32(n * 2))
        pcm.withUnsafeBytes { data.append(contentsOf: $0) }
        let p = try? AVAudioPlayer(data: data)
        p?.enableRate = true
        p?.prepareToPlay()
        return p
    }()

    func bell(volume: Float = 0.5) {
        let v = baseVolume * volume
        guard v > 0, let p = bellPlayer else { return }
        p.volume = v
        p.rate = Float.random(in: 0.94...1.06)
        p.currentTime = 0
        p.play()
    }

    func stopAll() {
        for s in looping { players[s]?.stop() }
        looping.removeAll()
    }
}
