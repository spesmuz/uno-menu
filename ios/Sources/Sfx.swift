import Foundation
import AVFoundation

/* The web menu's own tap sounds (SFX in index.html): the same soft marimba notes and "bloops" as the Android app,
   synthesised once into WAV data and played with AVAudioPlayer. They play even when the phone's silent switch is on. */
enum Sfx {
    private static let SR = 44100.0
    private static var players: [String: [AVAudioPlayer]] = [:]
    private static var ready = false

    private static func arr(_ sec: Double) -> [Float] { [Float](repeating: 0, count: Int((SR * sec).rounded(.up))) }
    private static func mallet(_ b: inout [Float], _ t0: Double, _ f: Double, _ dur: Double, _ peak: Double) {
        let s0 = Int(t0 * SR), n = Int((dur + 0.05) * SR), att = 0.003 * SR
        for i in 0..<n {
            if s0 + i >= b.count { break }
            let tt = Double(i) / SR, a = Double(i) < att ? Double(i) / att : 1
            let v = sin(2 * .pi * f * tt) * exp(-tt * 5.2 / dur) + 0.18 * sin(2 * .pi * f * 3.99 * tt) * exp(-tt * 14 / dur) + 0.08 * sin(2 * .pi * f * 2 * tt) * exp(-tt * 9 / dur)
            b[s0 + i] += Float(v * a * peak)
        }
    }
    private static func bloop(_ b: inout [Float], _ t0: Double, _ f1: Double, _ f2: Double, _ dur: Double, _ peak: Double) {
        let s0 = Int(t0 * SR), n = Int(dur * SR), att = 0.004 * SR
        var ph = 0.0
        for i in 0..<n {
            if s0 + i >= b.count { break }
            let k = Double(i) / Double(n), f = f1 * pow(f2 / f1, k.squareRoot())
            ph += 2 * .pi * f / SR
            let e = (Double(i) < att ? Double(i) / att : 1) * pow(1 - k, 2.2)
            b[s0 + i] += Float(sin(ph) * e * peak)
        }
    }
    private static func make(_ k: String) -> [Float] {
        switch k {
        case "tick": var b = arr(0.12); mallet(&b, 0, 1174.66, 0.09, 0.16); return b
        case "swipe": var b = arr(0.18); bloop(&b, 0, 420, 640, 0.09, 0.16); mallet(&b, 0.01, 1318.51, 0.12, 0.07); return b
        case "dish": var b = arr(0.9); bloop(&b, 0, 240, 480, 0.07, 0.20); mallet(&b, 0.01, 659.25, 0.55, 0.34); mallet(&b, 0.085, 987.77, 0.6, 0.26); return b
        case "select": var b = arr(0.6); bloop(&b, 0, 280, 520, 0.06, 0.14); mallet(&b, 0.01, 783.99, 0.45, 0.28); return b
        case "add": var b = arr(0.5); bloop(&b, 0, 300, 700, 0.07, 0.26); bloop(&b, 0.075, 380, 900, 0.07, 0.22); mallet(&b, 0.13, 1046.5, 0.3, 0.12); return b
        case "remove": var b = arr(0.25); bloop(&b, 0, 620, 280, 0.12, 0.22); return b
        case "order": var b = arr(1.4); for (i, f) in [523.25, 659.25, 783.99, 1046.5].enumerated() { mallet(&b, Double(i) * 0.1, f, 0.75, 0.26) }; bloop(&b, 0, 260, 520, 0.07, 0.14); return b
        case "waiter": var b = arr(1.6); mallet(&b, 0, 783.99, 1.0, 0.30); mallet(&b, 0.3, 659.25, 1.1, 0.28); return b
        default: return []
        }
    }
    private static func wav(_ b: [Float]) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        let sr = UInt32(SR)
        d.append(contentsOf: Array("RIFF".utf8)); u32(UInt32(36 + b.count * 2)); d.append(contentsOf: Array("WAVE".utf8)); d.append(contentsOf: Array("fmt ".utf8))
        u32(16); u16(1); u16(1); u32(sr); u32(sr * 2); u16(2); u16(16); d.append(contentsOf: Array("data".utf8)); u32(UInt32(b.count * 2))
        d.reserveCapacity(d.count + b.count * 2)
        for v in b { let c = max(-1, min(1, v)); u16(UInt16(bitPattern: Int16(c < 0 ? c * 32768 : c * 32767))) }
        return d
    }

    static func setup() {
        if ready { return }
        ready = true
        // .playback: tugma ovozlari telefon "ovozsiz" (🔕) rejimida ham eshitiladi; boshqa musiqani to'xtatmaydi (mixWithOthers)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        DispatchQueue.global(qos: .utility).async {
            var out: [String: [AVAudioPlayer]] = [:]
            for k in ["tick", "swipe", "dish", "select", "add", "remove", "order", "waiter"] {
                let data = wav(make(k))
                out[k] = (0..<2).compactMap { _ in let p = try? AVAudioPlayer(data: data); p?.volume = 0.9; p?.prepareToPlay(); return p }
            }
            DispatchQueue.main.async { players = out }
        }
    }

    /* the admin can switch sounds off (settings.soundOn) */
    static func play(_ k: String) {
        guard Repo.shared.settings.soundOn, let ps = players[k] else { return }
        let p = ps.first { !$0.isPlaying } ?? ps.first
        p?.currentTime = 0
        p?.play()
    }
}
