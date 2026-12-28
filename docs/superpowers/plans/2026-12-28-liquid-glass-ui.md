# Liquid Glass UI redesign (bilalgursen/liquid-glass rules) — v1.1.2

**Goal:** Bring the app interface in line with the rules of `bilalgursen/liquid-glass`
(`llms.txt`, `docs/layout.md`, `skills/liquid-glass/SKILL.md`), using native macOS 26
SwiftUI Liquid Glass (`glassEffect`, `GlassEffectContainer`, spring animations). No new
dependencies, no WebGL/React code copied.

**Reference rules applied**
- Glass on controls (buttons, tabs, menus/selects, sliders, switches), plain panels for
  sidebar/cards/content surfaces. No `glassEffect` on large layout boxes.
- One height per row (32 compact via `.controlSize(.small)`, 40 regular, 48 large).
  Separate glass buttons stay >= 8 px apart; related actions share one glass button group.
- Icons for actions, words for choices; icon-only buttons have help/accessibility labels.
- Segmented choices use a traveling glass lens (`DeerGlassTabs`), horizontal or vertical.
- Menus/pickers use a glass button that opens the native menu (`DeerGlassMenuButton`).
- Statuses/pills with sentences are plain elements (no glass badges).
- Spring motion for lens travel and button hover/press; honour `accessibilityReduceMotion`.

**Files**
- `Sources/DrunkDeerControl/Views/Theme.swift` — add design system:
  `deerPanel(padding:cornerRadius:)`, update `DeerGlassButtonStyle` (sizes from
  `controlSize`, spring hover/press, interactive glass), `DeerGlassButtonGroup`,
  `DeerGlassButtonGroupItem`, `DeerGlassButtonGroupSeparator`, `DeerGlassTabs` +
  `DeerGlassTabOption` + `TrackStyle`/`tint`, `DeerGlassMenuButton`, plain `PillLabel`.
- `SidebarView.swift` — plain panel, vertical glass tabs with sliding lens, glass Refresh,
  version text; mode help popover plain content.
- `LightingView.swift` — panels plain; source picker -> `DeerGlassTabs`; microphone picker ->
  `DeerGlassMenuButton`; group actions; standard toggle sizes/padding.
- `TriggerView.swift` — panels plain; preset row -> `DeerGlassButtonGroup`; bottom actions
  grouped (secondary group + separate prominent Apply); consistent heights.
- `RemapView.swift` — panels plain; layer picker -> `DeerGlassTabs` with counters;
  "New key" -> `DeerGlassMenuButton`; actions grouped.
- `SettingsView.swift` — panels plain; language/theme -> `DeerGlassTabs`; help links group.
- `ProfilesView.swift` — panel plain; Create/Import group; row action icon buttons in a
  glass group; selected profile plain accent fill.
- `FirmwareView.swift` — panels plain; buttons normalized/spacing.
- `StatusPopoverView.swift` — panels plain; keep fixed 320x424 (compact 32 px controls);
  effect menu -> `DeerGlassMenuButton`; color dots; main action full-width glass (compact).
- `EmptyStateView.swift`, `StatusLineView.swift` — plain panels/footer; keep buttons glass.
- `ReapplyBanner.swift`, `FlashOverlayView.swift` — keep as glass toast/dialog (allowed).
- `Resources/Info.plist` — 1.1.1 -> 1.1.2, CFBundleVersion 28 -> 29.
- `README.md`, `README.ru.md`, `AGENTS.md` — document the design system and v1.1.2.

**Acceptance**
- `swift test` (102 tests, untouched logic), `scripts/build-app.sh`,
  `codesign --verify --deep --strict "dist/DrunkDeer Control.app"`.
- Launch `dist/DrunkDeer Control.app` with `--tab lighting --dark` and `--light`; inspect
  screenshots for all tabs and `--popover`; no clipped content or overflow.
- No control glass on large panels/sidebar; controls have consistent heights/gaps and
  spring lens selection; popover still fits 320x424; keyboard/equalizer behavior untouched.
