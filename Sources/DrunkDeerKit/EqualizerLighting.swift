import Accelerate
import Foundation

/// Keyboard layout for the audio equalizer: 12 frequency bands mapped to 12 vertical key
/// columns. Each key belongs to exactly one band (its horizontal centre picks the band); inside
/// a band the keys are ordered bottom row first, left to right, so bars rise from the bottom.
public enum EqualizerLayout {
    public static let bandCount = 12
    public static let unitWidth = 16.0
    public static let defaultSolidColorHex = "00FF00"

    /// Normalises a user-supplied RRGGBB colour: strips whitespace and `#`, uppercases, and falls
    /// back to `defaultSolidColorHex` unless exactly six hex digits remain.
    public static func normalizedSolidColorHex(_ raw: String) -> String {
        let hex = raw.filter { !$0.isWhitespace && $0 != "#" }.uppercased()
        guard hex.count == 6, hex.allSatisfy({ $0.isHexDigit }) else { return defaultSolidColorHex }
        return hex
    }

    private static let rowBySlot: [Int: Int] = {
        var map: [Int: Int] = [:]
        for (rowIndex, row) in KeyboardLayout.rows.enumerated() {
            for key in row { map[key.slot] = rowIndex }
        }
        return map
    }()

    /// Horizontal centre of every key in the 16-unit keyboard width. The F-row (14 keys) is
    /// stretched to the full width because on the A75 it spans the whole keyboard.
    private static let centerBySlot: [Int: Double] = {
        var result: [Int: Double] = [:]
        for row in KeyboardLayout.rows {
            let total = row.reduce(0.0) { $0 + $1.width }
            var x = 0.0
            for key in row {
                var center = x + key.width / 2
                if total > 0, total != unitWidth { center = center * unitWidth / total }
                result[key.slot] = center
                x += key.width
            }
        }
        return result
    }()

    /// Slots of every band column, bottom row first, left to right within a row.
    public static let bandSlots: [[Int]] = {
        var collected = [[(row: Int, x: Double, slot: Int)]](repeating: [], count: bandCount)
        for key in KeyboardLayout.flat {
            let center = centerBySlot[key.slot] ?? 0
            let band = min(bandCount - 1, max(0, Int(center / unitWidth * Double(bandCount))))
            collected[band].append((row: rowBySlot[key.slot] ?? 0, x: center, slot: key.slot))
        }
        return collected.map { entries in
            entries
                .sorted { ($0.row > $1.row) || ($0.row == $1.row && $0.x < $1.x) }
                .map(\.slot)
        }
    }()

    /// Animated demo levels (0…1) for the in-app preview while the equalizer is off and no music
    /// is playing: smooth travelling waves with a periodic pulse, deterministic for `time` (s).
    public static func demoLevels(at time: Double) -> [Double] {
        (0..<bandCount).map { band in
            let b = Double(band)
            let wave = sin(time * 1.7 - b * 0.55)
            let fast = sin(time * 4.3 + b * 1.3)
            let slow = sin(time * 0.9 + b * 0.35)
            let pulse = pow(max(0, sin(time * 2.6 + b * 0.12)), 3) * 0.18
            let tilt = 1.0 - (b / Double(max(1, bandCount - 1))) * 0.3
            let raw = (0.42 + 0.26 * wave + 0.16 * fast + 0.12 * slow + pulse) * tilt
            return min(0.95, max(0.05, raw))
        }
    }

    /// Per-key colours (slot → RRGGBB) for the given band levels (0…1). A bar lights complete
    /// keys from the bottom; the next key above the fill glows dimmed by the fractional level so
    /// heights move smoothly. With the `.gradient` theme (default) keys use the green→red
    /// vertical gradient by row; with `.solid` every key uses the normalised `solidColorHex`
    /// colour. The dimming is gamma-corrected (`fraction^(1/2.2)`): the LED duty is linear in
    /// the byte value while perceived brightness is not, so a linear scale made the top key pop
    /// from dark to almost half-bright as soon as the bar entered a new key. With the correction
    /// its apparent brightness grows evenly from 0 to full across the key.
    public static func colors(
        levels: [Double],
        theme: EqualizerColorTheme = .gradient,
        solidColorHex: String = defaultSolidColorHex
    ) -> [Int: String] {
        let solid = normalizedSolidColorHex(solidColorHex)
        var result: [Int: String] = [:]
        result.reserveCapacity(KeyboardLayout.flat.count)
        for key in KeyboardLayout.flat { result[key.slot] = LightingOSD.offColor }
        for band in 0..<bandCount {
            let slots = bandSlots[band]
            guard !slots.isEmpty else { continue }
            let raw = levels.indices.contains(band) ? levels[band] : 0
            let level = raw.isFinite ? min(max(raw, 0), 1) : 0
            let total = level * Double(slots.count)
            let full = min(slots.count, Int(total))
            let fraction = total - Double(full)
            for (index, slot) in slots.enumerated() {
                let base: String
                switch theme {
                case .gradient:
                    base = LightingOSD.volumeGradientHex(rowFromTop: rowBySlot[slot] ?? 0)
                case .solid:
                    base = solid
                }
                if index < full {
                    result[slot] = base
                } else if index == full, fraction > 0 {
                    result[slot] = scaled(base, pow(fraction, 1.0 / 2.2))
                }
            }
        }
        return result
    }

