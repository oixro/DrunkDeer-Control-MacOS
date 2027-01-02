# DrunkDeer Control — правила работы

## Версионирование

- Каждая новая фича (или заметное изменение поведения) увеличивает **patch-версию**:
  `1.0.0 → 1.0.1 → 1.0.2 → …`.
- Minor/major (`1.1`, `2.0`) меняются **только по прямому указанию пользователя**.
- Единственный источник версии — `Resources/Info.plist`:
  - `CFBundleShortVersionString` — версия (`1.0.2`);
  - `CFBundleVersion` — увеличивать на 1 при каждом патче.
  Сайдбар читает версию из бандла (`Bundle.main`), не хардкодить её в Swift-коде.
- В одном ответе/коммите на одну новую фичу — один шаг patch-версии.

## Проверка после изменений

```bash
swift test
scripts/build-app.sh
codesign --verify --deep --strict "dist/DrunkDeer Control.app"
```

- Приложение для проверки запускать напрямую из бандла:
  `dist/DrunkDeer Control.app/Contents/MacOS/DrunkDeerControl --dark`
  (запуск из Finder/`open` может не унаследовать разрешение «Мониторинг ввода»).
- После проверки — `git add -A && git commit && git push origin main`.

## Прошивка и режимы клавиатуры

- Образы прошивки для режимов **Mac** (`05AC:024F`, папка `A75_ANSI_MAC`) и **Windows**
  (`352D:2383`, папка `A75_ANSI_WIN`) разные; версии могут отличаться. Если в другом режиме
  есть более новая версия, всегда явно говорить пользователю переключить клавиатуру:
  **Fn2 + W** — Windows, **Fn2 + M** — Mac.
- Вход в загрузчик: 64-байтовый отчёт `04 A5 01` с добивкой **0xFF**; загрузчик — `352D:1101`
  («RY USB Adapter»), для его поиска нужен отдельный запланированный `IOHIDManager`.
- Перед прошивкой из приложения убедиться, что Parallels/Windows VM не перехватывает USB
  (иначе «RY USB Adapter» уходит в VM и приложение его не видит).

## Функции официального веб-драйвера (v1.0.5)

- **RDT (Release Dual-Trigger / DKS) и Last Win (SOCD)** для A75 (0.039, oldHighPrec) сохраняются
  в `PersistedState.rdtGroups` / `lwGroups` (до 5 групп) и пишутся legacy-путём официального
  веб-драйвера: пары становятся `keyType = 4` записями в базовом слое remap-таблицы
  (`[slot, 0xF8, rtpNumber, groupNumber, posInGroup, rtFlag]`), после 42 remap-пакетов идёт
  `0xAA 0x00 0x01`, затем authority-пары `0xA7/0xA8` (сначала для RTP-пар, затем для override).
  `0xFC 0x03` (create-rdt) и `0xFC 0x0A` для A75 не используются — это путь только X60/Ultra/Master.
- RDT/LW включают RT и выключают друг друга; `lwReplace` отправляется `0xFC 0x0B` без ACK.
- **«Своя подсветка»** — wire code 19: 7 пакетов `0xAE 0x01 0x00 0x00 0x13 0x06 <brightness> 0xFF`
  с группами `[128+ledValue, R, G, B]` в визуальном порядке клавиш A75 (у End `ledValue = 99`,
  не remap-слот 100), терминатор `0xFF` после последней клавиши пакета.
- **Профили** — локальные `ConfigurationProfile` в `state.json` (не на клавиатуре), с экспортом и
  импортом JSON; активный профиль синхронизируется с live-полями в `AppModel.persist()`.
- **Смена режима Mac/Windows по USB недоступна** — только физические Fn2 + W / Fn2 + M; клик по
  бейджу режима показывает подсказку.

## Локализация и тема (v1.0.6)

- `AppLanguage` (`ru`/`en`) и `AppTheme` (`system`/`light`/`dark`) хранятся в `PersistedState`
  (`language`, `theme`), по умолчанию — русский и системная тема.
- Все строки интерфейса оборачиваются в `L10n.t("русский", "english")`; фиксированные строки
  каталогов DrunkDeerKit (эффекты, опции раскладки, секции HID, иконки строки меню, цвета) —
  через `L10n.catalog(...)`; ошибки DrunkDeerKit — через `KitL10n.t(...)` (язык выставляется в
  `AppModel.setLanguage`). Автогенерируемые имена профилей «Профиль N» показываются как
  «Profile N» через `L10n.profileName(...)`.
- Тема применяется в `AppDelegate.applyTheme` через `NSApp.appearance` (`nil` для системной,
  `.aqua`/`.darkAqua` для светлой/тёмной); окно/попавер/меню следуют ей сразу.
- При добавлении новых строк интерфейса сразу добавлять обе локализации (ru/en).

## Иконка в строке меню (v1.0.7)

- В `StatusBarIconCatalog` добавлены template-варианты иконки приложения: `app-icon.fill`
  («Иконка приложения · залитая», по умолчанию) и `app-icon` («Иконка приложения», контурная).
  Это монохромные alpha-mask PNG (`Resources/StatusBarIcon*.png` и `StatusBarIconFill*.png`,
  1x/2x/3x, генерируются `swift scripts/make-status-icon.swift`), которые система перекрашивает
  как SF Symbols; в `AppDelegate.applyStatusItemIcon` они ставятся с `isTemplate = true`.
- `scripts/build-app.sh` копирует все шесть PNG в `Contents/Resources`.
- При добавлении новых иконок строки меню сохранять монохромный template-стиль (залитый или
  контурный), а не цветную иконку.

## Подсветка: подтверждения и синхронизация (v1.0.8)

- Каждый пакет `0xAE` (обычный режим и 7 пакетов «Своей подсветки») подтверждается клавиатурой
  (`04 AE 01 …`). `DeviceSession.applyLighting` отправляет пакеты через `hid.request(...,
  expect: 0xAE, timeout: 0.5)` последовательно (таймаут ACK не считается ошибкой), а не
  пачкой с 8 мс — иначе клавиатура может потерять часть пакетов или выдать `SetReport`.
- При подключении клавиатуры (`AppModel.identifyAndAttach`) сохранённая подсветка отправляется
  на клавиатуру: identity A75 не сообщает текущий эффект, поэтому иначе UI и клавиатура
  расходились после перезапуска/сбоя.
- При `HIDError.transport` в `pushLighting` выполняется одно переподключение
  (`HIDController.recoverConnection()`) и повторное применение подсветки.
- «Подсветка нажатия» (код 5) не имеет скорости (как в веб-драйвере: `supportsSpeed = false`).

## Индикатор громкости и яркости на клавиатуре (v1.0.9)

- Первая функция раздела «Анимации от приложения»: при вращении ноба клавиатура на 1,2 с
  показывает уровень, затем возвращается сохранённый эффект. Громкость — градиент от зелёного
  к красному снизу вверх, яркость — белая заливка снизу вверх; заполнение идёт по клавишам
  снизу вверх (`LightingOSD.fillOrder` = строки `KeyboardLayout.rows` в обратном порядке,
  слева направо), число горящих клавиш = `round(level × 82)`.
- Кадры индикатора — обычные пакеты «Своей подсветки» (wire code 19, 7 пакетов по ACK через
  `session.applyLighting`), но отправляются напрямую из OSD-цикла (не через `enqueue`), чтобы
  не показывать «Выполняется…» и не копить очередь: цикл ждёт каждый кадр и шлёт новый только
  при изменении уровня. OSD ничего не сохраняет в `state.json` и не меняет `lighting`.
- События: `KnobBrightnessMonitor.onKeyDown` сообщает о key-down громкости (0/1/7) и яркости
  (2/3), включая яркостные клавиши, которые монитор сам публикует для Fn + ноб. Event tap
  запускается при `fnKnobBrightnessEnabled || lightingOSDEnabled` и подключённой клавиатуре;
  нужен «Универсальный доступ».
- Уровни: `SystemLevelReader` — громкость через CoreAudio `'vmvc'` у default output device
  (mute → 0), яркость через `DisplayServicesGetBrightness` (dlsym), приоритет у встроенного
  дисплея; если яркость не читается — белая заливка на весь уровень (level = 1).
- Настройка `PersistedState.lightingOSDEnabled` (по умолчанию `true`), тумблер «Индикатор
  громкости и яркости» внизу вкладки «Подсветка». Явная смена подсветки в приложении отменяет
  OSD без восстановления (новый эффект отправит `scheduleLightingPush`); при закрытии устройства
  или старте прошивки OSD отменяется; при завершении приложения сохранённая подсветка
  отправляется без ожидания ACK (`restoreLightingBeforeTermination`).

