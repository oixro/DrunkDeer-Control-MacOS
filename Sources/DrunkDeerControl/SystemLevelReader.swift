import CoreAudio
import CoreGraphics
import DrunkDeerKit
import Foundation

/// Reads the current system output volume and built-in display brightness for the keyboard OSD.
enum SystemLevelReader {
    /// `kAudioHardwareServiceDeviceProperty_VirtualMainVolume` ('vmvc') — the same virtual main
    /// volume the system volume keys adjust, available on the default output device.
    private static let virtualMainVolume = AudioObjectPropertySelector(0x766D7663)

    static func level(for kind: LightingOSD.Kind) -> Double {
        switch kind {
        case .volume:
            return outputVolume()
        case .brightness:
            // Without a readable display (e.g. only a third-party monitor) fall back to a full
            // white flash so the knob still gives visible feedback.
            return displayBrightness() ?? 1.0
        }
    }

    // MARK: Volume

    static func outputVolume() -> Double {
        guard let device = defaultOutputDevice() else { return 0 }
        if isMuted(device) { return 0 }
        var address = AudioObjectPropertyAddress(
            mSelector: virtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(device, &address) else { return 0 }
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume) == noErr else { return 0 }
        return min(max(Double(volume), 0), 1)
    }

    private static func defaultOutputDevice() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        guard status == noErr, device != 0 else { return nil }
        return device
    }

    private static func isMuted(_ device: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(device, &address) else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == noErr else { return false }
        return muted != 0
    }

    // MARK: Brightness

    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32

    /// `DisplayServicesGetBrightness` is a private but stable system function (used by the
    /// built-in brightness keys). It returns an error for displays without software brightness.
    private static let getBrightness: GetBrightnessFn? = {
        let paths = [
            "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
            "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness",
        ]
        for path in paths {
            guard let handle = dlopen(path, RTLD_NOW) else { continue }
            if let symbol = dlsym(handle, "DisplayServicesGetBrightness") {
                return unsafeBitCast(symbol, to: GetBrightnessFn.self)
            }
        }
        return nil
    }()

    static func displayBrightness() -> Double? {
        guard let getBrightness else { return nil }
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return nil }
        // Prefer the built-in panel: brightness keys adjust it even when an external display is main.
        let ordered = ids.sorted { CGDisplayIsBuiltin($0) != 0 && CGDisplayIsBuiltin($1) == 0 }
        for id in ordered {
            var brightness: Float = -1
            if getBrightness(id, &brightness) == 0, brightness >= 0 {
                return min(max(Double(brightness), 0), 1)
            }
        }
        return nil
    }
}
