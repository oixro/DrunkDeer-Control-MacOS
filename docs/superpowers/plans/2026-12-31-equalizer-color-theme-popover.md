# Цветовая тема эквалайзера в popover строки меню (v1.1.5)

## Цель

Повторить выбор цветовой темы «Звукового эквалайзера» («Цветной» градиент / «Один цвет» + палитра и произвольный цвет) в popover строки меню (`StatusPopoverView`).

## Решение

- Контролы темы показываются в `equalizerRow`, когда эквалайзер включён (`model.equalizerEnabled`): в выключенном состоянии popover остаётся компактным, а над строкой эквалайзера уже есть цвет выбранного эффекта. При включённом эквалайзере блок эффектов/цвета скрыт, поэтому место есть.
- Состав блока:
  - подпись «Цветовая тема» / “Colour theme”;
  - `DeerGlassTabs` (`.controlSize(.mini)`) с опциями «Цветной» / “Coloured” (`rainbow`) и «Один цвет» / “Single colour” (`circle.fill`), биндинг к `model.setEqualizerColorTheme`;
  - при `.solid` — 7 палитровых свотчей (те же hex `FF0000`, `00FF00`, `0000FF`, `FFFF00`, `FF00FF`, `00FFFF`, `FFFFFF`, цвет из hex, кольцо выбранного, `.isSelected`) и `ColorPicker` с биндингом к `model.equalizerSolidColorHex`; всё `.disabled(model.isFlashing)`.
- Ширина popover остаётся `320×424`; средний блок — `ScrollView(.vertical, showsIndicators: true)` + `.scrollIndicators(.visible)`, чтобы полоса прокрутки была видна при переполнении.
- Порядок блоков в `dashboard`: при включённом эквалайзере сначала `lightingControls` (выбор темы и цвета виден сразу, без прокрутки), затем `statusPanel` («Сейчас на клавиатуре»); при выключенном — прежний порядок (`statusPanel`, затем `lightingControls`).
- В `Theme.swift` добавлен общий список `LightingPalette.hexColors` для `LightingView` (вместо `LightingView.customPaletteHex`) и блока popover; туда же вынесены общие хелперы `colorFromHex(_:)` (новый) и `hexString(from:)` (бывший приватный метод `LightingView`). У свотчей в popover — тонкий контур `Color.primary.opacity(0.18)`, чтобы белый свотч был виден на светлой панели.
- `AppDelegate`: `popoverShouldClose(_:)` возвращает `false` только при клике внутри видимой `NSColorPanel` (`panel.frame.contains(NSEvent.mouseLocation)`), клики вне панели и программное закрытие работают; `hidePopover()` и закрытие в `togglePopover()` используют `popover.close()`. Observer `NSWindow.didBecomeKeyNotification` для `NSColorPanel.shared` выставляет `popoverOwnsColorPanel` только пока popover показан, и только тогда `popoverDidClose` вызывает `NSColorPanel.shared.orderOut(nil)` и сбрасывает флаг (панель, открытая из главного окна, не затрагивается).
- Новые строки — `L10n.t(...)` на двух языках.

## Файлы

- `Sources/DrunkDeerControl/Views/StatusPopoverView.swift` (основное).
- `Sources/DrunkDeerControl/Views/Theme.swift` / `LightingView.swift` — только если выносим общий helper цвет↔hex.
- `Resources/Info.plist`: `1.1.4 → 1.1.5`, `CFBundleVersion` `31 → 32`.
- `README.md`, `README.ru.md`, `AGENTS.md`: текущая версия, история 1.1.5, описание popover, журнал проверки, раздел AGENTS.
- План: `docs/superpowers/plans/2026-12-31-equalizer-color-theme-popover.md`.

## Проверка

1. `swift test` — 108 тестов в 16 сьютах (изменений ядра нет).
2. `scripts/build-app.sh`, `codesign --verify --deep --strict "dist/DrunkDeer Control.app"`, версия в бандле `1.1.5` / `32`.
3. Визуальная проверка popover через `--popover --dark` (временный обход детекта клавиатуры с бэкапом/восстановлением `AppModel.swift` и `state.json`): тёмная тема без прокрутки, эквалайзер включён — ru «Один цвет» (`FF8800`, `/private/tmp/eqtheme_popover_ru_solid_dark_noscroll.png` + кроп) и en «Цветной» (`eqtheme_popover_en_gradient_dark_noscroll.png` + кроп): вкладки, свотчи и ColorPicker видны сразу, «Сейчас на клавиатуре» ниже и доступна прокруткой; en при выключенном эквалайзере без изменений; кнопка «Открыть приложение» видима. Светлый popover через launch-хуки не снят: `--light` меняет только оформление окна, а popover при тёмной системной теме остаётся тёмным даже при `state.json` `theme: "light"` (`NSApp.appearance = .aqua`); светлая тема popover не проверена.
4. Проверка ColorPicker: до первого фикса `AppDelegate` клик в панели цветов закрывал popover, но цвет применялся; основной сценарий проверялся интерактивно на прежней ревизии `AppDelegate` — панель «Цвета» открывается, popover остаётся открыт, клик по колесу меняет `equalizerSolidColorHex` (`FF8800 → 00F351`), свотч/цвет обновляются, состояние сохраняется; повторное открытие popover после этого не подтверждено (AX-клик не открыл). Граничные случаи закрытия итогового `AppDelegate` (клик вне панели при видимой `NSColorPanel`, принудительное закрытие через «Открыть приложение»/статус-айтем, панель, открытая из главного окна, владение панелью по `didBecomeKeyNotification`) проверены только сборкой и ревью кода, интерактивно — нет. Временный обход детекта клавиатуры откачен, `state.json` восстановлен.
5. Финальный QA + ревью, затем коммит, push и ручная публикация релиза v1.1.5 (AutoDeploy в очереди).