## Индикатор без моргания: инкрементальные пакеты (v1.0.10)

- Полный кадр «Своей подсветки» (7 пакетов `0xAE`) прошивка применяет с кратковременным
  гашением всех LED (~50 мс), поэтому при каждом шаге громкости/яркости клавиатура моргала.
- Проверено на A75 0.039 (видео + HID-перехват): прошивка обновляет перечисленные в пакете
  клавиши **на месте** и не трогает остальные, а один пакет с изменившимися клавишами
  применяется без заметного гашения. Пакеты `0xB6 03 00/01` (стоп/старт трекинга) на подсветку
  не влияют.
- Поэтому OSD хранит снимок цветов, показанных на клавиатуре (`AppModel.osdShownColors`):
  первый кадр OSD уходит полными 7 пакетами (`session.applyLighting`), а каждый следующий шаг —
  только разницей `LightingOSD.changedColors(from:to:)` через
  `session.applyCustomLightingChanges` / `Packets.customLightingChangePackets` (до 13 клавиш в
  пакете, порядок `KeyboardLayout.flat`, заголовок `AE 01 00 00 13 06 <brightness> FF`,
  терминатор `FF`). Шаг громкости меняет ~5 клавиш → 1 пакет (~8 мс) вместо 7 (~52 мс).
- Снимок сбрасывается (`nil`) при скрытии/отмене OSD, перед `pushLighting` и при ошибке
  инкрементального обновления — следующий кадр тогда снова уходит полным.

## Аналоговая подсветка нажатия (v1.0.11)

- Дополнение к встроенной «Подсветке нажатия» (wire code 5, `LightingCatalog.pressToLightCode`):
  `PersistedState.analogPressLightingEnabled` (по умолчанию `false`), карточка с тумблером в
  `LightingView` показывается только когда выбран эффект 5.
- Когда тумблер включён и выбран эффект 5, приложение ведёт клавиатуру как «Свою подсветку»
  (mode 19): `AnalogPressLighting.colors(depths:colorIndex:)` строит цвета 82 клавиш по
  `liveDepthPercent` (0…100 %, тот же `KeyTracking.filteredPercent` с «Порогом сканирования»):
  покой — `000000`, нажатая клавиша — цвет палитры эффекта (UI 0…6 → `AnalogPressLighting.paletteHex`)
  × глубина/100. Яркость пакета = `lighting.brightness`.
- Baseline (полный кадр 7 пакетов) отправляется из `pushLighting`, когда `isAnalogPressLightingSelected`;
  далее `runAnalogLightingLoop` по завершении каждого цикла трекинга шлёт только разницу
  (`LightingOSD.changedColors` + `session.applyCustomLightingChanges(..., suspendTracking: false)`)
  и коалесцирует обновления через `analogDirty`/`analogUpdateTask`. `analogShownColors` — снимок
  показанного кадра; сбрасывается при отмене, старте OSD, ошибке и в `pushLighting`.
- `DeviceSession.withDevice(suspendTracking:)` / `applyCustomLightingChanges(..., suspendTracking:)`
  позволяют слать инкрементальные пакеты без остановки live-трекинга (ACK-матчинг идёт по байту
  команды, `0xB7`-чанки не могут закрыть pending `0xAE`); OSD-дельты тоже используют
  `suspendTracking: false`.
- Трекинг включается при `triggerLive || fnKnobBrightnessEnabled || analogNeedsTracking`
  (`updateLiveTracking`). OSD при появлении сбрасывает `analogShownColors` (пауза), после
  скрытия `pushLighting(announce: false)` восстанавливает аналоговый baseline. При смене эффекта
  с 5 на другой `updateLighting` вызывает `cancelAnalogLighting()`; при закрытии устройства и
  старте прошивки — тоже. `restoreLightingBeforeTermination` восстанавливает сохранённый эффект,
  если активен OSD или аналоговый кадр (`analogShownColors != nil`).

## Эквалайзер под музыку (v1.0.12)

- `PersistedState.equalizerEnabled` (по умолчанию `false`), карточка «Эквалайзер под музыку» в
  `LightingView` (всегда доступна внизу; при включении сетка эффектов, настройки, «Своя подсветка»
  и аналоговая подсветка скрываются, остаются карточка эквалайзера и индикатор громкости/яркости).
  В `StatusPopoverView` при включённом эквалайзере меню эффектов и цвета заменяются на строку
  «Эквалайзер под музыку», а тумблер подсветки управляет эквалайзером.
- Захват звука — `SystemAudioTap` (Core Audio process tap: `CATapDescription(stereoGlobalTapButExcludeProcesses: [])`,
  private, `.unmuted`, aggregate с `kAudioAggregateDeviceTapListKey`, IOProc, таймер 33 мс).
  В `Info.plist` обязателен `NSAudioCaptureUsageDescription`; при отказе в разрешении tap отдаёт
  нули — через 5 с без ненулевых уровней показывается подсказка `equalizerSilentHint` с кнопкой
  открытия «Запись экрана и системного аудио» (`Privacy_ScreenCapture`).
- Анализ — `EqualizerSpectrum` (DrunkDeerKit, Accelerate/vDSP): FFT 2048, окно Ханна (denorm),
  масштаб `2/N` (синус полной шкалы ≈ 1.0), 12 лог-полос 50…12000 Гц (энергия бинов полосы),
  АРУ `peak = max(maxBand, peak × 0.985)` (спад ~1.5 с), порог тишины 0.004, `minReference` 0.02,
  сжатие `pow(norm, 0.65)`, attack 0.6 / release 0.12 на кадр.
- Раскладка — `EqualizerLayout`: 12 полос = 12 столбцов; клавиша попадает в полосу по центру
  (ширина клавиш в единицах 16, F-ряд растянут на 16), внутри полосы порядок снизу вверх, слева
  направо; `colors(levels:)` красит полные клавиши градиентом `LightingOSD.volumeGradientHex`
  (низ `00FF00` → верх `FF0000`), следующую клавишу — с яркостью по дробной части (порог 0.02).
- `AppModel+Equalizer`: `setEqualizerEnabled` запускает/останавливает `audioTap`, baseline в
  `pushLighting` (полный кадр «Своей подсветки» с текущими уровнями), коалесцирующий
  `runEqualizerLoop` шлёт разницу через `applyCustomLightingChanges(..., suspendTracking: false)`.
  `equalizerBrightness` = `lighting.brightness`, при 0 → 9. OSD при появлении сбрасывает
  `equalizerShownColors` (пауза), после скрытия `pushLighting` восстанавливает baseline.
  `deviceClosed`/старт прошивки отменяют эквалайзер и останавливают tap; `identifyAndAttach` и
  конец прошивки перезапускают tap (`restartEqualizerTapIfNeeded`); при выходе
  `restoreLightingBeforeTermination` останавливает tap и возвращает сохранённый эффект.
  Аналоговая подсветка неактивна при включённом эквалайзере (`isAnalogPressLightingSelected`).

## Превью эквалайзера в приложении (v1.0.13)

- `EqualizerPreviewView` (`Views/EqualizerPreviewView.swift`) — клавиатурная схема (та же
  геометрия, что у `CustomLightingMapView`: 6 рядов, ширины в единицах 16, зазор 4), где клавиши
  закрашены цветами `EqualizerLayout.colors(levels:)`. В карточке «Эквалайзер под музыку» показывается
  всегда: при `equalizerEnabled` — живое превью (`live: true`, цвета из `EqualizerPreviewModel`),
  при выключенном — статичный пример `EqualizerLayout.exampleLevels` (12 значений 0…1).
- `EqualizerPreviewModel` (`ObservableObject`, `@Published var colors: [Int: String]`) — отдельный
  лёгкий объект в `AppModel.equalizerPreview`, чтобы обновления на ~30 Гц перерисовывали только
  превью, а не всё окно. `AppModel.handleEqualizerLevels` пишет в него цвета из тех же уровней,
  что уходят на клавиатуру; при включении сбрасывается в тёмный кадр, при выключении — `[:]`.
- `EqualizerLayout.exampleLevels` — фиксированный пример [0.85, 0.55, 0.7, 0.35, 0.95, 0.6,
  0.45, 0.8, 0.5, 0.65, 0.4, 0.75]; тест `exampleLevelsLightEveryBand` проверяет, что светятся все
  12 полос.

