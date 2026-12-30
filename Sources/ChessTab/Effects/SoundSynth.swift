import ChessPlay
#if os(WASI)
import WASILibc
#else
import Foundation
#endif

/// Bütün sesler burada hesaplanır: ses dosyası yok, yalnızca matematik.
/// Saf ve belirlenimci olduğundan ses aygıtı olmadan da sınanabilir.
enum SoundSynth {
    static let sampleRate = 44_100.0

    struct Clip {
        var left: [Float]
        var right: [Float]
    }

    /// Sık duyulan sesler tekdüze gelmesin diye birkaç çeşidi üretilir.
    static func variantCount(for event: GameEvent) -> Int {
        switch event {
        case .move: return 6
        case .capture: return 4
        case .castle, .check, .illegal, .hint, .undo: return 3
        default: return 1
        }
    }

    static func render(_ event: GameEvent, variant: Int = 0) -> Clip {
        var random = SeededRandom(seed: UInt64(variant) &* 7_919 &+ 41)
        switch event {
        case .move:
            var track = Track(seconds: 0.34)
            track.knock(at: 0, random: &random)
            return track.finish(peak: 0.5, room: 0.10, fade: 0.05)

        case .capture:
            var track = Track(seconds: 0.46)
            // Önce iki taş çarpışır, ardından ağır taş kareye oturur.
            track.knock(at: 0, gain: 0.5, pitch: 1.45, weight: 0.1, random: &random)
            track.knock(at: 0.058, gain: 1.0, pitch: 0.78, weight: 1.0, random: &random)
            return track.finish(peak: 0.72, room: 0.13, fade: 0.06)

        case .castle:
            var track = Track(seconds: 0.52)
            track.knock(at: 0, gain: 0.9, pitch: 0.92, weight: 0.6, random: &random)
            track.knock(at: 0.135 + random.next(in: 0...0.02), gain: 0.75, pitch: 1.08, random: &random)
            return track.finish(peak: 0.56, room: 0.11, fade: 0.06)

        case .check:
            var track = Track(seconds: 1.15)
            track.knock(at: 0, gain: 1.0, pitch: 0.95, weight: 0.5, random: &random)
            track.pluck(at: 0.045, comma: 36, gain: 1.0, ring: 0.9, random: &random)
            track.pluck(at: 0.135, comma: 31, gain: 1.15, ring: 1.0, random: &random)
            return track.finish(peak: 0.58, room: 0.16, fade: 0.25)

        case .promotion:
            var track = Track(seconds: 1.7)
            track.knock(at: 0, gain: 0.9, random: &random)
            for (index, comma) in [0.0, 17, 31, 53].enumerated() {
                track.pluck(at: 0.07 + Double(index) * 0.085, comma: comma,
                            gain: 0.95 + Double(index) * 0.1, ring: 1.5, random: &random)
            }
            return track.finish(peak: 0.56, room: 0.2, fade: 0.4)

        case .illegal:
            var track = Track(seconds: 0.3)
            track.thud(at: 0, random: &random)
            return track.finish(peak: 0.34, room: 0.05, fade: 0.06)

        case .started:
            var track = Track(seconds: 0.95)
            // Taşlar diziliyor: hafifçe hızlanan küçük tıkırtılar.
            for (index, time) in [0.0, 0.15, 0.27, 0.37, 0.46].enumerated() {
                track.knock(at: time + random.next(in: 0...0.015), gain: 0.42 + Double(index) * 0.06,
                            pitch: random.next(in: 0.9...1.2), weight: 0.15, random: &random)
            }
            track.knock(at: 0.61, gain: 0.95, pitch: 0.86, weight: 0.7, random: &random)
            return track.finish(peak: 0.5, room: 0.13, fade: 0.1)

        case .win:
            var track = Track(seconds: 3.4)
            // Rast: durak, segâh, neva üzerinden tiz durağa; sonu santur çırpması.
            let phrase: [(time: Double, comma: Double, gain: Double)] = [
                (0.22, 0, 0.5), (0.38, 17, 0.5), (0.54, 31, 0.55), (0.70, 40, 0.5),
                (0.86, 31, 0.5), (1.02, 48, 0.6), (1.22, 53, 1.0),
            ]
            for note in phrase {
                track.pluck(at: note.time, comma: note.comma, gain: note.gain, ring: 2.2, random: &random)
            }
            track.pluck(at: 0.22, comma: -53, gain: 0.45, ring: 2.6, random: &random)
            track.pluck(at: 1.22, comma: -53, gain: 0.5, ring: 2.8, random: &random)
            track.pluck(at: 1.235, comma: 31, gain: 0.35, ring: 2.4, random: &random)
            track.roll(from: 1.36, comma: 53, strokes: 7, random: &random)
            return track.finish(peak: 0.6, room: 0.24, fade: 0.8)

        case .loss:
            var track = Track(seconds: 3.4)
            // Hicaz inişi: kırgın ama sıcak; pes durakta dinlenir.
            let phrase: [(time: Double, comma: Double, gain: Double)] = [
                (0.24, 31, 0.5), (0.50, 22, 0.48), (0.72, 17, 0.5), (0.98, 5, 0.46), (1.34, 0, 0.55),
            ]
            for note in phrase {
                track.pluck(at: note.time, comma: note.comma - 22, gain: note.gain, ring: 2.3,
                            brightness: 0.35, random: &random)
            }
            track.pluck(at: 0.24, comma: -44, gain: 0.35, ring: 2.4, brightness: 0.3, random: &random)
            track.pluck(at: 1.36, comma: -75, gain: 0.5, ring: 2.8, brightness: 0.3, random: &random)
            return track.finish(peak: 0.5, room: 0.26, fade: 0.9)

        case .draw:
            var track = Track(seconds: 2.7)
            // Uşşak: ne yukarı ne aşağı, ortada buluşan iki ses.
            for (time, comma) in [(0.22, 0.0), (0.42, 13), (0.62, 22), (0.82, 13), (1.06, 8)] {
                track.pluck(at: time, comma: comma, gain: 0.46, ring: 1.9, brightness: 0.5, random: &random)
            }
            track.pluck(at: 1.32, comma: 0, gain: 0.5, ring: 2.2, brightness: 0.5, random: &random)
            track.pluck(at: 1.33, comma: -22, gain: 0.42, ring: 2.4, brightness: 0.4, random: &random)
            return track.finish(peak: 0.5, room: 0.24, fade: 0.7)

        case .hint:
            var track = Track(seconds: 0.62)
            track.spoon(at: 0, gain: 1, pitch: random.next(in: 0.98...1.02), random: &random)
            return track.finish(peak: 0.22, room: 0.12, fade: 0.2)

        case .undo:
            var track = Track(seconds: 0.4)
            // Taş geri kayar, usulca yerine konur.
            track.slide(at: 0, seconds: 0.15, random: &random)
            track.knock(at: 0.14, gain: 0.7, pitch: 1.12, weight: 0.1, random: &random)
            return track.finish(peak: 0.36, room: 0.09, fade: 0.06)

        case .puzzleSolved:
            var track = Track(seconds: 2.2)
            for (time, comma) in [(0.10, 17.0), (0.21, 31), (0.32, 53), (0.46, 70)] {
                track.pluck(at: time, comma: comma, gain: 0.5, ring: 1.7, random: &random)
            }
            track.pluck(at: 0.46, comma: 0, gain: 0.4, ring: 2, random: &random)
            track.spoon(at: 0.62, gain: 0.3, pitch: 1, random: &random)
            track.spoon(at: 0.74, gain: 0.22, pitch: 1.06, random: &random)
            return track.finish(peak: 0.54, room: 0.22, fade: 0.6)

        case .puzzleFailed:
            var track = Track(seconds: 1.2)
            track.thud(at: 0, random: &random)
            track.pluck(at: 0.06, comma: -17, gain: 0.75, ring: 0.9, brightness: 0.3, random: &random)
            track.pluck(at: 0.2, comma: -22, gain: 0.85, ring: 1.0, brightness: 0.3, random: &random)
            return track.finish(peak: 0.42, room: 0.15, fade: 0.3)
        }
    }
}

