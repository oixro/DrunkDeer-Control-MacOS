import Foundation
import DrunkDeerKit

let cliArguments = Array(CommandLine.arguments.dropFirst())

Task { @MainActor in
    let code = await runCLI(cliArguments)
    exit(code)
}
RunLoop.main.run()

@MainActor
func runCLI(_ args: [String]) async -> Int32 {
    guard let command = args.first else {
        printUsage()
        return 64
    }
    switch command {
    case "info":
        return await runInfo(Array(args.dropFirst()))
    case "firmware-check":
        return await runFirmwareCheck(Array(args.dropFirst()))
    case "live-selftest":
        return await runLiveSelfTest()
    case "tracking":
        return await runTracking(Array(args.dropFirst()))
    case "flash-bootloader":
        return await runFlashBootloader(Array(args.dropFirst()))
    case "help", "--help", "-h":
        printUsage()
        return 0
    default:
        print("Unknown command: \(command)")
        printUsage()
        return 64
    }
}

func printUsage() {
    print("""
    ddctl — DrunkDeer Control developer CLI
      ddctl info [--timeout seconds]
      ddctl firmware-check
      ddctl live-selftest
      ddctl tracking [--seconds seconds]
      ddctl flash-bootloader <image.enc>
    """)
}


@MainActor
func waitForSpecs(hid: HIDController, timeout: TimeInterval) async -> DeviceSpecs? {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if hid.isConnected {
            do {
                return try await hid.identify()
            } catch {
                print("identify attempt failed: \(error.localizedDescription)")
                hid.closeCurrentDevice()
            }
        }
        try? await Task.sleep(nanoseconds: 100_000_000)
    }
    return nil
}

@MainActor
func runInfo(_ args: [String]) async -> Int32 {
    var timeout: TimeInterval = 4
    if let index = args.firstIndex(of: "--timeout"), index + 1 < args.count, let value = TimeInterval(args[index + 1]) {
        timeout = value
    }
    let hid = HIDController(pollInterval: 0.25)
    hid.start()
    guard let specs = await waitForSpecs(hid: hid, timeout: timeout), let desc = hid.descriptor else {
        print("device: not found (Input Monitoring permission: \(HIDController.hasListenPermission))")
        hid.stop()
        return 1
    }
    print("device: \(desc.productName)")
    print(String(format: "vid_pid: %04X:%04X", desc.vendorID, desc.productID))
    print("model: \(specs.modelName) (typeCode \(specs.typeCode.map(String.init) ?? "unknown"), bytes \(specs.typeBytes.b4) \(specs.typeBytes.b5) \(specs.typeBytes.b6))")
    print("firmware: \(specs.firmware.display) (\(String(format: "0x%04X", specs.firmware.raw)))")
    print("precision: \(specs.precision.rawValue) supported: \(specs.isSupported)")
    print("flags: rt=\(specs.rapidTrigger) turbo=\(specs.turbo) lw=\(specs.lastWin) rdt=\(specs.rdt) rtMatch=\(specs.rtMatch) autoMatch=\(specs.autoMatch) lwReplace=\(specs.lwReplace)")
    hid.stop()
    return 0
}

@MainActor
func runFirmwareCheck(_ args: [String]) async -> Int32 {
    let service = FirmwareUpdateService()
    let match = DeviceMatch(vendorID: 0x05AC, productID: 0x024F, identity: TypeTriple(0x0B, 0x04, 0x01))
    let outcome = await service.check(match: match)
    if let evaluation = outcome.evaluation {
        print("source: \(evaluation.sourceName) online=\(evaluation.sourceIsOnline) package=\(evaluation.packageVersion ?? "unknown")")
        let image = evaluation.compatible
        print("compatible: folder=\(image.folder) version=\(image.version.display) raw=\(String(format: "0x%04X", image.version.raw))")
        for sibling in evaluation.siblings where sibling.folder != image.folder && sibling.version != image.version {
            print("sibling: folder=\(sibling.folder) version=\(sibling.version.display)")
        }
        return 0
    }
    print("error: \(outcome.errorMessage ?? "Не удалось проверить обновление на сайте")")
    return 1
}