## Сворачиваемое превью эквалайзера (v1.0.14)

- Превью в карточке «Эквалайзер под музыку» обёрнуто в `DisclosureGroup`; состояние —
  `AppModel.equalizerPreviewExpanded` (`@Published`, по умолчанию `false`, не сохраняется в
  `state.json`): при каждом запуске превью свёрнуто и не показывается, пока пользователь не
  развернёт строку «Превью на клавиатуре» (иконка `keyboard`, шеврон, метка «В реальном времени» /
  «Пример»).
- В развёрнутом виде превью показывается независимо от тумблера эквалайзера: при включённом —
  живое (`live: true`), при выключенном — статичный пример (`exampleLevels`), чтобы пользователь
  видел, как это будет выглядеть, до включения.

## Живое превью при выключенном эквалайзере и демо-анимация (v1.0.15)

- Превью больше не статично при выключенном эквалайзере: аудио-анализ (`SystemAudioTap`)
  запускается, когда `equalizerEnabled || equalizerPreviewExpanded` (`syncEqualizerPreviewAudio`),
  и при выключенном эквалайзере работает в режиме «только превью» — уровни обновляют
  `EqualizerPreviewModel.colors`, но кадры на клавиатуру не отправляются.
- `handleEqualizerLevels`: при `equalizerEnabled` — как раньше (live-уровни → превью и клавиатура);
  при выключенном и развёрнутом превью — при наличии сигнала (`levels > 0.01`) обновляет превью
  и продлевает `equalizerPreviewLiveUntil` (+0.6 с), в тишине colours не трогает.
- Демо-анимация: `updateEqualizerPreviewAnimation` запускает `Task` (~30 Гц, поколение
  `equalizerPreviewGeneration`) при `equalizerPreviewExpanded && !equalizerEnabled`; пока live-сигнала
  нет, цвета берутся из `EqualizerLayout.demoLevels(at:)` (детерминированные бегущие волны с
  пульсом, 0.05…0.95, все 12 полос). При появлении музыки live-цвета из `handleEqualizerLevels`
  перекрывают демо; после 0.6 с тишины демо возобновляется.
- Tap больше не привязан к подключению клавиатуры: `deviceClosed`/старт прошивки его не
  останавливают (останавливается только при сворачивании превью и выключенном эквалайзере или
  при выходе из приложения). `setEqualizerPreviewExpanded` вызывает `syncEqualizerPreviewAudio`.
- UI: биндинг раскрытия вызывает `setEqualizerPreviewExpanded`; `EqualizerPreviewView` всегда
  рисует `preview.colors`. Метка превью: «В реальном времени» / «Live», пока эквалайзер включён
  или идёт живой звук (`equalizerPreviewLive`), и «Демо» / «Demo» в тишине при выключенном
  эквалайзере. `equalizerPreviewLive` (`@Published`) выставляется в `handleEqualizerLevels`
  (сигнал → true) и в цикле демо-анимации (по `equalizerPreviewLiveUntil`), сбрасывается при
  выключении/сворачивании.

## Исправление сохранения раскладки и баннера после прошивки (v1.0.16)

- Симптом: после «Применить» в «Клавишах» таблица раскладки на клавиатуре искажалась (Q→P,
  V→↑, Tab/Esc не работают; Tab срабатывал как Fn2+Tab, Esc печатал Q). Перепрошивка помогала
  до следующего сохранения.
- Причина: для обычных переназначений (без RDT/Last Win) `Packets.remapSequence` добавлял
  служебные пакеты `0xAA 0x00 0x01` и пары `0xA7`/`0xA8` RTP authority, а `DeviceSession` перед
  42 пакетами раскладки отправлял `PreQuiesce` (`0xB5`) и общий `commonSwitch`. Официальный
  веб-драйвер для обычного сохранения шлёт только 42 пакета раскладки (по ACK на пакет).
- Исправление:
  - `remapSequence`: authority только для реальных type-4 пар RDT/Last Win; `clearRtpUpper`
    только когда RDT/Last Win активны/включены; обычные overrides идут только в 42 пакетах.
  - `applyConfiguration` / `applyRemap`: `PreQuiesce` отправляется только если на клавиатуре
    сейчас активны `lastWin`/`rdt`; `commonSwitch` — после записи раскладки; порядок
    keypoints → 42 remap-пакета → (sentinel/authority только для RTP) → commonSwitch → outliers.
  - `applyLighting` больше не вызывает `clearReapplyIfNeeded()`: после прошивки баннер
    «сохранённые настройки не записаны автоматически» остаётся, пока пользователь не применит
    настройки в «Rapid Trigger»/«Клавишах» (раньше его сбрасывала отправка подсветки).
- Проверка: `swift test` — 94 теста в 16 сьютах; на A75 (Mac mode, 0.039) `DeviceSession.applyConfiguration`
  с переназначениями `106→226, 107→227, 115→70` и `Fn1 92→92:03:92` проходит; HID-перехват
  подтверждает Esc→0x29, Tab→0x2B, Q→0x14, W→0x1A, S→0x16, D→0x07, Z→0x1D, X→0x1B,
  RightAlt→0x46 (PrintScreen). Версия **1.0.16** (`CFBundleVersion 17`).

## AutoDeploy: релизы с вкладки «Releases» (v1.0.17)

- Workflow `.github/workflows/release.yml` (имя **AutoDeploy**) запускается на `push` в `main`
  (при изменении `Sources/**`, `Resources/**`, `Tests/**`, `Package.swift`, `scripts/**` или
  самого workflow) и вручную через `workflow_dispatch`. `permissions: contents: write`,
  concurrency `autodeploy-release` без отмены.
- Шаги: `macos-26` (arm64) → `swift test` → чтение версии из `Resources/Info.plist`
  (`CFBundleShortVersionString`, `CFBundleVersion`) → `scripts/build-app.sh` →
  `codesign --verify --deep --strict "dist/DrunkDeer Control.app"` → `scripts/package-release.sh` →
  публикация через предустановленный `gh` с `GITHUB_TOKEN`.
- Артефакты релиза: `DrunkDeerControl-forMacOS-v<версия>.dmg` (образ с приложением и ссылкой на
  `/Applications`) и `DrunkDeerControl-forMacOS-v<версия>.zip` (`ditto --keepParent`). Тег — `v<версия>`,
  заголовок `DrunkDeer Control <версия>`, `--latest`. Если релиз с тегом уже есть (повторный пуш
  без смены версии), ассеты перезаливаются с `--clobber`, тело релиза не меняется.
- Новый релиз создаётся с `--generate-notes`, затем тело дополняется шапкой «Скачать» и
  предупреждением про ad-hoc подпись / Gatekeeper (`xattr -dr com.apple.quarantine ...`).
- Локальная проверка упаковки: `scripts/build-app.sh && scripts/package-release.sh`.
- Правило версий прежнее: новая фича/багфикс → patch-версия в `Resources/Info.plist` → пуш в
  `main` → AutoDeploy сам создаёт релиз. Для нового релиза версию обязательно поднимать.

## Исправление live-tracking при обновлениях подсветки (v1.0.18)

- Симптом: при включённом эквалайзере (и вообще при частых инкрементальных обновлениях
  «Своей подсветки») Fn + ноб перестаёт менять яркость — ноб снова меняет громкость. В карточке
  «Яркость нобом» статус не переключается на «Fn удерживается».
- Причина: `applyCustomLightingChanges` вызывался с `suspendTracking: false` (эквалайзер,
  аналоговая подсветка, OSD). Прошивка A75 при получении lighting-пакетов во время активного
  live-tracking перестаёт присылать `0xB7`-чанки (и может не подтвердить первый пакет);
  приложение считало `trackingRunning = true`, но чанков больше не было, а ре-арм планировался
  только после чанка 2 — поток умирал навсегда. `trackingRaw[116]` оставался 0, Fn не
  определялся, `KnobBrightnessMonitor` пропускал volume-события как обычную громкость.
  Воспроизведено на A75: 27 кадров эквалайзера с `suspendTracking: false` → 6 чанков/2 цикла;
  с приостановкой трекинга вокруг записи → 90 чанков/30 циклов.
