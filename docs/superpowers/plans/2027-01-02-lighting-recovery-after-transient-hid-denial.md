# Автовосстановление подсветки после временного запрета HID (v1.1.6)

## Симптом и причина

- 2027-01-02 около 16:23:45 у пользователя «зависла подсветка»: клавиатура осталась на
  последнем кадре эквалайзера, хотя превью в приложении продолжало анимироваться.
- Диагностика (процесс PID 40804, `dist/DrunkDeer Control.app`, v1.1.5):
  - `IOHIDLibUserClient` клавиатуры (`0x100003b7a`): `SetReportCnt = 73372` замерзает с ~16:23:45,
    `SetReportErrCnt = 2`;
  - kernel-лог: два отказа `setReport failed: 0xe00002e2` (`kIOReturnNotPermitted`) в 16:22:58 и
    16:23:45, перед ними — `DrunkDeerControl is not entitled for IOHIDLibUserClient keyboard access`;
  - оба окна (16:22:58–16:23:04.9 и 16:23:45–16:23:49.4) совпадают с активацией системного
    **Secure Event Input** (`secureTextInput`; первый случай — password-sheet Apple ID в Music,
    второй — активное защищённое поле). В эти окна ядро запрещает `SetReport` всем keyboard-HID
    клиентам без приватного entitlement; `SetReport` в этот момент писал только DrunkDeerControl.
  - после первой ошибки (16:22:58) пользователь в 16:23:08–09 кликал в UI (перезапуск tap →
    `scheduleLightingPush` → `pushLighting`), подсветка возобновилась; после второй ошибки
    (16:23:45) восстановления уже не было.
- Ошибка в коде: в `runEqualizerLoop` (`AppModel+Equalizer.swift`) и `runAnalogLightingLoop`
  (`AppModel+AnalogLighting.swift`) `catch` сбрасывает `equalizerShownColors`/`analogShownColors`
  в `nil` и выходит из цикла. `isEqualizerActive`/`isAnalogPressLightingActive` требуют
  `shown != nil`, поэтому `scheduleEqualizerUpdate()`/`scheduleAnalogLightingUpdate()` больше
  никогда не запускают отправку; автоповтора baseline нет. В `pushLighting` есть только один
  `recoverConnection()` для `HIDError.transport`, но не для временного `kIOReturnNotPermitted`.
- Похожая проблема у live-tracking: `HIDController.sendTrackingStart` глотает ошибку `rawSend`
  (`trackingRunning = false`), и после временного `.notPermitted` поток `0xB6 03 01` сам не
  перезапускается (страдают карта глубин, Fn + ноб, аналоговая подсветка нажатия).
- Побочное наблюдение (не причина зависания, в патч не входит): при развёрнутом превью главный
  поток почти на 100 % занят перерисовкой `EqualizerPreviewView` (82 плитки на каждый 16-мс тик
  `syncEqualizerDisplayLoop`), CPU процесса 40–49 %, CoreAudio пишет `skipping cycle due to overload`.

## Решение

1. **DrunkDeerKit (`HIDError` / `HIDController`)**
   - Новый случай `HIDError.notPermitted` с локализованным описанием через `KitL10n.t`
     (ru: «macOS не разрешила запись в клавиатуру (возможно, включён защищённый ввод)»,
     en: “macOS did not permit writing to the keyboard (secure input may be active)”).
   - Статический хелпер `HIDError.setReportFailure(_ result: IOReturn) -> HIDError`:
     `kIOReturnNotPermitted` → `.notPermitted`, иначе `.transport("SetReport \(result)")`.
   - `HIDController.rawSend` использует этот хелпер вместо безусловного `.transport`.
   - `HIDController.sendTrackingStart`: при ошибке `rawSend` не просто сбрасывать
     `trackingRunning = false`, а планировать повтор (`scheduleTrackingRetry()` — тот же
     `trackingWatchdogTask`/поколение, проверки `trackingWanted && !trackingRunning
     && trackingOperationDepth == 0 && generation == && device != nil && !isFlashing`) →
     `sendTrackingStart()`. Так поток сам оживает после окончания secure input; отмена — как у
     существующего watchdog (`stopTrackingStream`, `closeCurrentDevice`). Задержка повторяется с
     экспоненциальным backoff (`trackingRetryDelay`: 150 → 300 → 600 → 1000 мс, далее 1 с;
     сбрасывается к 150 мс в `startTrackingStream()` и при успешном `sendTrackingStart()`), чтобы
     не засорять kernel-log при длительном secure input.