// MARK: - Çalgılar

private struct Track {
    private static let rate = SoundSynth.sampleRate
    /// Durak perdesi (Re4 dolayı); aralıklar Türk müziği komasıyla, sekizli = 53 koma.
    private static let tonic = 293.66

    private var samples: [Double]

    init(seconds: Double) {
        samples = [Double](repeating: 0, count: Int(seconds * Self.rate))
    }

    /// Ahşap taşın ahşap tahtaya değişi: kısa gürültü darbesi + sönümlü tahta kipleri.
    /// Taş çoğu zaman önce kenarıyla değer; ikinci, zayıf temas inandırıcılığı sağlar.
    mutating func knock(at time: Double, gain: Double = 1, pitch: Double = 1, weight: Double = 0.35,
                        random: inout SeededRandom) {
        let tilt = random.next(in: 0.95...1.06)
        strike(at: time, gain: gain, pitch: pitch * tilt, weight: weight, random: &random)
        strike(at: time + random.next(in: 0.017...0.027), gain: gain * random.next(in: 0.14...0.26),
               pitch: pitch * tilt * 1.07, weight: weight * 0.3, random: &random)
    }

    private mutating func strike(at time: Double, gain: Double, pitch: Double, weight: Double,
                                 random: inout SeededRandom) {
        let modes: [(hertz: Double, amplitude: Double, decay: Double)] = [
            (168, 0.65 * weight, 0.040), (392, 0.60, 0.032), (655, 0.52, 0.025), (1_040, 0.46, 0.018),
            (1_610, 0.30, 0.012), (2_480, 0.18, 0.008), (3_720, 0.09, 0.005),
        ]
        for mode in modes {
            ringMode(at: time, hertz: mode.hertz * pitch * random.next(in: 0.975...1.025),
                   amplitude: gain * mode.amplitude * random.next(in: 0.8...1.2), decay: mode.decay)
        }
        noise(at: time, seconds: 0.012, gain: gain * 0.8, decay: 0.0022, cutoff: 3_800 * pitch, random: &random)
    }

