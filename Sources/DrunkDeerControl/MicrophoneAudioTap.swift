import AudioToolbox
import AVFoundation
import CoreAudio
import DrunkDeerKit
import Foundation

/// Captures the selected microphone (or the macOS default input) through Audio Queue with small
/// ~11 ms buffers so the equalizer reacts to voice and ambient sounds with minimal latency.
/// Delivers smoothed band levels (~30 Hz) through `onLevels` (called on a background queue).
/// Audio is not recorded or saved — only band loudness is measured.
final class MicrophoneAudioTap: EqualizerAudioInput, @unchecked Sendable {
    enum TapError: LocalizedError {
        case permissionDenied
        case noInputDevice
        case osStatus(OSStatus)

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return "microphone access denied"
            case .noInputDevice:
                return "no microphone input device"
            case .osStatus(let status):
                return "Core Audio status \(status)"
            }
        }
    }

    /// Core Audio UID of the microphone to capture; nil uses the default input device.
    var deviceUID: String?

    /// Receives smoothed band levels (0…1) on the analysis queue.
    var onLevels: (([Double]) -> Void)?

    private(set) var isRunning = false
    /// Core Audio UID of the microphone currently being captured.
    private(set) var activeDeviceUID: String?

    private var audioQueue: AudioQueueRef?
    private var channels = 1
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "local.oixro.drunkdeer-control.equalizer.microphone", qos: .userInteractive)
    private let lock = NSLock()
    private var samples: [Float] = []
    private var spectrum: EqualizerSpectrum?

    private static let maxSamples = 8192
    /// 512 frames ≈ 11 ms at 44.1/48 kHz: keeps voice/sound response snappy without tiny callbacks.
    private static let framesPerBuffer: UInt32 = 512
    private static let bufferCount = 3

    /// TCC status for microphone access.
    static var authorizationStatus: AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .audio)
    }

    /// Shows the system microphone permission prompt when the status is `.notDetermined`.
    static func requestAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    func start() throws {
        if isRunning { return }
        guard Self.authorizationStatus == .authorized else {
            throw TapError.permissionDenied
        }

        let device: MicrophoneDevice
        if let deviceUID {
            guard let selected = MicrophoneCatalog.device(withUID: deviceUID) else {
                throw TapError.noInputDevice
            }
            device = selected
        } else {
            guard let defaultDevice = MicrophoneCatalog.defaultInputDevice() else {
                throw TapError.noInputDevice
            }
            device = defaultDevice
        }
        guard device.sampleRate > 0, device.inputChannels > 0 else {
            throw TapError.noInputDevice
        }
        let channelCount = max(1, device.inputChannels)
        var format = AudioStreamBasicDescription(
            mSampleRate: device.sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: UInt32(MemoryLayout<Float>.size * channelCount),
            mFramesPerPacket: 1,
            mBytesPerFrame: UInt32(MemoryLayout<Float>.size * channelCount),
            mChannelsPerFrame: UInt32(channelCount),
            mBitsPerChannel: 32,
            mReserved: 0
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        var queueRef: AudioQueueRef?
        let createStatus = AudioQueueNewInput(
            &format,
            { userData, queue, buffer, _, _, _ in
                guard let userData else { return }
                let tap = Unmanaged<MicrophoneAudioTap>.fromOpaque(userData).takeUnretainedValue()
                tap.receive(buffer: buffer, queue: queue)
            },
            userData,
            nil,
            nil,
            0,
            &queueRef
        )
        guard createStatus == noErr, let audioQueue = queueRef else {
            throw TapError.osStatus(createStatus)
        }

        var uid = device.uid as CFString
        let deviceStatus = withUnsafePointer(to: &uid) { pointer in
            AudioQueueSetProperty(
                audioQueue,
                kAudioQueueProperty_CurrentDevice,
                pointer,
                UInt32(MemoryLayout<CFString>.size)
            )
        }
        guard deviceStatus == noErr else {
            AudioQueueDispose(audioQueue, true)
            throw TapError.osStatus(deviceStatus)
        }

        let bufferByteSize = Int(Self.framesPerBuffer) * channelCount * MemoryLayout<Float>.size
        for _ in 0..<Self.bufferCount {
            var buffer: AudioQueueBufferRef?
            let allocateStatus = AudioQueueAllocateBuffer(audioQueue, UInt32(bufferByteSize), &buffer)
            guard allocateStatus == noErr, let buffer else {
                AudioQueueDispose(audioQueue, true)
                throw TapError.osStatus(allocateStatus)
            }
            let enqueueStatus = AudioQueueEnqueueBuffer(audioQueue, buffer, 0, nil)
            guard enqueueStatus == noErr else {
                AudioQueueDispose(audioQueue, true)
                throw TapError.osStatus(enqueueStatus)
            }
        }

        lock.lock()
        samples = []
        spectrum = EqualizerSpectrum(
            bandCount: EqualizerLayout.bandCount,
            sampleRate: device.sampleRate,
            fftSize: 2048
        )
        lock.unlock()
        channels = channelCount
        self.audioQueue = audioQueue
        activeDeviceUID = device.uid
        isRunning = true

        let startStatus = AudioQueueStart(audioQueue, nil)
        guard startStatus == noErr else {
            stop()
            throw TapError.osStatus(startStatus)
        }

        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now() + .milliseconds(33), repeating: .milliseconds(33), leeway: .milliseconds(4))
        source.setEventHandler { [weak self] in self?.tick() }
        timer = source
        source.resume()
    }

    func stop() {
        isRunning = false
        activeDeviceUID = nil
        timer?.cancel()
        timer = nil
        if let audioQueue {
            AudioQueueStop(audioQueue, true)
            AudioQueueDispose(audioQueue, true)
            self.audioQueue = nil
        }
        lock.lock()
        samples = []
        spectrum = nil
        lock.unlock()
    }

    private func receive(buffer: AudioQueueBufferRef, queue: AudioQueueRef) {
        defer { AudioQueueEnqueueBuffer(queue, buffer, 0, nil) }
        let byteCount = Int(buffer.pointee.mAudioDataByteSize)
        guard byteCount > 0 else { return }
        let data = buffer.pointee.mAudioData
        let floats = data.assumingMemoryBound(to: Float.self)
        let total = byteCount / MemoryLayout<Float>.size
        let channelCount = max(1, channels)
        let mono: [Float]
        if channelCount == 1 {
            mono = Array(UnsafeBufferPointer(start: floats, count: total))
        } else {
            let frames = total / channelCount
            var mixed = [Float](repeating: 0, count: frames)
            let scale = 1 / Float(channelCount)
            for frame in 0..<frames {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += floats[frame * channelCount + channel]
                }
                mixed[frame] = sum * scale
            }
            mono = mixed
        }
        guard !mono.isEmpty else { return }
        lock.lock()
        samples.append(contentsOf: mono)
        if samples.count > Self.maxSamples {
            samples.removeFirst(samples.count - Self.maxSamples)
        }
        lock.unlock()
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