2. **`pushLighting`** (`AppModel+Operations.swift`)
   - Сигнатура `pushLighting(announce: Bool = true, reportsErrors: Bool = true)`: при
     `reportsErrors == false` ошибка не показывается в статусе (`announce: false` подавляет успех).
   - Успех: `lightingRecoveryPending = false`, снять свой error-статус, если он всё ещё показан
     (`lightingErrorStatusID`: в `catch` при показе ошибки запомнить `status?.id`; на успехе, если
     `status?.id == lightingErrorStatusID`, `status = nil`), затем `cancelLightingRecovery()`.
   - `catch`: `catch is CancellationError` тихо выходит; ошибка показывается только при
     `reportsErrors` (запомнив id); для не-`.transport` ошибок (`notPermitted`, `notConnected`,
     `notOpen`, `disconnected`, `busy`) выставить `lightingRecoveryPending = true` и
     `scheduleLightingRecovery()` только если `isReady && !isFlashing` (если клавиатура ушла во
     время push, recovery не переармируется — baseline отправит следующее подключение). Для
     `.transport` — прежняя ветка `recoverConnection()` + `lightingRetryScheduled` (без
     recovery-цикла); `lightingRetryScheduled` НЕ сбрасывается в `deviceClosed()` (иначе
     синхронный `recoverConnection()` → `deviceClosed()` снимал бы флаг и при устойчивой
     `.transport` ошибке получался бесконечный reconnect-цикл) — флаг сбрасывается только
     успешным `pushLighting`, т.е. одно переподключение до успеха.
3. **Автовосстановление baseline** (`AppModel.swift` + `AppModel+Operations.swift`)
   - В `AppModel`: `var lightingRecoveryTask: Task<Void, Never>?`,
     `var lightingRecoveryGeneration = 0`, `var lightingRecoveryPending = false`,
     `var lightingErrorStatusID: UUID?`.
   - `static let lightingRecoveryInterval: UInt64 = 1_000_000_000` (1 с).
   - `func scheduleLightingRecovery()` (идемпотентно: если задача уже есть — выход):
     - `lightingRecoveryGeneration &+= 1`, захват поколения;
     - `Task { [weak self] in while !Task.isCancelled { try? await Task.sleep(...); guard let self,
       !Task.isCancelled, self.lightingRecoveryGeneration == generation else { return };
       guard self.lightingRecoveryPending else { break }; guard self.isReady else { break };
       guard !self.isFlashing, !self.osdActive else { continue };
       await self.pushLighting(announce: false, reportsErrors: false) } ... }`
       — проверка отмены/поколения сразу после сна (сон при отмене бросает мгновенно), `while`
       проверяет отмену и после `await pushLighting`; при `!isReady` цикл выходит (baseline
       поднимет следующее подключение через `identifyAndAttach`), в конце при совпадении
       поколения `lightingRecoveryTask = nil` и `lightingRecoveryPending = false`.
     - Ошибка внутри `pushLighting` оставляет `lightingRecoveryPending == true` (для `.transport`
       сработает reconnect, `deviceClosed` отменит recovery), успех — снимает флаг и отменяет задачу.
     - `DeviceSession.withDevice`: `try Task.checkCancellation()` сразу после `await acquire()` (до
       `suspendKeyTracking` и body), чтобы отменённая recovery-задача не отправила запоздалый
       baseline после успешного push другой задачи; `pushLighting` и оба цикла ловят
       `CancellationError` отдельно и не переармируют recovery.
   - `func cancelLightingRecovery()`: `lightingRecoveryPending = false`, поколение +1, отменить
     задачу, `lightingRecoveryTask = nil`.
   - Вызовы `cancelLightingRecovery()`: `deviceClosed()`, `onPermissionDenied` (в `AppModel.init`),
     старт прошивки (там, где `cancelLightingOSD(restore: false)` в `AppModel+Firmware.swift`).
     В `cancelEqualizerLighting()`/`cancelAnalogLighting()` не отменять (pending должен дожить до
     успешного baseline, например после OSD-restore или выключения эквалайзера).
4. **Циклы**
   - `runEqualizerLoop`: `catch is CancellationError { break }` перед общим `catch`; в общем
     `catch`: `equalizerShownColors = nil`, затем только при `isReady && !isFlashing` —
     `lightingRecoveryPending = true; scheduleLightingRecovery()`, затем `break`.
   - `runAnalogLightingLoop`: то же с `analogShownColors = nil`.
   - `cancelLightingOSD(restore: true)` уже идёт через `pushLighting(announce: false)` — при
     `.notPermitted` сработает общий pending/recovery (покрывает и обычные эффекты).
