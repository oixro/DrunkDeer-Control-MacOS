import AppKit
import ApplicationServices
import CoreGraphics
import DrunkDeerKit

private func knobEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<KnobBrightnessMonitor>.fromOpaque(refcon).takeUnretainedValue()
    return MainActor.assumeIsolated {
        monitor.handle(type: type, event: event)
    }
}

/// Intercepts system volume key events coming from the A75 knob while Fn is held and turns
/// them into standard brightness-key events. When Fn is not held (or the modifier is off) the
/// original volume events pass through untouched. Every volume/brightness key-down is also
/// reported through `onKeyDown` so the app can show the keyboard level indicator (OSD).
@MainActor
final class KnobBrightnessMonitor {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var fnHeld = false
    private var suppressedUp = false
    private var suppressedDown = false

    /// Called for every volume (0/1/7) or brightness (2/3) key-down seen by the tap, including
    /// the brightness keys this monitor posts for Fn + knob.
    var onKeyDown: ((Int) -> Void)?

    private(set) var isRunning = false

    static var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Creates the event tap. Returns false when Accessibility access has not been granted yet
    /// (or the tap cannot be created), in which case volume keys keep working normally.
    @discardableResult
    func start() -> Bool {
        if isRunning, tap != nil { return true }
        guard AXIsProcessTrusted() else {
            isRunning = false
            return false
        }
        let mask = CGEventMask(1 << 14) // NX_SYSDEFINED
        guard let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: knobEventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            isRunning = false
            return false
        }
        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: created, enable: true)
        tap = created
        source = runLoopSource
        isRunning = true
        suppressedUp = false
        suppressedDown = false
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        tap = nil
        source = nil
        isRunning = false
        suppressedUp = false
        suppressedDown = false
    }

    func setFnHeld(_ held: Bool) {
        fnHeld = held
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let passthrough = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return nil
        }
        guard type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8 else {
            return passthrough
        }
        let data1 = ns.data1
        let keyType = Int((data1 & 0xFFFF_0000) >> 16)
        let flags = Int((data1 & 0x0000_FF00) >> 8)
        let isDown = flags == 0x0A
        let isUp = flags == 0x0B

        if KnobModifier.isBrightnessKeyType(keyType) {
            if isDown { onKeyDown?(keyType) }
            return passthrough
        }
        guard KnobModifier.isVolumeKeyType(keyType) else { return passthrough }

        if isDown {
            if fnHeld, let brightnessKey = KnobModifier.brightnessKeyType(forSoundKeyType: keyType) {
                if keyType == KnobModifier.soundUpKeyType { suppressedUp = true } else { suppressedDown = true }
                postBrightnessKey(brightnessKey)
                onKeyDown?(brightnessKey)
                return nil
            }
            onKeyDown?(keyType)
            return passthrough
        }
        if isUp, keyType == KnobModifier.soundUpKeyType || keyType == KnobModifier.soundDownKeyType {
            let suppressed = keyType == KnobModifier.soundUpKeyType ? suppressedUp : suppressedDown
            if keyType == KnobModifier.soundUpKeyType { suppressedUp = false } else { suppressedDown = false }
            return suppressed ? nil : passthrough
        }
        return passthrough
    }

    private func postBrightnessKey(_ keyType: Int) {
        for isDown in [true, false] {
            let flags = isDown ? 0x0A : 0x0B
            let data1 = (keyType << 16) | (flags << 8)
            guard let nsEvent = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ), let cgEvent = nsEvent.cgEvent else { continue }
            cgEvent.post(tap: .cghidEventTap)
        }
    }
}
