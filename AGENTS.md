# DrunkDeer Menu — правила работы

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
codesign --verify --deep --strict "dist/DrunkDeer Menu.app"
```

- Приложение для проверки запускать напрямую из бандла:
  `dist/DrunkDeer Menu.app/Contents/MacOS/DrunkDeerMenu --dark`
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