5. **Тесты** (`Tests/DrunkDeerKitTests/HIDErrorTests.swift`, Swift Testing; `import IOKit`)
   - `setReportFailure(kIOReturnNotPermitted) == .notPermitted`;
   - `setReportFailure(kIOReturnNotOpen) == .transport("SetReport \(kIOReturnNotOpen)")`;
   - описание `.notPermitted` непустое.
   - Логика recovery-цикла юнит-тестами не покрывается (AppModel UI-слой) — приёмка по сборке и ревью.
6. **Версия и документация**
   - `Resources/Info.plist`: `1.1.5 → 1.1.6`, `CFBundleVersion` `32 → 33`.
   - `AGENTS.md`: раздел «Автовосстановление подсветки после временного запрета HID (v1.1.6)» —
     симптом, причина (secure input, `0xe00002e2`, окна 16:22:58–16:23:04.9 и 16:23:45–16:23:49.4),
     ошибка в циклах и tracking, исправление, тесты, версия.
   - `README.md`, `README.ru.md`: текущая версия 1.1.6, запись в журнале проверки/истории.
   - Этот план.

## Файлы

- `Sources/DrunkDeerKit/HIDController.swift` (HIDError, rawSend, tracking retry с backoff).
- `Sources/DrunkDeerKit/DeviceSession.swift` (`Task.checkCancellation()` в `withDevice` после
  `acquire()`).
- `Sources/DrunkDeerControl/AppModel.swift`, `AppModel+Operations.swift`, `AppModel+Equalizer.swift`,
  `AppModel+AnalogLighting.swift`, `AppModel+Firmware.swift`.
- `Tests/DrunkDeerKitTests/HIDErrorTests.swift` (новый).
- `Resources/Info.plist`, `AGENTS.md`, `README.md`, `README.ru.md`,
  `docs/superpowers/plans/2027-01-02-lighting-recovery-after-transient-hid-denial.md`.

## Проверка

1. `swift test` — 108 + 3 = 111 тестов в 17 сьютах.
2. `scripts/build-app.sh`; `codesign --verify --deep --strict "dist/DrunkDeer Control.app"`;
   версия в бандле `1.1.6` / `33`.
3. Ревью кода: гонки отмены/поколений, отсутствие reconnect при `.notPermitted`, сохранение
   поведения `.transport`, очистка статуса, отсутствие циклов/утечек.
4. Живой сценарий (secure input) интерактивно не воспроизводится в рамках QA; проверка — тесты,
   сборка, ревью. Текущая зависшая подсветка у пользователя восстановится после перезапуска
   приложения (или переключения эквалайзера) — baseline уйдёт заново.
5. Коммит, push, релиз v1.1.6 (AutoDeploy / вручную при необходимости).

## Результаты выполнения (2027-01-02)

- `swift test` — **111 тестов в 17 сьютах**, exit 0 (добавлен `HIDErrorTests`).
- `scripts/build-app.sh` — успешно; `codesign --verify --deep --strict "dist/DrunkDeer Control.app"`
  — успешно; версия бандла `1.1.6` / `33`; `plutil -lint Resources/Info.plist` — OK;
  `git diff --check` — чисто.
- Живой сценарий (Secure Event Input) интерактивно не воспроизводился; recovery-циклы
  проверены ревью кода и сборкой (логика AppModel вне юнит-тестов).
- Правки по ревью (2027-01-02): переарминг recovery только при `isReady && !isFlashing` и выход
  цикла при `!isReady` (без вечного 1-Гц цикла и дублей baseline после отключения/отказа
  разрешения/старта прошивки); `catch is CancellationError` в `pushLighting` и обоих циклах +
  `try Task.checkCancellation()` в `DeviceSession.withDevice` после `await acquire()`;
  `lightingRetryScheduled` не сбрасывается в `deviceClosed()` (одно переподключение до
  успешного push вместо бесконечного цикла при устойчивой `.transport` ошибке); backoff
  `scheduleTrackingRetry` 150 мс → 1 с. Повторные проверки: `swift test` — 111 в 17 сьютах,
  сборка/`codesign`/версия бандла 1.1.6 (33) — успешно.
