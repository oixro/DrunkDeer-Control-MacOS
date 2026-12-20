import Testing
@testable import DrunkDeerKit

@Suite struct KnobModifierTests {
    @Test func mapsVolumeKeysToBrightnessKeys() {
        #expect(KnobModifier.brightnessKeyType(forSoundKeyType: KnobModifier.soundUpKeyType) == KnobModifier.brightnessUpKeyType)
        #expect(KnobModifier.brightnessKeyType(forSoundKeyType: KnobModifier.soundDownKeyType) == KnobModifier.brightnessDownKeyType)
        // Mute (7), play/pause (16), brightness keys themselves and anything else pass through.
        #expect(KnobModifier.brightnessKeyType(forSoundKeyType: 7) == nil)
        #expect(KnobModifier.brightnessKeyType(forSoundKeyType: 16) == nil)
        #expect(KnobModifier.brightnessKeyType(forSoundKeyType: 2) == nil)
        #expect(KnobModifier.brightnessKeyType(forSoundKeyType: 3) == nil)
    }

    @Test func classifiesVolumeAndBrightnessKeysForOSD() {
        #expect(KnobModifier.isVolumeKeyType(KnobModifier.soundUpKeyType))
        #expect(KnobModifier.isVolumeKeyType(KnobModifier.soundDownKeyType))
        #expect(KnobModifier.isVolumeKeyType(KnobModifier.muteKeyType))
        #expect(!KnobModifier.isVolumeKeyType(KnobModifier.brightnessUpKeyType))
        #expect(!KnobModifier.isVolumeKeyType(KnobModifier.brightnessDownKeyType))
        #expect(!KnobModifier.isVolumeKeyType(16))
        #expect(KnobModifier.isBrightnessKeyType(KnobModifier.brightnessUpKeyType))
        #expect(KnobModifier.isBrightnessKeyType(KnobModifier.brightnessDownKeyType))
        #expect(!KnobModifier.isBrightnessKeyType(KnobModifier.soundUpKeyType))
        #expect(!KnobModifier.isBrightnessKeyType(KnobModifier.muteKeyType))
    }

    @Test func fnHoldThresholdIgnoresSensorNoise() {
        // Legacy 0.033: Fn reads ~40 at bottom-out, noise is 1–2 counts.
        #expect(KnobModifier.isFnHeld(rawDepth: 0, precision: .legacy) == false)
        #expect(KnobModifier.isFnHeld(rawDepth: 2, precision: .legacy) == false)
        #expect(KnobModifier.isFnHeld(rawDepth: 3, precision: .legacy) == false)
        #expect(KnobModifier.isFnHeld(rawDepth: 8, precision: .legacy) == false)
        #expect(KnobModifier.isFnHeld(rawDepth: 9, precision: .legacy) == true)
        #expect(KnobModifier.isFnHeld(rawDepth: 40, precision: .legacy) == true)
        // OldHighPrec: full scale 200, noise floor below 20.
        #expect(KnobModifier.isFnHeld(rawDepth: 19, precision: .oldHighPrec) == false)
        #expect(KnobModifier.isFnHeld(rawDepth: 49, precision: .oldHighPrec) == false)
        #expect(KnobModifier.isFnHeld(rawDepth: 50, precision: .oldHighPrec) == true)
        #expect(KnobModifier.isFnHeld(rawDepth: 200, precision: .oldHighPrec) == true)
    }
}