    /// Keçe tabanın boğuk sesi; tiz içermez, azarlamaz.
    mutating func thud(at time: Double, random: inout SeededRandom) {
        let bend = random.next(in: 0.95...1.05)
        ringMode(at: time, hertz: 128 * bend, amplitude: 1, decay: 0.13)
        ringMode(at: time, hertz: 214 * bend, amplitude: 0.5, decay: 0.09)
        ringMode(at: time, hertz: 347 * bend, amplitude: 0.2, decay: 0.05)
        noise(at: time, seconds: 0.05, gain: 0.9, decay: 0.012, cutoff: 480, random: &random)
    }

    /// Çay kaşığının ince belli bardağa değişi.
    mutating func spoon(at time: Double, gain: Double, pitch: Double, random: inout SeededRandom) {
        let modes: [(hertz: Double, amplitude: Double, decay: Double)] = [
            (2_090, 0.6, 0.42), (2_103, 0.4, 0.38), (4_870, 0.28, 0.2), (8_340, 0.1, 0.08),
        ]
        for mode in modes {
            ringMode(at: time, hertz: mode.hertz * pitch, amplitude: gain * mode.amplitude, decay: mode.decay)
        }
        noise(at: time, seconds: 0.004, gain: gain * 0.25, decay: 0.0008, cutoff: 7_000, random: &random)
    }