    private static func scaled(_ hex: String, _ factor: Double) -> String {
        guard let value = UInt32(hex, radix: 16) else { return LightingOSD.offColor }
        let clamped = min(max(factor, 0), 1)
        let r = Int((Double((value >> 16) & 0xFF) * clamped).rounded())
        let g = Int((Double((value >> 8) & 0xFF) * clamped).rounded())
        let b = Int((Double(value & 0xFF) * clamped).rounded())
        return String(format: "%02X%02X%02X", min(255, r), min(255, g), min(255, b))
    }
}

/// Turns the ~30 Hz analyser levels into continuous motion for the higher-rate display loop.
/// Every band approaches its target exponentially with a fixed time constant, so the motion is
/// independent of the tick rate; differences below `snapThreshold` snap to the target, which
/// lets the keyboard stop receiving packets once the bars have settled.
public struct EqualizerDisplaySmoother {
    public let bandCount: Int
    /// Time constant in seconds: 63 % of the remaining distance is covered per `timeConstant`.
    public let timeConstant: Double
    /// Remaining distance (in band levels, 1.0 = full column) at which a band snaps to target.
    public let snapThreshold: Double
    public private(set) var levels: [Double]

    public init(
        bandCount: Int = EqualizerLayout.bandCount,
        timeConstant: Double = 0.045,
        snapThreshold: Double = 0.002
    ) {
        self.bandCount = max(1, bandCount)
        self.timeConstant = max(0.001, timeConstant)
        self.snapThreshold = max(0, snapThreshold)
        self.levels = [Double](repeating: 0, count: self.bandCount)
    }

    /// Sets every band to zero (or to the given levels, clamped to 0…1).
    public mutating func reset(to newLevels: [Double]? = nil) {
        levels = [Double](repeating: 0, count: bandCount)
        guard let newLevels else { return }
        for band in 0..<bandCount { levels[band] = Self.clamp(newLevels, band) }
    }

    /// Advances the displayed levels toward `target` by `deltaTime` seconds and returns them.
    /// Non-positive or non-finite `deltaTime` leaves the state untouched.
    @discardableResult
    public mutating func step(toward target: [Double], deltaTime: Double) -> [Double] {
        guard deltaTime > 0, deltaTime.isFinite else { return levels }
        let alpha = 1 - exp(-deltaTime / timeConstant)
        for band in 0..<bandCount {
            let goal = Self.clamp(target, band)
            let current = levels[band]
            let difference = goal - current
            if abs(difference) <= snapThreshold {
                levels[band] = goal
            } else {
                levels[band] = current + difference * alpha
            }
        }
        return levels
    }

    private static func clamp(_ source: [Double], _ band: Int) -> Double {
        guard source.indices.contains(band), source[band].isFinite else { return 0 }
        return min(max(source[band], 0), 1)
    }
}

/// Turns a mono audio buffer into smoothed equalizer band levels (0…1). Log-spaced bands from
/// `minFrequency` to `maxFrequency`; each band's amplitude is the energy of its FFT bins, scaled
/// so a full-scale sine reads ~1.0. A slow-decaying automatic gain control keeps bars tall for
/// quiet music, and asymmetric attack/release smoothing makes them jump on beats and fall back
/// smoothly. One instance is stateful; call `process` once per frame (~30 Hz).
public final class EqualizerSpectrum {
    public let bandCount: Int
    public let sampleRate: Double
    public let fftSize: Int
    public let minFrequency: Double
    public let maxFrequency: Double

    private let log2n: vDSP_Length
    private let fftSetup: FFTSetup
    private var window: [Float]
    private var input: [Float]
    private let realp: UnsafeMutablePointer<Float>
    private let imagp: UnsafeMutablePointer<Float>
    private let magSq: UnsafeMutablePointer<Float>
    private var bandRanges: [(lo: Int, hi: Int)]
    private var levels: [Double]
    private var peak: Double = 0

    /// AGC decay per frame (~30 Hz): 0.985 → half-life ≈ 1.5 s.
    private let peakDecay = 0.985
    /// Below this peak amplitude (full-scale sine ≈ 1) the input counts as silence.
    private let gate = 0.004
    /// Minimum reference for the AGC so near-silence is not amplified into full bars.
    private let minimumReference = 0.02
    private let attack = 0.6
    private let release = 0.12

