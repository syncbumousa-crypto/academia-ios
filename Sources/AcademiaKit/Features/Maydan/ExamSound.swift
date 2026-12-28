import Foundation
import AVFoundation

/// أصواتُ الاختبار: تُولَّد ولا تُحمَّل — نغماتُ الموقع بطبقاتها وأطوالها. وهي زينة: ما تعذّر منها لا يقطع شيئًا
@MainActor
enum ExamSound {
    private enum Wave { case sine, triangle, square }
    private struct Note { let hz: Double; let dur: Double; let wave: Wave; let vol: Double; var at = 0.0 }
    private static var ready: [String: AVAudioPlayer] = [:]
    private static var opened = false

    static func ask(after d: Double = 0) { play("ask\(d)", [Note(hz: 440, dur: 0.09, wave: .triangle, vol: 0.042, at: d)]) }
    static func answer() { play("answer", [Note(hz: 698, dur: 0.13, wave: .sine, vol: 0.045)]) }
    static func verdict(_ right: Bool) {
        if right { play("right", [Note(hz: 660, dur: 0.09, wave: .sine, vol: 0.06), Note(hz: 990, dur: 0.13, wave: .sine, vol: 0.055, at: 0.085)]) }
        else { play("wrong", [Note(hz: 196, dur: 0.20, wave: .triangle, vol: 0.055)]) }
    }
    static func second() { play("second", [Note(hz: 1180, dur: 0.028, wave: .square, vol: 0.022)]) }
    static func minute() { play("minute", [Note(hz: 784, dur: 0.26, wave: .sine, vol: 0.05)]) }

    private static func play(_ key: String, _ notes: [Note]) {
        if !opened {
            opened = true
            // يحترم مفتاحَ الصامت، ولا يقطع ما يُسمع
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        }
        if ready[key] == nil {
            guard let p = try? AVAudioPlayer(data: wav(notes)) else { return }
            p.prepareToPlay()
            ready[key] = p
        }
        guard let p = ready[key] else { return }
        p.currentTime = 0
        p.play()
    }

    /// صعودٌ سريعٌ ثمّ هبوطٌ أُسّيّ: نبرةٌ تُقطع فجأةً تُسمع طقطقة
    private static func wav(_ notes: [Note]) -> Data {
        let rate: Double = 44_100
        var end: Double = notes.isEmpty ? 0.1 : 0
        for n in notes { end = max(end, n.at + n.dur + 0.03) }
        var pcm = [Double](repeating: 0, count: Int(end * rate))
        let rise: Double = 0.012, floor: Double = 0.0001
        for n in notes {
            let from = Int(n.at * rate), count = Int(n.dur * rate)
            // قدرُ المتصفّح خافتٌ في مكبّر الجوّال: يُضاعَف
            let top: Double = n.vol * 4
            let fall: Double = max(0.001, n.dur - rise)
            for i in 0..<count where from + i < pcm.count {
                let t: Double = Double(i) / rate
                let x: Double = (n.hz * t).truncatingRemainder(dividingBy: 1)
                let w: Double
                let four: Double = 4 * x
                switch n.wave {
                case .sine: w = sin(2 * Double.pi * x)
                case .square: w = x < 0.5 ? 1 : -1
                default: w = x < 0.5 ? four - 1 : 3 - four
                }
                let env: Double
                if t < rise {
                    let part: Double = t / rise
                    env = floor * pow(top / floor, part)
                } else {
                    let part: Double = (t - rise) / fall
                    env = top * pow(floor / top, part)
                }
                pcm[from + i] += w * env
            }
        }
        var d = Data()
        func put16(_ v: Int) { d.append(UInt8(truncatingIfNeeded: v)); d.append(UInt8(truncatingIfNeeded: v >> 8)) }
        func put32(_ v: Int) { put16(v); put16(v >> 16) }
        let bytes: Int = pcm.count * 2
        d.append(contentsOf: Array("RIFF".utf8)); put32(36 + bytes); d.append(contentsOf: Array("WAVEfmt ".utf8))
        put32(16); put16(1); put16(1); put32(Int(rate)); put32(Int(rate) * 2); put16(2); put16(16)
        d.append(contentsOf: Array("data".utf8)); put32(bytes)
        for v in pcm { let c: Double = max(-1, min(1, v)); put16(Int(c * 32_767)) }
        return d
    }
}