- Исправление: `DeviceSession.applyCustomLightingChanges(_:brightness:)` больше не принимает
  `suspendTracking` и всегда оборачивает запись в `withDevice` (suspend tracking → пакеты →
  resume tracking). Вызовы в `AppModel+Equalizer`, `AppModel+AnalogLighting`, `AppModel+OSD`
  обновлены. Дополнительно в `HIDController` добавлен watchdog потока: если цикл из 3 чанков
  прервался до чанка 2, через 35 мс `0xB6 03 01` отправляется повторно (иначе поток оставался
  мёртвым до ручного перезапуска), а `AppModel.handleKeyTrackingChunk` обновляет состояние Fn по
  каждому чанку (слот 116 приходит в чанке 1), не дожидаясь чанка 2. Проверка: с включённым
  эквалайзером и играющей музыкой `trackcap` видит поток чанков `0xB7` (12–126 за 2 с в
  зависимости от частоты кадров эквалайзера), Fn определяется, яркость меняется. `swift test` —
  94 теста. Версия **1.0.18** (`CFBundleVersion 19`).

## Эквалайзер отключает дополнительные функции (v1.0.19)

- Пока `equalizerEnabled == true`, эквалайзер получает HID-канал клавиатуры целиком:
  - `AppModel.updateLiveTracking()` не запускает live-tracking (`shouldTrack = !equalizerEnabled && ...`),
    при включении эквалайзера поток останавливается и `clearLiveDepths()` очищает глубины;
  - `syncKnobMonitor()` не запускает CGEventTap (`!equalizerEnabled`), поэтому Fn + ноб и
    индикатор громкости/яркости отключены, ноб меняет громкость как обычно;
  - `setEqualizerEnabled(true)` вызывает `cancelLightingOSD(restore: false)`, `cancelAnalogLighting()`
    и `updateLiveTracking()`;
  - `handleKnobKey` дополнительно проверяет `!equalizerEnabled`;
  - `setEqualizerEnabled(false)` вызывает `updateLiveTracking()`, который снова включает трекинг
    и event tap, если соответствующие тумблеры включены.
- UI: при включённом эквалайзере в `LightingView` скрыта карточка OSD, обновлены подписи
  (эквалайзер отключает доп. функции); в `RemapView` карточка «Яркость нобом» показывает
  «Отключено, пока включён эквалайзер под музыку», тумблер заблокирован; в popover обновлён текст.
- Версия **1.0.19** (`CFBundleVersion 20`). Проверка: с включённым эквалайзером и музыкой
  `trackcap` не видит `B7`-чанков (трекинг выключен), event tap остановлен, эквалайзер шлёт
  lighting-пакеты без пауз; `swift test` — 94 теста; AutoDeploy публикует v1.0.19.

## Переименование в DrunkDeer Control (v1.0.20)

- Приложение, бандл, исполняемый файл, SwiftPM-цель/продукт, скрипты, workflow, README, docs и
  пользовательские строки переименованы: приложение — **DrunkDeer Control**, SwiftPM-цель и
  исполняемый файл — `DrunkDeerControl`, пакет — `DrunkDeerControl-forMacOS-v<версия>.dmg/.zip`.
- `CFBundleIdentifier`: `local.oixro.drunkdeer-control`; `CFBundleExecutable`:
  `DrunkDeerControl`; бандл `dist/DrunkDeer Control.app`; релизные ассеты
  `DrunkDeerControl-forMacOS-v<версия>.dmg/.zip`; DMG-том `DrunkDeer Control <версия>`.
- SwiftPM-цель перенесена в `Sources/DrunkDeerControl`; `Package.swift`:
  name/product/target `DrunkDeerControl`.
- `StateStore`: новая папка `~/Library/Application Support/DrunkDeerControl`; при первом
  запуске, если нового `state.json` нет, старый `~/Library/Application Support/DrunkDeerMenu/state.json`
  копируется в новую папку (старый файл остаётся как резервная копия). Добавлены тесты
  `migratesLegacyStateDirectoryOnFirstLaunch` и `migrationDoesNotOverwriteExistingNewState`.
- Смена bundle id сбрасывает TCC-разрешения (Input Monitoring, Accessibility, System Audio) и
  регистрацию автозапуска — пользователю нужно выдать разрешения заново; это указано в README.
- GitHub-репозиторий остаётся `oixro/DrunkDeer-Control-MacOS`. Версия **1.0.20**
  (`CFBundleVersion 21`), `swift test` — 96 тестов в 16 сьютах, AutoDeploy публикует v1.0.20.

## README: английская версия по умолчанию + русская (v1.0.20)

- `README.md` — основная (английская) версия репозитория; `README.ru.md` — русская версия.
- В начале обоих файлов — кнопки-переключатели `English` (`README.md`) и `Русский` (`README.ru.md`).
- При изменении README обновлять обе версии и сохранять переключатель языка.

## Плавная анимация эквалайзера (v1.0.21)

- `EqualizerSpectrum` по-прежнему анализирует звук на ~30 Гц (`SystemAudioTap`, таймер 33 мс) и
  пишет уровни в `equalizerLevels` — это только цель. Отображение интерполирует отдельный цикл
  `syncEqualizerDisplayLoop` (~60 Гц, `Task` с шагом 16 мс, поколение `equalizerDisplayGeneration`,
  задача `equalizerDisplayTask`).
- `EqualizerDisplaySmoother` (DrunkDeerKit): экспоненциальное приближение каждого столбца к цели с
  постоянной времени `timeConstant = 0.045` с, шаг зависит от фактического `deltaTime`
  (`alpha = 1 - exp(-dt/τ)`), поэтому пропущенный/запоздавший тик не меняет траекторию.
  Разница ≤ `snapThreshold = 0.002` мгновенно приравнивается к цели — столбцы «успокаиваются»,
  и клавиатура перестаёт получать пакеты. Некорректные `deltaTime` (≤ 0, NaN, ∞) игнорируются;
  цели клампятся в 0…1, отсутствующие/нечисловые полосы читаются как 0.
- Цикл отображения обновляет `equalizerDisplayLevels` и `equalizerPreview.colors` (превью и
  клавиатура идут из одного кадра). `runEqualizerLoop` и baseline в `pushLighting` строят цвета из
  `equalizerDisplayLevels` (а не из `equalizerLevels`).
- Превью обновляется на каждом тике (~60 Гц). Кадры на клавиатуру в v1.0.21–v1.0.22 отправлялись
  из того же цикла не чаще раза в 30 мс (`equalizerKeyboardInterval`), но из-за привязки к тикам
  16 мс и флага `keyboardFramePending` интервалы плавали до 40+ мс. В v1.0.23 это заменено
  отдельным таймером 28 мс (см. раздел v1.0.23). Причина ограничения частоты: при ~57 кадрах/с
  (медиана 17 мс, 1.27 пакета на кадр) клавиатура A75 мерцала даже на клавишах, которых нет в
  пакете — мигал постоянно горящий нижний ряд. Сглаживатель (τ = 45 мс) и гамма-коррекция делают
  шаги между кадрами ровнее.
- `syncEqualizerDisplayLoop()` вызывается из `setEqualizerEnabled` и из `syncEqualizerPreviewAudio`
  (важно: при запуске с сохранённым `equalizerEnabled = true` цикл стартует при подключении
  клавиатуры/раскрытии превью). Пока цикл запущен, повторный вызов ничего не делает (не сбрасывает
  столбцы при раскрытии превью). При выключенном эквалайзере цикл останавливается и сбрасывает
  уровни/сглаживатель. `cancelEqualizerLighting` (закрытие устройства, старт прошивки) цикл
  отображения не трогает.
- `EqualizerLayout.colors(levels:)`: дробная верхняя клавиша затемняется по гамме
  `fraction^(1/2.2)` (воспринимаемая яркость пропорциональна доле клавиши), порог 0.02 убран —
  светится любая дробная часть > 0. Полная клавиша — базовый цвет градиента.
- Проверка: `swift test` — 99 тестов в 16 сьютах. На A75 (Mac mode, 0.039) с синтетическими
  уровнями 30 Гц цикл отображения давал ~57 кадров/с (медиана 17 мс, p90 29 мс, ~12–14 клавиш и
  1–2 пакета на кадр, в среднем 1.27) — все с ACK, но клавиатура мерцала на необновляемых
  клавишах; частота кадров клавиатуры ограничена ~31 Гц. Версия **1.0.21** (`CFBundleVersion 22`),
  AutoDeploy публикует v1.0.21.
- Примечание: после пересборки ad-hoc подписи macOS может снова запросить разрешение «Запись
  экрана и системного аудио» — без него tap отдаёт нули (превью и клавиатура тёмные).