    /// Keçe tabanın tahtada kayışı.
    mutating func slide(at time: Double, seconds: Double, random: inout SeededRandom) {
        let start = Int(time * Self.rate), count = Int(seconds * Self.rate)
        var low = 0.0, lower = 0.0
        for index in 0..<count where start + index < samples.count {
            let progress = Double(index) / Double(count)
            let cutoff = 900 + 1_500 * progress
            let blend = 1 - exp(-2 * .pi * cutoff / Self.rate)
            low += blend * (random.next(in: -1...1) - low)
            lower += 0.05 * (low - lower)
            let envelope = sin(.pi * progress)
            samples[start + index] += (low - lower) * envelope * envelope * 0.55
        }
    }

    /// Santur teli: üç telli Karplus–Strong, hafif akort farkıyla.
    mutating func pluck(at time: Double, comma: Double, gain: Double, ring: Double, brightness: Double = 0.6,
                        random: inout SeededRandom) {
        let hertz = Self.tonic * pow(2, comma / 53)
        for cents in [-2.6, 0.4, 2.9] {
            string(at: time, hertz: hertz * pow(2, cents / 1_200), gain: gain / 3, ring: ring,
                   brightness: brightness, random: &random)
        }
    }

    /// Mızrapların giderek sönen çırpması.
    mutating func roll(from time: Double, comma: Double, strokes: Int, random: inout SeededRandom) {
        for stroke in 0..<strokes {
            let fade = 1 - Double(stroke) / Double(strokes)
            pluck(at: time + Double(stroke) * 0.088 + random.next(in: -0.004...0.004), comma: comma,
                  gain: 0.34 * fade, ring: 1.6, brightness: 0.3 + 0.2 * fade, random: &random)
        }
    }

    // MARK: Yapı taşları

    /// `decay`: genliğin 1/e'ye inme süresi.
    private mutating func ringMode(at time: Double, hertz: Double, amplitude: Double, decay: Double) {
        let start = Int(time * Self.rate)
        let count = min(samples.count - start, Int(decay * 9 * Self.rate))
        guard count > 0, amplitude > 0 else { return }
        let step = 2 * .pi * hertz / Self.rate, damping = exp(-1 / (decay * Self.rate))
        var envelope = amplitude
        for index in 0..<count {
            samples[start + index] += sin(step * Double(index)) * envelope
            envelope *= damping
        }
    }

    private mutating func noise(at time: Double, seconds: Double, gain: Double, decay: Double, cutoff: Double,
                                random: inout SeededRandom) {
        let start = Int(time * Self.rate), count = Int(seconds * Self.rate)
        let blend = 1 - exp(-2 * .pi * cutoff / Self.rate)
        var first = 0.0, second = 0.0
        for index in 0..<count where start + index < samples.count {
            let seconds = Double(index) / Self.rate
            first += blend * (random.next(in: -1...1) - first)
            second += blend * (first - second)
            let attack = min(1, seconds / 0.0003)
            let release = 1 - Double(index) / Double(count)
            samples[start + index] += second * gain * attack * exp(-seconds / decay) * release
        }
    }

