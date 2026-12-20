import Foundation
import DrunkDeerKit

@MainActor
extension AppModel {
    func checkFirmware() async {
        guard let dev = device, dev.specs.isSupported else {
            firmware.phase = .failed
            firmware.errorMessage = "Клавиатура не подключена"
            return
        }
        firmwareCheckGeneration += 1
        let generation = firmwareCheckGeneration
        firmware.phase = .checking
        firmware.errorMessage = nil
        let match = DeviceMatch(
            vendorID: dev.descriptor.vendorID,
            productID: dev.descriptor.productID,
            identity: dev.specs.typeBytes
        )

        let outcome = await firmwareService.check(match: match)
        guard generation == firmwareCheckGeneration else { return }
        guard isStillConnected(to: dev) else {
            firmware.phase = .failed
            firmware.errorMessage = "Клавиатура отключилась во время проверки"
            return
        }
        firmware.outcome = outcome
        firmware.evaluation = outcome.evaluation
        firmware.match = outcome.evaluation == nil ? nil : match
        if outcome.evaluation != nil {
            firmware.phase = .result
            firmware.errorMessage = nil
        } else {
            firmware.phase = .failed
            firmware.errorMessage = outcome.errorMessage ?? "Не удалось проверить обновления на сайте DrunkDeer"
        }
    }

    private func isStillConnected(to dev: ConnectedDevice) -> Bool {
        guard let current = device else { return false }
        return current.descriptor.vendorID == dev.descriptor.vendorID
            && current.descriptor.productID == dev.descriptor.productID
            && current.specs.isSupported
    }

    func startFirmwareFlash() {
        guard !isFlashing,
              let evaluation = firmware.evaluation,
              let dev = device,
              dev.specs.isSupported,
              firmware.match == DeviceMatch(vendorID: dev.descriptor.vendorID, productID: dev.descriptor.productID, identity: dev.specs.typeBytes),
              evaluation.compatible.version > dev.specs.firmware else {
            showStatus("Образ не новее установленной прошивки или не совпадает с подключением", .error, autoClear: false)
            return
        }
        firmwareCheckGeneration += 1
        isFlashing = true
        flashProgress = 0
        flashPhase = "Подготовка…"
        lightingDebounceTask?.cancel()
        updateLiveTracking()
        Task { @MainActor [weak self] in
            await self?.runFirmwareFlash(evaluation: evaluation)
        }
    }

    private func runFirmwareFlash(evaluation: FirmwareEvaluation) async {
        await queue.drain()
        let target = evaluation.compatible.version
        var succeeded = false
        do {
            try await session.flash(image: evaluation.compatible.data) { [weak self] progress in
                guard let self else { return }
                self.flashProgress = progress
                self.flashPhase = progress < 1 ? "Передача образа…" : "Перезагрузка…"
            }
            flashPhase = "Ожидание клавиатуры…"
            let deadline = Date().addingTimeInterval(25)
            while Date() < deadline {
                if let current = device, current.specs.firmware == target { break }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            guard let current = device, current.specs.firmware == target else {
                throw HIDError.timeout("Клавиатура не вернулась с прошивкой \(target.display)")
            }
            needsReapply = true
            keyPointsDirty = true
            if remapOverrideCount > 0 { remapDirty = true }
            rtEnabled = current.specs.rapidTrigger
            persist()
            flashProgress = 1.0
            showStatus("Прошивка обновлена до \(target.display)", .success, autoClear: false)
            firmware.phase = .idle
            firmware.evaluation = nil
            firmware.outcome = nil
            firmware.errorMessage = nil
            firmware.match = nil
            succeeded = true
        } catch {
            showStatus(
                "Ошибка прошивки: \(error.localizedDescription). Не отключайте кабель; переподключите клавиатуру и повторите.",
                .error, autoClear: false
            )
            firmware.phase = .failed
            firmware.errorMessage = "Прошивка не завершена. Переподключите клавиатуру и проверьте обновление снова."
        }
        isFlashing = false
        updateLiveTracking()
        if succeeded, isReady {
            Task { await self.checkFirmware() }
        }
    }
}