## Тумблер эквалайзера в popover строки меню (v1.0.22)

- В `StatusPopoverView.lightingControls` под меню эффекта/цвета добавлен разделитель и строка
  `equalizerRow`: иконка `waveform`, подписи «Эквалайзер под музыку» / «12 полос под музыку с
  Mac» и мини-тумблер (`Toggle`, `.switch`, `.mini`, tint `.deerAccent`), вызывающий
  `model.setEqualizerEnabled(_:)` — тот же путь, что и тумблер в карточке «Эквалайзер под музыку»
  на вкладке «Подсветка» (запуск/остановка `audioTap`, отключение доп. функций, сохранение
  `equalizerEnabled`, baseline-кадр и цикл отображения).
- При включённом эквалайзере блок «Эффект/Цвет» в popover скрыт, показывается пояснение
  «Остальные эффекты и дополнительные функции отключены, пока эквалайзер включён.» и строка
  эквалайзера с включённым тумблером; верхний тумблер «Подсветка» по-прежнему управляет
  эквалайзером (как в v1.0.12+). При выключенном — видны меню эффекта, цвет и строка эквалайзера
  с выключенным тумблером. Если `equalizerError != nil` и эквалайзер не включён, под строкой
  показывается текст ошибки (оранжевый, `caption2`).
- Размер popover `StatusPopoverView.size` (320×424) не менялся — обе строки помещаются; проверено
  скриншотами popover в обоих состояниях (`--popover`, тёмная тема).
- Версия **1.0.22** (`CFBundleVersion 23`); `swift test` — 99 тестов в 16 сьютах; AutoDeploy
  публикует v1.0.22.

## Исправление периодической вспышки эквалайзера (v1.0.23)

- Симптом: при включённом эквалайзере вся клавиатура примерно раз в секунду на несколько
  миллисекунд заливалась оранжевым/красным/жёлтым (пользовательские видео + замедленная съёмка
  120 к/с: событие длится 8–33 мс, цвета только тёплые — красный/оранжевый/жёлтый).
- Причина: клавиатура на миг возвращалась к сохранённому пресету «Спектр» (mode 3), потому что
  «Своя подсветка» включалась только 7 пакетами цветов (`AE 01 00 00 13 06 <brightness> FF …`)
  без пакета выбора режима; сохранённый режим оставался прежним (3). Отправка одного
  mode-select пакета `AE 01 00 00 13 00 09 00` во время эквалайзера вспышки прекратила
  (проверено встроенной камерой: 0 вспышек за ~2,5 минуты записи, в т.ч. после перезапуска
  приложения).
- Исправление:
  - `Packets.customLightingModeSelect(brightness:)` — mode-select пакет «Своей подсветки»:
    `AE 01 00 00 13 00 <brightness> 00` (mode 19, speed 0, brightness 0…9, color 0).
  - `DeviceSession.applyLighting`: для `lighting.effect == customLightingCode` пакеты теперь
    `[customLightingModeSelect(brightness:)] + customLightingPackets(...)` — пакет выбора режима
    идёт перед 7 пакетами цветов каждого полного кадра (baseline эквалайзера, «Своя подсветка»,
    аналоговая подсветка, OSD). Инкрементальные `applyCustomLightingChanges` не меняются.
  - `AppModel+Equalizer`: кадры на клавиатуру шлёт отдельный таймер
    `equalizerKeyboardTask` с шагом `equalizerKeyboardInterval = 28 мс` (~36 Гц), независимый от
    16-мс цикла отображения (убраны `keyboardFramePending`/`lastKeyboardFrame`); цикл отображения
    по-прежнему обновляет сглаженные уровни и превью на ~60 Гц. `syncEqualizerDisplayLoop`
    запускает/останавливает оба таймера и идемпотентен, пока цикл работает.
  - Тест `customLightingModeSelectPacket` (PacketsTests); `swift test` — 100 тестов в 16 сьютах.
  - Версия **1.0.23** (`CFBundleVersion 24`); AutoDeploy публикует v1.0.23.
- Проверка: встроенная камера Mac (FaceTime HD, 640×480, ~17 к/с), скрипт `/private/tmp/camrec`
  + анализ кадров по падению зелёного канала в области клавиатуры (`/private/tmp/camcheck.py`);
  до исправления — вспышки ~0,5–1/с, после — 0 за 25 + 45 + 20 + 20 + 30 + 35 с записей.

## Keep-alive эквалайзера при неподвижных столбцах (v1.0.24)

- Наблюдение (видео IMG_3011, 03:03): после v1.0.23 вспышки вернулись, но стали длиннее —
  1–5 кадров 30 к/с (33–167 мс); в кадре видна бегущая красная полоса «Спектра» по части
  клавиатуры, а не сплошная заливка. Во время съёмок камерой (camD/camE, 02:51–02:55) вспышек
  не было; лог unified log показал, что процесс/подключение/state не менялись до 03:03:27
  (клики пользователя: Refresh/тумблер).
- Причина: клавиатура возвращается к сохранённому пресету («Спектр»), если пакеты «Своей
  подсветки» не приходят дольше нескольких десятков миллисекунд (таймаут простоя), и
  возвращается к кадру эквалайзера по следующему пакету. `runEqualizerLoop` слал пакеты только
  при изменении цветов (`changedColors`); когда столбцы неподвижны (тихие/стабильные места,
  пауза), пакеты не уходили, и клавиатура оставалась в «Спектре», пока столбцы снова не начнут
  двигаться. Отсюда «короткие» вспышки при живой анимации и длинные — при паузах.
- Исправление: в `runEqualizerLoop`, если `changes.isEmpty`, шлётся keep-alive пакет с одной
  неизменившейся клавишей: `changes = [0: shown[0] ?? LightingOSD.offColor]` (слот 0 — Esc,
  цвет из `equalizerShownColors`). Пакет уходит каждые 28 мс по таймеру `equalizerKeyboardTask`,
  визуально ничего не меняет; в тишине клавиатура остаётся тёмной, а не показывает «Спектр».
- Версия **1.0.24** (`CFBundleVersion 25`); `swift test` — 100 тестов в 16 сьютах.

## Вспышка эквалайзера: пакеты по 12 клавиш (v1.1.0)

- Настоящая причина (найдена 2026-12-23 через iPhone Continuity Camera + трассировку HID):
  у прошивки A75 баг — если **полный 13-записный пакет цветов** (`AE 01 00 00 13 06 09 FF …`,
  13 записей `[128+ledValue,R,G,B]`) сопровождается через несколько миллисекунд **маленьким
  пакетом** (1–5 записей), клавиатура на один кадр откатывается к сохранённому эффекту
  (наблюдаемая оранжево-красная/радужная вспышка). Приложение как раз так и слало кадры с
  14+ изменившимися клавишами: пакет на 13 клавиш, ожидание ACK (~5–18 мс) и сразу остаток
  (1–3 клавиши, обычно стрелки/End). Синтетика подтвердила: `13+1` с зазором 5 мс — десятки
  вспышек за 20 с; `13+2`, `13+5` — тоже; `12+1`, `12+2`, `12+3`, `12+5`, `12+8`, `12+12`
  с зазором 5 мс — 0 вспышек; `13+13` — 0; равномерный поток одиночных пакетов — 0.
  Гипотеза «клавиатура откатывается по простою» неверна: без пакетов клавиатура остаётся в
  «Своей подсветке» минутами. v1.0.24 keep-alive сам по себе вспышки не убирал.
- Отвергнутые попытки: пауза 10 мс после ACK (внутри кадра — 26 вспышек за 120 с; после
  каждого пакета — 49 вспышек за 120 с: окно гонки шире и вспышки остаются); «один пакет
  (13 клавиш) за тик 28 мс» — вспышек 0, но при 14+ изменениях за тик очередь растёт и
  клавиатура заметно отстаёт от музыки (пользователь: «адская задержка»).
- Итоговое исправление: `Packets.customLightingChangePackets` режет изменения на пакеты по
  **12 записей** (`perPacket = 12`, было 13) — для всех инкрементальных отправок (эквалайзер,
  аналоговая подсветка, OSD). Кадр с 14+ клавишами делится на 12 + остаток и, как раньше,
  уходит за тот же тик (ACK-paced, без накопления очереди). Полные кадры
  `customLightingPackets` (7×13) не менялись: 13→13 безопасно. Тесты:
  `customLightingChangePacketsCarryOnlyChangedKeys` обновлён (терминатор после 12 записей —
  байт 56), новый `customLightingChangePacketsChunkTwelve` (25 клавиш → 12+12+1; 12 → 1 пакет,
  13 → 2); `swift test` — 101 тест в 16 сьютах. Версия **1.1.0** (`CFBundleVersion 27`, minor по явному запросу пользователя).

