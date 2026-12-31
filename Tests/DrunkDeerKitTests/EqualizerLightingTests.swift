import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct EqualizerLightingTests {
    @Test func layoutCoversEveryKeyOnceWithTwelveColumns() {
        let bands = EqualizerLayout.bandSlots
        #expect(bands.count == 12)
        let all = bands.flatMap { $0 }
        #expect(all.count == KeyboardLayout.flat.count)
        #expect(Set(all).count == KeyboardLayout.flat.count)
        #expect(Set(all) == Set(KeyboardLayout.flat.map(\.slot)))
        for band in bands {
            #expect(band.count >= 5)
            #expect(band.count <= 9)
        }
        // Band 0 is the leftmost column, ordered bottom row first: Ctrl, Shift, Caps, Tab, `, Esc.
        #expect(bands[0] == [105, 84, 63, 42, 21, 0])
        // Band 11 is the rightmost column: Right arrow … Del.
        #expect(bands[11].first == 121)
        #expect(bands[11].last == 14)
    }

    @Test func silenceIsDarkAndFullLevelLightsEveryKeyWithVerticalGradient() {
        let dark = EqualizerLayout.colors(levels: Array(repeating: 0, count: 12))
        #expect(dark.count == 82)
        #expect(dark.values.allSatisfy { $0 == "000000" })

        let full = EqualizerLayout.colors(levels: Array(repeating: 1, count: 12))
        #expect(full.values.allSatisfy { $0 != "000000" })
        let band0 = EqualizerLayout.bandSlots[0]
        #expect(full[band0[0]] == "00FF00") // bottom row (Ctrl)
        #expect(full[band0[1]] == "33CC00")
        #expect(full[band0[2]] == "669900")
        #expect(full[band0[3]] == "996600")
        #expect(full[band0[4]] == "CC3300")
        #expect(full[band0[5]] == "FF0000") // top row (Esc)
    }

    @Test func barsFillBottomUpWithFractionalTopKey() {
        var levels = [Double](repeating: 0, count: 12)
        levels[0] = 0.5
        let half = EqualizerLayout.colors(levels: levels)
        let band0 = EqualizerLayout.bandSlots[0]
        #expect(half[band0[0]] == "00FF00")
        #expect(half[band0[1]] == "33CC00")
        #expect(half[band0[2]] == "669900")
        #expect(half[band0[3]] == "000000")
        #expect(half[band0[4]] == "000000")
        #expect(half[band0[5]] == "000000")
        // Other bands stay dark.
        #expect(half[band0[3] + 1] == "000000")

        // 0.55 × 6 keys = 3.3 → three full keys and the fourth at 0.3^(1/2.2) ≈ 0.579 of the colour
        // (gamma-corrected so its perceived brightness grows evenly across the key).
        levels[0] = 0.55
        let partial = EqualizerLayout.colors(levels: levels)
        #expect(partial[band0[3]] == "593B00") // 996600 × 0.3^(1/2.2)
        #expect(partial[band0[4]] == "000000")

        // Even a tiny fraction lights the top key dimly (no 2 % dead zone)…
        levels[0] = 0.505 // 3.03 keys → fraction 0.03
        let tiny = EqualizerLayout.colors(levels: levels)
        #expect(tiny[band0[3]] == "1F1500") // 996600 × 0.03^(1/2.2)
        #expect(tiny[band0[4]] == "000000")

        // …and the top key brightens monotonically as the bar rises through the key.
        func topKeyLevel(_ fraction: Double) -> Int {
            var probe = [Double](repeating: 0, count: 12)
            probe[0] = (3 + fraction) / 6
            let hex = EqualizerLayout.colors(levels: probe)[band0[3]] ?? "000000"
            return Int(hex.prefix(2), radix: 16) ?? 0
        }
        let samples = stride(from: 0.05, through: 0.95, by: 0.1).map(topKeyLevel)
        #expect(zip(samples, samples.dropFirst()).allSatisfy { $0 < $1 })
        #expect(topKeyLevel(0.05) < 0x40) // dim, not a sudden half-bright pop
        #expect(topKeyLevel(0.95) < 0x99) // still below the full "996600"

        // Invalid levels behave like silence.
        let invalid = EqualizerLayout.colors(levels: [.nan, -1, 5, 0.2])
        #expect(invalid.values.contains { $0 != "000000" }) // band 3 at 0.2
        let nanOnly = EqualizerLayout.colors(levels: [.nan, -1])
        #expect(nanOnly.values.allSatisfy { $0 == "000000" })
    }

    @Test func solidThemePaintsEveryKeyWithSelectedColor() {
        let full = EqualizerLayout.colors(
            levels: Array(repeating: 1, count: 12),
            theme: .solid,
            solidColorHex: "FF8800"
        )
        #expect(full.count == 82)
        #expect(full.values.allSatisfy { $0 == "FF8800" })
        // Every band's full column (all rows) uses the solid colour.
        for band in EqualizerLayout.bandSlots {
            #expect(band.allSatisfy { full[$0] == "FF8800" })
        }

        let dark = EqualizerLayout.colors(
            levels: Array(repeating: 0, count: 12),
            theme: .solid,
            solidColorHex: "FF8800"
        )
        #expect(dark.count == 82)
        #expect(dark.values.allSatisfy { $0 == "000000" })
    }

    @Test func solidThemeFractionalTopKeyIsGammaScaled() {
        var levels = [Double](repeating: 0, count: 12)
        levels[0] = 0.55 // 3.3 × 6 keys → three full keys and the fourth at 0.3^(1/2.2)
        let partial = EqualizerLayout.colors(levels: levels, theme: .solid, solidColorHex: "FF8800")
        let band0 = EqualizerLayout.bandSlots[0]
        #expect(partial[band0[0]] == "FF8800")
        #expect(partial[band0[1]] == "FF8800")
        #expect(partial[band0[2]] == "FF8800")
        #expect(partial[band0[3]] == "944F00") // FF8800 × 0.3^(1/2.2)
        #expect(partial[band0[4]] == "000000")
        #expect(partial[band0[5]] == "000000")
        #expect(partial[band0[3] + 1] == "000000") // other bands stay dark

        // Same formula as the gradient: each channel is scaled and rounded, blue (0) stays 0.
        let factor = pow(0.3, 1.0 / 2.2)
        let expected = String(
            format: "%02X%02X%02X",
            Int((255 * factor).rounded()),
            Int((136 * factor).rounded()),
            0
        )
        #expect(partial[band0[3]] == expected)

        // Monotonic gamma-corrected brightening across the key (no sudden half-bright pop).
        func topKeyRed(_ fraction: Double) -> Int {
            var probe = [Double](repeating: 0, count: 12)
            probe[0] = (3 + fraction) / 6
            let hex = EqualizerLayout.colors(levels: probe, theme: .solid, solidColorHex: "FF8800")[band0[3]] ?? "000000"
            return Int(hex.prefix(2), radix: 16) ?? 0
        }
        let samples = stride(from: 0.05, through: 0.95, by: 0.1).map(topKeyRed)
        #expect(zip(samples, samples.dropFirst()).allSatisfy { $0 < $1 })
        #expect(topKeyRed(0.05) < 0x80) // dim, not a sudden half-bright pop
        #expect(topKeyRed(0.95) < 0xFF) // still below the full "FF8800"
    }

    @Test func solidColorHexIsNormalisedAndFallsBackToDefault() {
        #expect(EqualizerLayout.defaultSolidColorHex == "00FF00")
        #expect(EqualizerLayout.normalizedSolidColorHex("#00ff00") == "00FF00")
        #expect(EqualizerLayout.normalizedSolidColorHex("  #fF8800 ") == "FF8800")
        #expect(EqualizerLayout.normalizedSolidColorHex("ff8800") == "FF8800")
        #expect(EqualizerLayout.normalizedSolidColorHex("zzzzzz") == "00FF00")
        #expect(EqualizerLayout.normalizedSolidColorHex("bad") == "00FF00")
        #expect(EqualizerLayout.normalizedSolidColorHex("") == "00FF00")

        let full = Array(repeating: 1.0, count: 12)
        let lower = EqualizerLayout.colors(levels: full, theme: .solid, solidColorHex: "#00ff00")
        #expect(lower.values.allSatisfy { $0 == "00FF00" })
        let invalid = EqualizerLayout.colors(levels: full, theme: .solid, solidColorHex: "zzzzzz")
        #expect(invalid.values.allSatisfy { $0 == "00FF00" })
        let short = EqualizerLayout.colors(levels: full, theme: .solid, solidColorHex: "bad")
        #expect(short.values.allSatisfy { $0 == "00FF00" })
    }

    @Test func demoLevelsAreAnimatedAndInRange() {
        let start = EqualizerLayout.demoLevels(at: 0)
        let later = EqualizerLayout.demoLevels(at: 0.7)
        #expect(start.count == EqualizerLayout.bandCount)
        #expect(start.allSatisfy { $0 >= 0.05 && $0 <= 0.95 })
        #expect(later.allSatisfy { $0 >= 0.05 && $0 <= 0.95 })
        // The demo actually moves over time.
        #expect(zip(start, later).contains { abs($0 - $1) > 0.05 })
        // Every band lights at least one key in the demo pattern.
        let colors = EqualizerLayout.colors(levels: start)
        for band in EqualizerLayout.bandSlots {
            #expect(band.contains { colors[$0] != "000000" })
        }
    }

    @Test func spectrumMapsFrequenciesToLogBands() {
        let spectrum = EqualizerSpectrum(bandCount: 12, sampleRate: 48000, fftSize: 2048)
        #expect(spectrum.bandIndex(forFrequency: 20) == 0)
        #expect(spectrum.bandIndex(forFrequency: 1000) == 6)
        #expect(spectrum.bandIndex(forFrequency: 100) == 1)
        #expect(spectrum.bandIndex(forFrequency: 8000) == 11)
        #expect(spectrum.bandIndex(forFrequency: 30000) == 11)
        var previous = -1
        for frequency in stride(from: 50.0, through: 12000.0, by: 250.0) {
            let band = spectrum.bandIndex(forFrequency: frequency)
            #expect(band >= previous)
            previous = band
        }
    }

    @Test func spectrumDetectsTonesAndFallsBackToSilence() {
        let sampleRate = 48000.0
        let frame = 2048
        func tone(_ frequency: Double, amplitude: Float = 0.8) -> [Float] {
            (0..<frame).map { Float(sin(2 * Double.pi * frequency * Double($0) / sampleRate)) * amplitude }
        }
        func settle(_ spectrum: EqualizerSpectrum, samples: [Float], frames: Int) -> [Double] {
            var levels: [Double] = []
            for _ in 0..<frames { levels = spectrum.process(samples: samples) }
            return levels
        }

        let silence = EqualizerSpectrum(bandCount: 12, sampleRate: sampleRate, fftSize: frame)
        #expect(settle(silence, samples: [Float](repeating: 0, count: frame), frames: 20).allSatisfy { $0 == 0 })

        let low = EqualizerSpectrum(bandCount: 12, sampleRate: sampleRate, fftSize: frame)
        let lowLevels = settle(low, samples: tone(100), frames: 20)
        let lowBand = low.bandIndex(forFrequency: 100)
        #expect(lowLevels[lowBand] > 0.8)
        #expect(lowLevels[11] < 0.1)

        let high = EqualizerSpectrum(bandCount: 12, sampleRate: sampleRate, fftSize: frame)
        let highLevels = settle(high, samples: tone(8000), frames: 20)
        let highBand = high.bandIndex(forFrequency: 8000)
        #expect(highLevels[highBand] > 0.8)
        #expect(highLevels[0] < 0.1)

        // Silence makes the bars fall back smoothly and settle at zero.
        let after = settle(high, samples: [Float](repeating: 0, count: frame), frames: 120)
        #expect(after.allSatisfy { $0 == 0 })
    }

    @Test func displaySmootherInterpolatesMonotonicallyAndSettles() {
        var smoother = EqualizerDisplaySmoother(timeConstant: 0.045, snapThreshold: 0.002)
        var target = [Double](repeating: 0, count: 12)
        target[0] = 0.8
        var previous = 0.0
        var steps = 0
        while smoother.levels[0] != 0.8, steps < 200 {
            smoother.step(toward: target, deltaTime: 1.0 / 60.0)
            let current = smoother.levels[0]
            #expect(current >= previous)
            #expect(current <= 0.8)
            previous = current
            steps += 1
        }
        // The bar reaches its target in several small ~60 Hz steps, not one 33 ms jump.
        #expect(smoother.levels[0] == 0.8)
        #expect(steps > 5)
        #expect(steps < 60)
        #expect(smoother.levels[1...].allSatisfy { $0 == 0 })
        // Once settled, further ticks change nothing, so no packets are sent.
        let settled = smoother.levels
        #expect(smoother.step(toward: target, deltaTime: 1.0 / 60.0) == settled)
    }

    @Test func displaySmootherIsTimeBasedNotTickBased() {
        let target = (0..<12).map { Double($0) / 12.0 }
        var oneStep = EqualizerDisplaySmoother(timeConstant: 0.045, snapThreshold: 0)
        var twoSteps = EqualizerDisplaySmoother(timeConstant: 0.045, snapThreshold: 0)
        let a = oneStep.step(toward: target, deltaTime: 0.033)
        _ = twoSteps.step(toward: target, deltaTime: 0.0165)
        let b = twoSteps.step(toward: target, deltaTime: 0.0165)
        for band in 0..<12 { #expect(abs(a[band] - b[band]) < 1e-12) }

        // A single 60 Hz tick covers noticeably less than half of the distance (no overshoot).
        var fast = EqualizerDisplaySmoother(timeConstant: 0.045, snapThreshold: 0)
        let first = fast.step(toward: Array(repeating: 1.0, count: 12), deltaTime: 1.0 / 60.0)
        #expect(first.allSatisfy { $0 > 0.2 && $0 < 0.4 })
    }

    @Test func displaySmootherIgnoresInvalidTicksAndClampsTargets() {
        var smoother = EqualizerDisplaySmoother(timeConstant: 0.045, snapThreshold: 0.002)
        let initial = smoother.levels
        _ = smoother.step(toward: Array(repeating: 1.0, count: 12), deltaTime: 0)
        _ = smoother.step(toward: Array(repeating: 1.0, count: 12), deltaTime: -1)
        _ = smoother.step(toward: Array(repeating: 1.0, count: 12), deltaTime: .nan)
        _ = smoother.step(toward: Array(repeating: 1.0, count: 12), deltaTime: .infinity)
        #expect(smoother.levels == initial)

        // Out-of-range and non-finite targets are clamped exactly like colors(levels:).
        _ = smoother.step(toward: [.nan, -5, 9, 0.5], deltaTime: 10)
        #expect(smoother.levels[0] == 0)
        #expect(smoother.levels[1] == 0)
        #expect(smoother.levels[2] == 1)
        #expect(abs(smoother.levels[3] - 0.5) <= 0.002)
        #expect(smoother.levels[4] == 0) // missing bands read as silence

        smoother.reset(to: [0.5])
        #expect(smoother.levels[0] == 0.5)
        #expect(smoother.levels[1] == 0)
        smoother.reset()
        #expect(smoother.levels.allSatisfy { $0 == 0 })
    }
}
