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