@MainActor
func runLiveSelfTest() async -> Int32 {
    let hid = HIDController(pollInterval: 0.25)
    hid.start()
    let session = DeviceSession(hid: hid)
    let defaults = Array(repeating: KeySetting(), count: 126)
    let restoredKeys = Array(repeating: KeySetting(actuationPoint: 2.0, downstroke: 0.0, upstroke: 0.0), count: 126)
    var initialSpecs: DeviceSpecs?
    var didChangeRT = false
    do {
        guard let specs = await waitForSpecs(hid: hid, timeout: 10) else {
            throw HIDError.deviceNotFound
        }
        initialSpecs = specs
        print("initial: \(specs.modelName) \(specs.firmware.display) rt=\(specs.rapidTrigger) precision=\(specs.precision.rawValue)")
        guard specs.isSupported else { throw DeviceSessionError.unsupportedModel(specs.modelName) }

        print("[1/5] key points")
        try await session.applyKeyPoints(settings: defaults, rtEnabled: specs.rapidTrigger)
        var current = try await session.identify()
        print("  after applyKeyPoints: rt=\(current.rapidTrigger)")

        print("[2/5] rapid trigger toggle")
        try await session.setRapidTrigger(enabled: true, keySettings: defaults)
        didChangeRT = true
        current = try await session.identify()
        guard current.rapidTrigger else { throw HIDError.transport("RT did not turn on") }
        print("  RT after ON: \(current.rapidTrigger)")
        try await session.setRapidTrigger(enabled: false, keySettings: defaults)
        didChangeRT = false
        current = try await session.identify()
        guard !current.rapidTrigger else { throw HIDError.transport("RT did not turn off") }
        print("  RT after OFF: \(current.rapidTrigger)")

        print("[3/5] remap Caps -> Escape, then restore defaults")
        try await session.applyRemap(overrides: [63: .hid(0x29)], rtEnabled: false)
        current = try await session.identify()
        print("  after remap: fw=\(current.firmware.display) rt=\(current.rapidTrigger)")
        try await session.applyRemap(overrides: [:], rtEnabled: false)
        current = try await session.identify()
        print("  after restore: fw=\(current.firmware.display)")

        print("[4/5] lighting Always On b3 -> Off")
        try await session.applyLighting(LightingState(effect: 2, colorIndex: 0, brightness: 3, speed: 0))
        try? await Task.sleep(nanoseconds: 300_000_000)
        try await session.applyLighting(LightingState(effect: 0, colorIndex: 0, brightness: 0, speed: 0))
        try? await Task.sleep(nanoseconds: 200_000_000)
        current = try await session.identify()
        print("  after lighting restore: fw=\(current.firmware.display)")

        print("[5/5] restore key points 2.0/0.0/0.0 and RT off")
        try await session.applyKeyPoints(settings: restoredKeys, rtEnabled: false)
        current = try await session.identify()
        guard !current.rapidTrigger else { throw HIDError.transport("RT unexpectedly on at finish") }
        print("  final: fw=\(current.firmware.display) rt=\(current.rapidTrigger)")

        print("SELFTEST PASS")
        hid.stop()
        return 0
    } catch {
        print("SELFTEST FAIL: \(error.localizedDescription)")
        // Best-effort restore of the original keyboard state.
        if let initialSpecs {
            if didChangeRT { try? await session.setRapidTrigger(enabled: initialSpecs.rapidTrigger, keySettings: defaults) }
            try? await session.applyRemap(overrides: [:], rtEnabled: initialSpecs.rapidTrigger)
            try? await session.applyLighting(LightingState(effect: 0, colorIndex: 0, brightness: 0, speed: 0))
            try? await session.applyKeyPoints(settings: restoredKeys, rtEnabled: initialSpecs.rapidTrigger)
        }
        hid.stop()
        return 1
    }
}

@MainActor
func runTracking(_ args: [String]) async -> Int32 {
    var seconds: TimeInterval = 2.5
    if let index = args.firstIndex(of: "--seconds"), index + 1 < args.count, let value = TimeInterval(args[index + 1]) {
        seconds = max(0.2, value)
    }
    let hid = HIDController(pollInterval: 0.25)
    hid.start()
    let session = DeviceSession(hid: hid)
    var chunks = 0
    var cycles = 0
    var maxRaw: UInt8 = 0
    var activeSlots = Set<Int>()
    var deadband: UInt8 = 0
    hid.onKeyTrackingChunk = { chunk in
        chunks += 1
        for (offset, raw) in chunk.rawDepths.enumerated() {
            if raw > maxRaw { maxRaw = raw }
            if raw >= deadband { activeSlots.insert(chunk.startSlot + offset) }
        }
        if chunk.chunkIndex == KeyTracking.lastChunkIndex { cycles += 1 }
    }
    guard let specs = await waitForSpecs(hid: hid, timeout: 5) else {
        print("tracking: device not found (Input Monitoring permission: \(HIDController.hasListenPermission))")
        hid.stop()
        return 1
    }
    guard specs.isSupported else {
        print("tracking: unsupported model \(specs.modelName)")
        hid.stop()
        return 1
    }
    deadband = KeyTracking.deadband(for: specs.precision)
    print("tracking: \(specs.modelName) fw=\(specs.firmware.display) — нажмите клавиши во время замера")
    session.setKeyTrackingEnabled(true)
    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    session.setKeyTrackingEnabled(false)
    try? await Task.sleep(nanoseconds: 80_000_000)
    hid.stop()
    print("tracking: chunks=\(chunks) cycles=\(cycles) max_raw=\(maxRaw) active_slots=\(activeSlots.sorted())")
    return cycles > 0 ? 0 : 1
}


@MainActor
func runFlashBootloader(_ args: [String]) async -> Int32 {
    guard let path = args.first else {
        print("usage: ddctl flash-bootloader <image.enc>")
        return 64
    }
    let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    guard let data = try? Data(contentsOf: url) else {
        print("flash-bootloader: cannot read \(url.path)")
        return 1
    }
    let hid = HIDController(pollInterval: 1.0)
    do {
        try await hid.recoverFlash(image: data, fileName: url.lastPathComponent) { progress in
            let pct = Int((progress * 100).rounded())
            if pct % 10 == 0 { print("progress \(pct)%") }
        }
        print("flash-bootloader: OK")
        return 0
    } catch {
        print("flash-bootloader: FAILED: \(error.localizedDescription)")
        return 1
    }
}
