import CoreAudio
import DrunkDeerKit
import Foundation

/// Captures the system output mix through a Core Audio process tap (macOS 14.2+) and delivers
/// smoothed equalizer band levels (~30 Hz) through `onLevels` (called on a background queue).
/// The tap does not reroute or mute the audio — the user keeps hearing it.
final class SystemAudioTap: EqualizerAudioInput, @unchecked Sendable {
    enum TapError: LocalizedError {
        case osStatus(OSStatus)
        case formatUnavailable

        var errorDescription: String? {
            switch self {
            case .osStatus(let status):
                return "Core Audio status \(status)"
            case .formatUnavailable:
                return "tap format unavailable"
            }
        }
    }

    /// Receives smoothed band levels (0…1) on the analysis queue.
    var onLevels: (([Double]) -> Void)?

    private(set) var isRunning = false

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "local.oixro.drunkdeer-control.equalizer", qos: .userInteractive)
    private let lock = NSLock()
    private var samples: [Float] = []
    private var spectrum: EqualizerSpectrum?

    private static let maxSamples = 8192

    func start() throws {
        if isRunning { return }
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.name = "DrunkDeer Control Equalizer"
        description.isPrivate = true
        description.muteBehavior = .unmuted

        var tap = AudioObjectID(kAudioObjectUnknown)
        let tapStatus = AudioHardwareCreateProcessTap(description, &tap)
        guard tapStatus == noErr else { throw TapError.osStatus(tapStatus) }

        var formatAddress = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var format = AudioStreamBasicDescription()
        var formatSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let formatStatus = AudioObjectGetPropertyData(tap, &formatAddress, 0, nil, &formatSize, &format)
        guard formatStatus == noErr, format.mSampleRate > 0 else {
            AudioHardwareDestroyProcessTap(tap)
            throw TapError.formatUnavailable
        }

        let aggregateDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "DrunkDeer Control Equalizer",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[String: Any]](),
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: description.uuid.uuidString,
            ]],
        ]
        var aggregate = AudioObjectID(kAudioObjectUnknown)
        let aggregateStatus = AudioHardwareCreateAggregateDevice(aggregateDescription as CFDictionary, &aggregate)
        guard aggregateStatus == noErr else {
            AudioHardwareDestroyProcessTap(tap)
            throw TapError.osStatus(aggregateStatus)
        }

        lock.lock()
        samples = []
        spectrum = EqualizerSpectrum(bandCount: EqualizerLayout.bandCount, sampleRate: format.mSampleRate, fftSize: 2048)
        lock.unlock()

        var proc: AudioDeviceIOProcID?
        let blockStatus = AudioDeviceCreateIOProcIDWithBlock(&proc, aggregate, nil) { [weak self] _, inData, _, _, _ in
            guard let self else { return }
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
            var mono: [Float] = []
            for buffer in buffers {
                guard let data = buffer.mData else { continue }
                let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
                guard count > 0 else { continue }
                let pointer = data.assumingMemoryBound(to: Float.self)
                let channels = max(1, Int(buffer.mNumberChannels))
                if channels == 1 {
                    mono.append(contentsOf: UnsafeBufferPointer(start: pointer, count: count))
                } else {
                    let frames = count / channels
                    mono.reserveCapacity(mono.count + frames)
                    for frame in 0..<frames {
                        var sum: Float = 0
                        for channel in 0..<channels { sum += pointer[frame * channels + channel] }
                        mono.append(sum / Float(channels))
                    }
                }
            }
            self.lock.lock()
            self.samples.append(contentsOf: mono)
            if self.samples.count > Self.maxSamples {
                self.samples.removeFirst(self.samples.count - Self.maxSamples)
            }
            self.lock.unlock()
        }
        guard blockStatus == noErr, let proc else {
            AudioHardwareDestroyAggregateDevice(aggregate)
            AudioHardwareDestroyProcessTap(tap)
            throw TapError.osStatus(blockStatus)
        }

        let startStatus = AudioDeviceStart(aggregate, proc)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(aggregate, proc)
            AudioHardwareDestroyAggregateDevice(aggregate)
            AudioHardwareDestroyProcessTap(tap)
            throw TapError.osStatus(startStatus)
        }

        tapID = tap
        aggregateID = aggregate
        procID = proc
        isRunning = true

        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now() + .milliseconds(33), repeating: .milliseconds(33), leeway: .milliseconds(4))
        source.setEventHandler { [weak self] in self?.tick() }
        timer = source
        source.resume()
    }

    func stop() {
        timer?.cancel()
        timer = nil
        if aggregateID != kAudioObjectUnknown, let procID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        if aggregateID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
        }
        aggregateID = kAudioObjectUnknown
        tapID = kAudioObjectUnknown
        procID = nil
        lock.lock()
        samples = []
        spectrum = nil
        lock.unlock()
        isRunning = false
    }

    private func tick() {
        lock.lock()
        let current = samples
        let analyzer = spectrum
        lock.unlock()
        guard let analyzer else { return }
        let levels = analyzer.process(samples: current)
        onLevels?(levels)
    }
}
