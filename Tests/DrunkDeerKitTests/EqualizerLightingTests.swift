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

        // 0.55 × 6 keys = 3.3 → three full keys and the fourth at 30 % brightness.
        levels[0] = 0.55
        let partial = EqualizerLayout.colors(levels: levels)
        #expect(partial[band0[3]] == "2E1F00") // 996600 × 0.3
        #expect(partial[band0[4]] == "000000")

        // Invalid levels behave like silence.
        let invalid = EqualizerLayout.colors(levels: [.nan, -1, 5, 0.2])
        #expect(invalid.values.contains { $0 != "000000" }) // band 3 at 0.2
        let nanOnly = EqualizerLayout.colors(levels: [.nan, -1])
        #expect(nanOnly.values.allSatisfy { $0 == "000000" })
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
}