## Звуковой эквалайзер: микрофон и выбор устройства (v1.1.1)

- Источник звука хранится в `PersistedState.equalizerSource` (`EqualizerAudioSource` в
  DrunkDeerKit: `.systemAudio` по умолчанию, `.microphone`), конкретный микрофон — в
  `PersistedState.equalizerMicrophoneUID` (`String?`, Core Audio UID; `nil` = вход по умолчанию
  macOS). Оба поля терпимо читаются из старых `state.json` (неизвестный источник → системный
  звук). В карточке «Звуковой эквалайзер» на вкладке «Подсветка» — сегментированный выбор
  «Системный звук | Микрофон», под ним при микрофоне — меню выбора устройства (пункт
  «По умолчанию (сейчас: …)» + все входы Core Audio) и подпись с выбранным/дефолтным
  микрофоном. Карточка, подсказки, ошибки и popover переименованы с «Эквалайзер под музыку» на
  «Звуковой эквалайзер» / «Audio equalizer»; подпись в popover зависит от источника.
- `MicrophoneCatalog` (`Sources/DrunkDeerControl/MicrophoneCatalog.swift`) перечисляет входы
  Core Audio через HAL (`kAudioHardwarePropertyDevices`, `kAudioDevicePropertyStreamConfiguration`
  input-каналы, UID/имя/`kAudioDevicePropertyNominalSampleRate`), находит вход по умолчанию
  (`kAudioHardwarePropertyDefaultInputDevice`). Список обновляется в `AppModel.start()`,
  `applicationDidBecomeActive`, при выборе источника/микрофона и раскрытии превью.
- Захват — `MicrophoneAudioTap` на **Audio Queue** (`AudioQueueNewInput`, формат Float32 PCM с
  частотой и числом каналов устройства, устройство задаётся через
  `kAudioQueueProperty_CurrentDevice` по CFString UID, буфер 512 кадров, 3 буфера). Колбэк
  сводит каналы в моно и складывает в кольцевой буфер (до 8192 сэмплов); таймер 33 мс вызывает
  тот же `EqualizerSpectrum` (FFT 2048, sampleRate микрофона) и отдаёт `onLevels`. Звук никуда
  не пишется. **Почему не AVAudioEngine:** его `inputNode.installTap(bufferSize: 1024)` на
  тестовом Mac отдавал буферы по 4410 кадров на 44,1 кГц (~100 мс), из-за чего реакция на голос
  заметно запаздывала; Audio Queue отдаёт данные примерно каждые 21 мс. `activeDeviceUID`
  хранит реально захваченное устройство; при активации приложения `retryEqualizerAudioIfNeeded`
  перезапускает захват, если выбранный микрофон пропал или изменился вход по умолчанию.
- `EqualizerAudioCapture` владеет `SystemAudioTap` и `MicrophoneAudioTap` (общий протокол
  `EqualizerAudioInput`: `onLevels`, `isRunning`, `start()`, `stop()`) и запускает только
  активный источник; `AppModel.audioCapture` заменил `audioTap`. `syncEqualizerPreviewAudio`
  синхронизирует захват с `equalizerEnabled || equalizerPreviewExpanded`, источником и
  выбранным микрофоном; при смене источника/микрофона старый захват останавливается, уровни,
  подсказка тишины и `equalizerStartedAt` сбрасываются, новый запускается сразу. Превью без
  включённого эквалайзера тоже слушает выбранный источник.
- Разрешение микрофона: `NSMicrophoneUsageDescription` в `Resources/Info.plist`;
  `AVCaptureDevice.authorizationStatus(for: .audio)` / `requestAccess(for: .audio)`.
  При `.notDetermined` запрос идёт асинхронно (`equalizerPermissionTask`, поколение
  `equalizerAudioGeneration`), на время запроса `equalizerAwaitingPermission = true`
  (в карточке и popover — «Запрос доступа к микрофону…»). При отказе/запрете или недоступном
  устройстве показывается ошибка с кнопкой «Открыть настройки»: для микрофона —
  `Privacy_Microphone`, для системного звука — `Privacy_ScreenCapture`. При возврате в
  приложение (`applicationDidBecomeActive`) захват повторяется автоматически — после выдачи
  разрешения в Настройках тумблер передёргивать не нужно. Подсказка «Столбцы не двигаются?»
  через 5 с тишины — своя для микрофона и для системного звука. Если эквалайзер включён, а
  доступ к микрофону так и не выдан, `equalizerEnabled` остаётся включённым с видимой ошибкой
  (клавиатура показывает тёмный кадр), чтобы после разрешения всё заработало само.
- Тесты (`StateStoreTests`): значения по умолчанию (`equalizerSource == .systemAudio`,
  `equalizerMicrophoneUID == nil`), round-trip с `.microphone` и UID, загрузка старого state без
  новых ключей, неизвестный источник → `.systemAudio`. `swift test` — **102 теста в 16 сьютах**.
  Версия **1.1.1** (`CFBundleVersion 28`). Проверка на MacBook Air Microphone: Audio Queue
  отдаёт буферы ~512 кадров парами каждые ~21 мс, уровни ненулевые на речи/озвучке; выбор
  конкретного микрофона в UI сохраняется в `state.json` и переживает перезапуск.

## Liquid Glass UI: дизайн-система (v1.1.2)

- Интерфейс следует правилам референса `bilalgursen/liquid-glass` (`llms.txt`, `docs/layout.md`,
  `skills/liquid-glass/SKILL.md`): стекло только на контролах (кнопки, вкладки, меню, слайдеры,
  тумблеры) и тостах/диалогах; панели, карточки и контент — обычные (`deerPanel`: лёгкая заливка
  `primary 5%` + hairline-рамка `primary 9%`). Используется нативный macOS 26 `glassEffect`, без
  новых зависимостей.
- Компоненты в `Theme.swift`:
  - `deerPanel(padding:cornerRadius:)` — plain-поверхность для карточек и панелей (не стекло);
  - `DeerGlassButtonStyle(prominent:fullWidth:)` — стеклянная кнопка; высота из `controlSize`
    (`deerControlHeight`: mini 28, small 32, regular 40, large 48); prominent — янтарный tint с
    чёрным текстом; hover/press — пружина `response 0.28, dampingFraction 0.72` (отключается при
    `accessibilityReduceMotion`); в disabled-состоянии стекло без `.interactive()`;
  - `DeerGlassButtonGroup` + `DeerGlassButtonGroupItem` + `DeerGlassButtonGroupSeparator` —
    связанные действия в одной стеклянной форме (`.capsule` или `.rounded(12)`). Группа читает
    `@Environment(\.isEnabled)` (`.interactive()` только когда включена), контент обрезается по
    форме (`clipShape`) до `glassEffect`, чтобы hover-подложка не вылезала; у item hover-анимация
    и press-отклик (`scale 0.96`) на пружине `response 0.22, dampingFraction 0.75` (с учётом
    Reduce Motion). Разные группы/отдельные стеклянные кнопки — с зазором не меньше 8 pt;
  - `DeerGlassTabs` + `DeerGlassTabOption` — сегментированный выбор с переезжающей стеклянной
    линзой (`matchedGeometryEffect` + spring `response 0.32, dampingFraction 0.78`), горизонтальный
    и вертикальный, трек `.glass` или `.plain`, опциональные иконка, бейдж и `tint`; при
    `isEnabled == false` линза и текст приглушены и неинтерактивны; повторный клик по выбранному
    значению не записывает его заново; текст опций с `minimumScaleFactor(0.82)`;
  - `DeerGlassMenuButton` — стеклянная кнопка-меню (нативное меню, `.menuIndicator(.hidden)`,
    `.help(accessibilityTitle ?? title)`, `minimumScaleFactor(0.85)`, при необходимости —
    фиксированная `width`, чтобы длинные названия не распирали строку);
  - `PillLabel` — plain-капсула (заливка 16% + рамка 35%), не стекло; `lineLimit(1)` и
    `minimumScaleFactor(0.8)`, чтобы капсулы не переносились.
- Сайдбар — plain-панель (`deerPanel(padding: 16, cornerRadius: 24)`) с вертикальными вкладками
  `DeerGlassTabs(orientation: .vertical, track: .plain)` и стеклянной линзой; версия читается из
  бандла.