    public init(
        bandCount: Int = EqualizerLayout.bandCount,
        sampleRate: Double = 48000,
        fftSize: Int = 2048,
        minFrequency: Double = 50,
        maxFrequency: Double = 12000
    ) {
        let size = max(64, fftSize)
        let power = Int(log2(Double(size)).rounded())
        let normalizedSize = 1 << power
        self.bandCount = max(1, bandCount)
        self.sampleRate = sampleRate
        self.fftSize = normalizedSize
        self.minFrequency = minFrequency
        self.maxFrequency = min(maxFrequency, sampleRate / 2)
        self.log2n = vDSP_Length(power)
        self.fftSetup = vDSP_create_fftsetup(vDSP_Length(power), FFTRadix(kFFTRadix2))!
        self.window = [Float](repeating: 0, count: normalizedSize)
        vDSP_hann_window(&window, vDSP_Length(normalizedSize), Int32(vDSP_HANN_DENORM))
        self.input = [Float](repeating: 0, count: normalizedSize)
        let half = normalizedSize / 2
        self.realp = UnsafeMutablePointer<Float>.allocate(capacity: half)
        self.imagp = UnsafeMutablePointer<Float>.allocate(capacity: half)
        self.magSq = UnsafeMutablePointer<Float>.allocate(capacity: half)
        realp.initialize(repeating: 0, count: half)
        imagp.initialize(repeating: 0, count: half)
        magSq.initialize(repeating: 0, count: half)
        self.levels = [Double](repeating: 0, count: max(1, bandCount))

        let ratio = self.maxFrequency / minFrequency
        let binWidth = sampleRate / Double(normalizedSize)
        var ranges: [(lo: Int, hi: Int)] = []
        for band in 0..<self.bandCount {
            let fLo = minFrequency * pow(ratio, Double(band) / Double(self.bandCount))
            let fHi = minFrequency * pow(ratio, Double(band + 1) / Double(self.bandCount))
            let lo = min(half - 1, max(1, Int((fLo / binWidth).rounded())))
            let hi = min(half, max(lo + 1, Int((fHi / binWidth).rounded(.up))))
            ranges.append((lo, hi))
        }
        self.bandRanges = ranges
    }

    deinit {
        realp.deallocate()
        imagp.deallocate()
        magSq.deallocate()
        vDSP_destroy_fftsetup(fftSetup)
    }

    public func reset() {
        levels = [Double](repeating: 0, count: bandCount)
        peak = 0
    }

    /// Band index whose frequency range contains `frequency` (clamped to the first/last band).
    public func bandIndex(forFrequency frequency: Double) -> Int {
        guard frequency > minFrequency else { return 0 }
        guard frequency < maxFrequency else { return bandCount - 1 }
        let t = log(frequency / minFrequency) / log(maxFrequency / minFrequency)
        return min(bandCount - 1, max(0, Int(t * Double(bandCount))))
    }

    /// Analyses the most recent `fftSize` samples (mono) and returns smoothed band levels.
    public func process(samples: [Float]) -> [Double] {
        let n = fftSize
        // Keep the newest samples right-aligned; zero-pad when fewer are available.
        for i in 0..<n { input[i] = 0 }
        let available = min(samples.count, n)
        let sourceStart = samples.count - available
        let destStart = n - available
        for i in 0..<available { input[destStart + i] = samples[sourceStart + i] }
        vDSP_vmul(input, 1, window, 1, &input, 1, vDSP_Length(n))

        input.withUnsafeBufferPointer { buffer in
            buffer.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: n / 2) { complex in
                var split = DSPSplitComplex(realp: realp, imagp: imagp)
                vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(n / 2))
            }
        }
        var split = DSPSplitComplex(realp: realp, imagp: imagp)
        vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
        vDSP_zvmags(&split, 1, magSq, 1, vDSP_Length(n / 2))

        // Hann (denormalized) has mean 0.5 and vDSP's real FFT scales by 2, so 2 / n turns a
        // full-scale sine into ~1.0.
        let scale = 2.0 / Double(n)
        var amplitudes = [Double](repeating: 0, count: bandCount)
        var maxAmplitude = 0.0
        for band in 0..<bandCount {
            let range = bandRanges[band]
            var energy = 0.0
            for bin in range.lo..<range.hi { energy += Double(magSq[bin]) }
            let amplitude = sqrt(energy) * scale
            amplitudes[band] = amplitude
            if amplitude > maxAmplitude { maxAmplitude = amplitude }
        }

        peak = max(maxAmplitude, peak * peakDecay)
        let reference = max(peak, minimumReference)
        let silent = maxAmplitude < gate
        for band in 0..<bandCount {
            let target: Double
            if silent {
                target = 0
            } else {
                let normalized = min(1, amplitudes[band] / reference)
                target = pow(normalized, 0.65)
            }
            let current = levels[band]
            let factor = target > current ? attack : release
            var next = current + (target - current) * factor
            if target == 0, next < 0.002 { next = 0 }
            levels[band] = next
        }
        return levels
    }
}