    private mutating func string(at time: Double, hertz: Double, gain: Double, ring: Double, brightness: Double,
                                 random: inout SeededRandom) {
        let period = Self.rate / hertz
        // Döngüdeki iki noktalı süzgecin gecikmesi `soften` örnektir; kesirli kalan tüm-geçirenle akort edilir.
        let soften = 0.2 + 0.28 * (1 - brightness)
        let whole = Int(period - soften - 0.3)
        let fraction = period - soften - Double(whole)
        let tuning = (1 - fraction) / (1 + fraction)
        let loss = pow(10, -3 * period / Self.rate / ring)

        // Uyarım: mızrabın yumuşak darbesi ve biraz gürültü, vuruş noktasının tarak süzgecinden geçirilir.
        let blend = 0.06 + 0.22 * brightness
        let width = 0.5 - 0.35 * brightness
        var excitation = [Double](repeating: 0, count: whole)
        var low = 0.0
        for index in 0..<whole {
            low += blend * (random.next(in: -1...1) - low)
            let phase = Double(index) / (Double(whole) * width)
            excitation[index] = low * 0.5 + (phase < 1 ? 0.5 - 0.5 * cos(2 * .pi * phase) : 0)
        }
        let mean = excitation.reduce(0, +) / Double(whole)
        let position = max(1, Int(Double(whole) * 0.19))
        var line = (0..<whole).map { index -> Double in
            excitation[index] - mean - 0.75 * (excitation[(index + whole - position) % whole] - mean)
        }
        let energy = (line.reduce(0) { $0 + $1 * $1 } / Double(whole)).squareRoot()
        for index in line.indices { line[index] /= max(energy, 1e-9) }

        let start = Int(time * Self.rate)
        var cursor = 0, previousOut = 0.0, previousIn = 0.0, previousTuned = 0.0
        for index in max(0, start)..<max(start, samples.count) {
            let out = line[cursor]
            let filtered = loss * ((1 - soften) * out + soften * previousOut)
            previousOut = out
            let tuned = tuning * (filtered - previousTuned) + previousIn
            previousIn = filtered
            previousTuned = tuned
            line[cursor] = tuned
            cursor = cursor + 1 == whole ? 0 : cursor + 1
            let attack = min(1, Double(index - start) / 60)
            samples[index] += out * gain * attack * 0.5
        }
    }

    // MARK: Son işlem

    /// Küçük ahşap oda, DC süzgeci, tepe ayarı ve tıkırtısız bitiş.
    func finish(peak: Double, room: Double, fade: Double) -> SoundSynth.Clip {
        var left = Self.reverberate(samples, wet: room, delays: [1_116, 1_277, 1_423, 1_571], tap: 389)
        var right = Self.reverberate(samples, wet: room, delays: [1_151, 1_237, 1_471, 1_523], tap: 487)
        Self.removeOffset(&left)
        Self.removeOffset(&right)
        let loudest = max(left.reduce(0) { max($0, abs($1)) }, right.reduce(0) { max($0, abs($1)) }, 1e-9)
        let scale = peak / loudest
        let count = samples.count, tail = min(count, Int(fade * Self.rate))
        func shaped(_ channel: [Double]) -> [Float] {
            channel.indices.map { index in
                let remaining = count - 1 - index
                let window = remaining < tail ? 0.5 - 0.5 * cos(.pi * Double(remaining) / Double(tail)) : 1
                return Float(channel[index] * scale * window)
            }
        }
        return SoundSynth.Clip(left: shaped(left), right: shaped(right))
    }

    private static func reverberate(_ dry: [Double], wet: Double, delays: [Int], tap: Int) -> [Double] {
        var tail = [Double](repeating: 0, count: dry.count)
        for delay in delays {
            var line = [Double](repeating: 0, count: delay)
            var cursor = 0, damped = 0.0
            for index in dry.indices {
                let out = line[cursor]
                damped += 0.55 * (out - damped)
                line[cursor] = dry[index] + damped * 0.72
                cursor = cursor + 1 == delay ? 0 : cursor + 1
                tail[index] += out * 0.4
            }
        }
        for delay in [tap / 2, tap] {
            var line = [Double](repeating: 0, count: delay)
            var cursor = 0
            for index in tail.indices {
                let stored = line[cursor], input = tail[index]
                let out = stored - 0.5 * input
                line[cursor] = input + 0.5 * out
                cursor = cursor + 1 == delay ? 0 : cursor + 1
                tail[index] = out
            }
        }
        return dry.indices.map { dry[$0] + wet * tail[$0] }
    }

    private static func removeOffset(_ channel: inout [Double]) {
        let pole = exp(-2 * .pi * 35 / rate)
        var previousIn = 0.0, previousOut = 0.0
        for index in channel.indices {
            let input = channel[index]
            previousOut = input - previousIn + pole * previousOut
            previousIn = input
            channel[index] = previousOut
        }
    }
}

/// SplitMix64: her açılışta aynı sesler.
private struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next(in range: ClosedRange<Double>) -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        mixed ^= mixed >> 31
        let unit = Double(mixed >> 11) / 0x1p53
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }
}