- `GlassEffectContainer` намеренно не используется вокруг окна и скролл-контента: ранее он ломал
  обрезку в `ScrollView` (стеклянные слои игнорировали `.clipped()`). Исключение — стеклянные
  тосты/диалоги (`ReapplyBanner`, `FlashOverlayView`).
- Во всех пружинных анимациях и масштабировании учитывается `accessibilityReduceMotion`; у
  иконочных и цветовых кнопок есть `help`/`accessibilityLabel`, у выбранных — `.isSelected`.
- Кнопки вкладок в `DeerGlassTabs.tab(_:)` имеют `.focusEffectDisabled()`: синий системный
  focus ring у невыбранной вкладки (первая кнопка получает фокус при открытии окна) убран;
  янтарная линза, hover/press и `.disabled` не изменились.
- Версия **1.1.3** (`CFBundleVersion 30`). Проверка: `swift test` — **102 теста в 16 сьютах**;
  `scripts/build-app.sh` и `codesign --verify --deep --strict "dist/DrunkDeer Control.app"` —
  успешно; скриншоты всех вкладок и popover в тёмной и светлой темах (визуальная проверка); обход
  детекта клавиатуры использовался только временно для съёмок и откачен. План —
  `docs/superpowers/plans/2026-12-28-liquid-glass-ui.md`.

## Цветовая тема эквалайзера (v1.1.4)

- `PersistedState.equalizerColorTheme` (`EqualizerColorTheme`: `.gradient` по умолчанию /
  `.solid`) и `PersistedState.equalizerSolidColorHex` (по умолчанию `00FF00`; нормализуется:
  убираются `#`/пробелы, регистр верхний, невалидный hex → `defaultSolidColorHex`). Неизвестная
  тема из старого `state.json` читается как `.gradient`; декодирование `equalizerSolidColorHex`
  толерантное: отсутствующее/нестроковое/невалидное значение → `00FF00` (без сброса state и без
  ошибки декодирования). Поля не входят в `ConfigurationProfile` (как
  `equalizerEnabled`/`equalizerSource`).
- `EqualizerLayout.colors(levels:theme:solidColorHex:)`: `.gradient` — прежний вертикальный
  градиент `LightingOSD.volumeGradientHex`; `.solid` — все полные клавиши выбранным цветом,
  дробная верхняя клавиша — `scaled(base, fraction^(1/2.2))`; тишина — `000000`.
  `EqualizerLayout.defaultSolidColorHex = "00FF00"`, `EqualizerLayout.normalizedSolidColorHex(_:)`.
- `AppModel`: `@Published var equalizerColorTheme`, `@Published var equalizerSolidColorHex`
  (загрузка в `init`, запись в `PersistedState` в `persist()`), методы
  `setEqualizerColorTheme(_:)` / `setEqualizerSolidColorHex(_:)`, хелпер `equalizerColors(levels:)`
  (используется во всех местах рендера — цикл отображения, демо, live-превью, `runEqualizerLoop` —
  и в baseline `pushLighting`). При включённом эквалайзере смена темы/цвета сразу перерисовывает
  превью и вызывает `scheduleEqualizerUpdate()` для инкрементального обновления клавиатуры; при
  выключенном эквалайзере `refreshEqualizerColorPresentation()` превью не перезаписывает — демо-цикл
  и live-ветка подхватывают новые тему/цвет на ближайшем тике (без тёмного кадра).
- UI: в `LightingView.equalizerCard` после выбора источника — подпись «Цветовая тема» /
  “Colour theme”, `DeerGlassTabs` «Цветной» / “Coloured” (`rainbow`) и «Один цвет» /
  “Single colour” (`circle.fill`), при `.solid` — 7 палитровых точек (`customPaletteHex`, свотчи
  рисуются из того же hex через общий хелпер `colorFromHex(_:)` из `Theme.swift`, что уходит на
  клавиатуру/превью, кольцо выбора, `.isSelected`) и `ColorPicker` с биндингом
  `equalizerSolidColorBinding` (hex ↔ `Color`);
  всё блокируется при `model.isFlashing`.
  Описание карточки обновлено: цвет — градиент от зелёного к красному или один выбранный цвет.
  Локализация ru/en. `EqualizerPreviewView` — обновлён только doc-комментарий (цвета следуют
  выбранной теме).
- Тесты: `EqualizerLightingTests` (сплошной цвет, дробная верхняя клавиша, нормализация/фолбэк
  hex, дефолтный градиент) и `StateStoreTests` (дефолты, round-trip `.solid` + hex, отсутствие
  ключей в старом state, неизвестная тема → `.gradient`, нормализация в `normalized()`).
  `swift test` — **108 тестов в 16 сьютах**. Версия **1.1.4** (`CFBundleVersion 31`).
  Проверка: `swift build -c release --product DrunkDeerControl`, `scripts/build-app.sh` и
  `codesign --verify --deep --strict "dist/DrunkDeer Control.app"` — успешно; скриншоты вкладки
  «Подсветка» с темой «Один цвет» (тёмная/светлая, ru/en) — контролы помещаются, превью
  меняет цвет; временный обход детекта клавиатуры откачен, `state.json` восстановлен.

## Цветовая тема эквалайзера в popover (v1.1.5)

- В `StatusPopoverView.equalizerRow` при `model.equalizerEnabled` показывается блок выбора цветовой
  темы эквалайзера: подпись «Цветовая тема» / “Colour theme”, `DeerGlassTabs` с
  `.controlSize(.mini)` — «Цветной» / “Coloured” (`rainbow`) и «Один цвет» / “Single colour”
  (`circle.fill`), биндинги к `model.setEqualizerColorTheme`; при `.solid` — 7 свотчей палитры
  `LightingPalette.hexColors` (`FF0000/00FF00/0000FF/FFFF00/FF00FF/00FFFF/FFFFFF`; цвет строится
  из того же hex через `colorFromHex(_:)`, у выбранного — кольцо и `.isSelected`, help/
  `accessibilityLabel` — `LightingPalette.name`), ниже подпись «Свой цвет» / “Custom colour” и
  `ColorPicker` с биндингом hex↔`Color` через `model.setEqualizerSolidColorHex` /
  `hexString(from:)`; все контролы `.disabled(model.isFlashing)`. При выключенном эквалайзере блок
  скрыт, чтобы popover оставался компактным.
- Порядок блоков в `dashboard`: при включённом эквалайзере сначала `lightingControls` (выбор темы
  и цвета виден сразу, без прокрутки), под ней `statusPanel` («Сейчас на клавиатуре»); при
  выключенном эквалайзере порядок прежний — `statusPanel`, затем `lightingControls`.
- Средний блок — `ScrollView(.vertical, showsIndicators: true)` + `.scrollIndicators(.visible)`,
  чтобы полоса прокрутки была видна, когда контент не помещается.
- Новый общий список `LightingPalette.hexColors` добавлен в `Theme.swift`; его используют
  `LightingView` (вместо `LightingView.customPaletteHex`) и новый блок popover. Туда же вынесены
  общие хелперы `colorFromHex(_:)` (новый) и `hexString(from:)` (бывший приватный метод
  `LightingView`); локального `equalizerPaletteHex` в HEAD не было.
- У свотчей в popover добавлен тонкий контур `Color.primary.opacity(0.18)`, чтобы белый свотч был
  виден на светлой панели.
- `AppDelegate`: `popoverShouldClose(_:)` запрещает закрытие только при клике мышью внутри видимой
  `NSColorPanel` (`panel.frame.contains(NSEvent.mouseLocation)`, экранные координаты); клики вне
  панели и программное закрытие работают. `hidePopover()` и закрытие в `togglePopover()` вызывают
  `popover.close()` (принудительное закрытие без консультации с делегатом). Владение панелью
  (`popoverOwnsColorPanel`) выставляется observer'ом `NSWindow.didBecomeKeyNotification` для
  `NSColorPanel.shared` (подписан в `setupPopover()`), только пока popover показан; только в этом
  случае `popoverDidClose` делает `NSColorPanel.shared.orderOut(nil)` и сбрасывает флаг — панель,
  открытая из главного окна, не затрагивается.
- Размер popover `320×424` не менялся.
- Локализация ru/en. Версия **1.1.5** (`CFBundleVersion 32`); `swift test` — **108 тестов в
  16 сьютах**; `scripts/build-app.sh` и `codesign --verify --deep --strict "dist/DrunkDeer Control.app"`
  — успешно.
