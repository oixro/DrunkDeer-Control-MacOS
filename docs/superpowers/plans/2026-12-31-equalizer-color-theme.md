# Цветовая тема визуализатора звука (v1.1.4)

## Цель

Дать пользователю выбор цветовой темы для «Звукового эквалайзера» (визуализатора звука):
- **Цветной** — текущий вертикальный градиент «зелёный → красный»;
- **Один цвет** — все горящие клавиши столбцов окрашиваются одним выбранным цветом (7 палитровых цветов или произвольный через ColorPicker), дробная верхняя клавиша по-прежнему приглушается гамма-коррекцией.

Настройка сохраняется в `state.json`, сразу применяется к превью и клавиатуре (инкрементальными пакетами, без смены частоты кадров), по умолчанию — «Цветной» (текущее поведение).

## Контракты

### DrunkDeerKit
- Новый файл `Sources/DrunkDeerKit/EqualizerColorTheme.swift`:
  ```swift
  public enum EqualizerColorTheme: String, Codable, CaseIterable, Sendable {
      case gradient
      case solid
  }
  ```
- `EqualizerLayout`:
  - `public static let defaultSolidColorHex = "00FF00"`
  - `public static func normalizedSolidColorHex(_ raw: String) -> String` — `#`/пробелы/регистр нормализуются; невалидный hex → `defaultSolidColorHex`.
  - `public static func colors(levels: [Double], theme: EqualizerColorTheme = .gradient, solidColorHex: String = defaultSolidColorHex) -> [Int: String]`
    - `.gradient` — ровно как раньше (`LightingOSD.volumeGradientHex(rowFromTop:)`);
    - `.solid` — полные клавиши получают `normalizedSolidColorHex(solidColorHex)`, дробная верхняя — `scaled(base, pow(fraction, 1.0 / 2.2))`; тишина — `000000`.
- `PersistedState`:
  - `public var equalizerColorTheme: EqualizerColorTheme` (по умолчанию `.gradient`);
  - `public var equalizerSolidColorHex: String` (по умолчанию `"00FF00"`);
  - толерантный decode отсутствующих/неизвестных значений (`.gradient` / default hex);
  - `normalized()` нормализует `equalizerSolidColorHex`.
  - В `ConfigurationProfile` не входит (как `equalizerEnabled`/`equalizerSource`).

### DrunkDeerControl (логика)
- `AppModel`:
  - `@Published var equalizerColorTheme: EqualizerColorTheme`
  - `@Published var equalizerSolidColorHex: String`
  - загрузка в `init`, запись в `persist()` через `PersistedState(...)`.
- `AppModel+Equalizer.swift`:
  - `func setEqualizerColorTheme(_ theme: EqualizerColorTheme)`
  - `func setEqualizerSolidColorHex(_ hex: String)`
  - приватный хелпер `equalizerColors(levels:)` и обновление превью/клавиатуры (`scheduleEqualizerUpdate()` при включённом эквалайзере).
  - все вызовы `EqualizerLayout.colors(levels:)` в `AppModel+Equalizer.swift` и `AppModel+Operations.swift` (baseline в `pushLighting`) идут через хелпер с текущей темой/цветом.

### UI (`LightingView.swift`, `equalizerCard`)
- В карточке «Звуковой эквалайзер» после выбора источника:
  - подпись «Цветовая тема» / “Colour theme”;
  - `DeerGlassTabs` (`.controlSize(.small)`, ширина до 320): «Цветной» / “Coloured” (`rainbow`) и «Один цвет» / “Single colour” (`circle.fill`), биндинг к `setEqualizerColorTheme`;
  - при `.solid`: ряд из 7 цветных точек палитры (`customPaletteHex` + `palette[index]`, selected ring, accessibility traits) и `ColorPicker` с биндингом на `model.equalizerSolidColorHex` через `hexString(from:)`; всё `.disabled(model.isFlashing)`.
- Обновить описание карточки: цвет — градиент от зелёного к красному или один выбранный цвет (ru/en).
- Все новые строки — `L10n.t(...)` на двух языках.

## Тесты
- `EqualizerLightingTests`: сплошной цвет на всех рядах, дробная верхняя клавиша, нормализация/фолбэк невалидного hex, дефолтный градиент без изменений.
- `StateStoreTests`: дефолты, round-trip `.solid` + hex, отсутствие ключей в старом state, неизвестная тема → `.gradient`, нормализация hex в `normalized()`.

## Версия и документация
- `Resources/Info.plist`: `1.1.3 → 1.1.4`, `CFBundleVersion` `30 → 31`.
- `README.md`, `README.ru.md`: текущая версия 1.1.4, история версий (пункт про цветовую тему), раздел эквалайзера, журнал проверки v1.1.4.
- `AGENTS.md`: раздел `## Цветовая тема эквалайзера (v1.1.4)` с контрактами, UI и результатами проверки.

## Проверка
1. `swift test` — все тесты (ожидается 105+ в 16 сьютах).
2. `scripts/build-app.sh`, `codesign --verify --deep --strict "dist/DrunkDeer Control.app"`.
3. Визуальная проверка (временный обход детекта клавиатуры, затем полный откат `AppModel.swift` и `state.json`): вкладка «Подсветка» с включённым эквалайзером, переключение темы на «Один цвет», скриншоты тёмной/светлой темы и русской локали; проверить, что controls помещаются и превью/цвет меняются.
4. QA и review перед коммитом; коммит, push, ручная публикация релиза v1.1.4 (AutoDeploy в очереди).