- Проверка `ColorPicker` (временный обход детекта клавиатуры откачен, `state.json` восстановлен):
  до первого фикса `AppDelegate` клик в панели цветов закрывал popover, но цвет применялся;
  интерактивно (на прежней ревизии `AppDelegate`) проверен основной сценарий — панель «Цвета»
  открывается из popover, popover остаётся открыт, клик по колесу меняет
  `equalizerSolidColorHex` (`FF8800 → 00F351`), свотч и цвет обновляются, состояние сохраняется;
  повторное открытие popover после этого не подтверждено (AX-клик не открыл). Граничные случаи
  закрытия итогового `AppDelegate` (клик вне панели при видимой `NSColorPanel`, принудительное
  закрытие через «Открыть приложение»/по статус-айтему, панель, открытая из главного окна,
  владение панелью по `didBecomeKeyNotification`) проверены только сборкой и ревью кода,
  интерактивно — нет.
- Визуальная проверка (тёмная тема, без прокрутки): ru «Один цвет» (`FF8800`) —
  `/private/tmp/eqtheme_popover_ru_solid_dark_noscroll.png` + кроп
  `eqtheme_popover_crop_ru_solid_dark_noscroll.png`; en «Цветной» —
  `eqtheme_popover_en_gradient_dark_noscroll.png` + кроп; вкладки/свотчи/`ColorPicker` видны сразу,
  «Сейчас на клавиатуре» ниже и доступна прокруткой; en при выключенном эквалайзере без
  изменений. Светлый popover через launch-хуки снять не удалось: `--light` задаёт только
  `window.appearance`, а popover при тёмной системной теме остаётся тёмным даже при
  `state.theme = "light"` (`NSApp.appearance = .aqua`); светлая тема popover не проверена.

## Автовосстановление подсветки после временного запрета HID (v1.1.6)

- Симптом (2027-01-02 ~16:23:45): подсветка клавиатуры замерла на последнем кадре эквалайзера,
  превью в приложении продолжало анимироваться; после этого новые кадры на клавиатуру не
  уходили до перезапуска/смены состояния.
- Причина: системный **Secure Event Input** (`secureTextInput`) на время делает ядро
  недоступным для записи в keyboard-HID без приватного entitlement (`IOHIDLibUserClient is not
  entitled for IOHIDLibUserClient keyboard access`); `IOHIDDeviceSetReport` возвращает
  `0xe00002e2` = `kIOReturnNotPermitted`. Наблюдались два окна: 16:22:58–16:23:04.9 и
  16:23:45–16:23:49.4. После первой ошибки восстановление случайно произошло из-за действий
  пользователя (перезапуск tap → `scheduleLightingPush` → `pushLighting`), после второй — нет.
- Ошибка в коде: `runEqualizerLoop` (`AppModel+Equalizer.swift`) и `runAnalogLightingLoop`
  (`AppModel+AnalogLighting.swift`) в `catch` сбрасывали `equalizerShownColors`/`analogShownColors`
  в `nil` и выходили — `isEqualizerActive`/`isAnalogPressLightingActive` требуют `shown != nil`,
  поэтому кадры больше не отправлялись, автоповтора baseline не было. В `pushLighting` был только
  `recoverConnection()` для `HIDError.transport`. В `HIDController.sendTrackingStart` ошибка
  `rawSend` глоталась (`trackingRunning = false`), и поток `0xB6 03 01` после временного запрета
  сам не перезапускался (карта глубин, Fn + ноб, аналоговая подсветка нажатия).
- Исправление:
  - `HIDError.notPermitted` (ru «macOS не разрешила запись в клавиатуру (возможно, включён
    защищённый ввод)» / en “macOS did not permit writing to the keyboard (secure input may be
    active)”) и `HIDError.setReportFailure(_:)`: `kIOReturnNotPermitted` → `.notPermitted`, иначе
    `.transport("SetReport \(result)")`; `HIDController.rawSend` использует его.
  - `HIDController.sendTrackingStart`: при ошибке `rawSend` — `scheduleTrackingRetry()` (тот же
    `trackingWatchdogTask`/поколение при `trackingWanted && !trackingRunning
    && trackingOperationDepth == 0 && generation == && device != nil && !isFlashing`); отмена —
    `stopTrackingStream`/`closeCurrentDevice`/`suspendKeyTracking`. Повтор с экспоненциальным
    backoff: `trackingRetryDelay` 150 → 300 → 600 → 1000 мс (далее 1 с), сбрасывается к 150 мс
    в `startTrackingStream()` и при успешном `sendTrackingStart()`. Существующий 35-мс watchdog
    не менялся.
  - `AppModel`: `lightingRecoveryTask`, `lightingRecoveryGeneration`, `lightingRecoveryPending`,
    `lightingErrorStatusID`. `pushLighting(announce:reportsErrors:)`: успех сбрасывает
    `lightingRetryScheduled`, снимает свой error-статус (если он всё ещё показан) и вызывает
    `cancelLightingRecovery()`; в `catch` ошибка показывается только при `reportsErrors` (id
    статуса запоминается); `catch is CancellationError` тихо выходит без переарминга; для
    не-`.transport` ошибок (`notPermitted`, `notOpen` и т.п.) — `lightingRecoveryPending = true`
    и `scheduleLightingRecovery()` только если `isReady && !isFlashing` (если устройство ушло
    во время push — `.disconnected`/отказ разрешения — recovery не переармируется, baseline
    отправит следующее подключение через `identifyAndAttach` → `scheduleLightingPush`); для
    `.transport` — прежний `recoverConnection()` без recovery-цикла, `lightingRetryScheduled`
    ставится `true` перед reconnect и сбрасывается только успешным `pushLighting` (в
    `deviceClosed()` не сбрасывается: одно переподключение до успеха, без бесконечного цикла
    при устойчивой `.transport` ошибке). `scheduleLightingRecovery()`: раз в 1 с
    (`lightingRecoveryInterval = 1_000_000_000`) тихий baseline-push, пока не успех; при
    `!lightingRecoveryPending` или `!isReady` цикл выходит (в хвосте при совпадении поколения
    сбрасывает `lightingRecoveryTask = nil` и `lightingRecoveryPending = false`), при
    `isFlashing`/`osdActive` пропускает тик. `cancelLightingRecovery()` — в `deviceClosed()`,
    `onPermissionDenied` и `startFirmwareFlash()`.
  - `DeviceSession.withDevice`: `try Task.checkCancellation()` сразу после `await acquire()` (до
    `suspendKeyTracking` и body), чтобы отменённая recovery-задача не отправила запоздалый
    baseline после успешного push другой задачи.
  - Циклы `runEqualizerLoop`/`runAnalogLightingLoop`: отдельный `catch is CancellationError`
    просто выходит; в общем `catch` сбрасывают `shown = nil` и только при `isReady && !isFlashing`
    ставят `lightingRecoveryPending = true` и вызывают `scheduleLightingRecovery()`.
  - Тесты (`HIDErrorTests`): `setReportFailure(kIOReturnNotPermitted) == .notPermitted`,
    `setReportFailure(kIOReturnNotOpen) == .transport(...)`, непустое описание `.notPermitted`.
    Итог: **111 тестов в 17 сьютах**. Версия **1.1.6** (`CFBundleVersion 33`).
- Побочное наблюдение (не входит в патч, отдельная задача): при развёрнутом превью главный поток
  почти на 100 % занят перерисовкой `EqualizerPreviewView`, CPU процесса 40–49 %, CoreAudio
  пишет `skipping cycle due to overload`.
- Проверка: `swift test` — 111 тестов в 17 сьютах; `scripts/build-app.sh` и
  `codesign --verify --deep --strict "dist/DrunkDeer Control.app"` — успешно; версия бандла
  1.1.6 (33). Живой сценарий с Secure Event Input интерактивно не воспроизводился — проверка
  тестами, сборкой и ревью кода. Зависшая у пользователя подсветка восстановится после
  перезапуска приложения или переключения эквалайзера (baseline уйдёт заново). Правки по
  ревью: переарминг recovery только при `isReady && !isFlashing` (иначе вечный 1-Гц цикл без
  клавиатуры), `checkCancellation` в `withDevice` и `catch is CancellationError` в
  `pushLighting`/циклах, `lightingRetryScheduled` не сбрасывается в `deviceClosed()`, backoff
  ретрая трекинга до 1 с.
