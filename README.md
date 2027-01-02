# DrunkDeer Control

<p align="center">
  <a href="README.md"><img alt="English" src="https://img.shields.io/badge/English-111827?style=flat-square"></a>
  <a href="README.ru.md"><img alt="Русский" src="https://img.shields.io/badge/Русский-1F6FEB?style=flat-square"></a>
</p>

<p align="center">
  <img src="docs/screenshots/trigger-dark.png" alt="DrunkDeer Control — Rapid Trigger in a macOS 27 window" width="900">
</p>

<p align="center">
  <a href="#features"><img alt="macOS 26+" src="https://img.shields.io/badge/macOS-26%2B-111827?style=flat-square&logo=apple&logoColor=white"></a>
  <a href="#build-and-run"><img alt="Swift 6.2" src="https://img.shields.io/badge/Swift-6.2-F05138?style=flat-square&logo=swift&logoColor=white"></a>
  <a href="#ui-and-sources"><img alt="SwiftUI Liquid Glass" src="https://img.shields.io/badge/UI-Liquid%20Glass-F2A33A?style=flat-square"></a>
  <a href="LICENSE"><img alt="License MIT" src="https://img.shields.io/badge/license-MIT-22C55E?style=flat-square"></a>
</p>

<p align="center">
  A native macOS app that controls the <b>DrunkDeer A75 ANSI</b> keyboard directly over USB HID:
  Rapid Trigger with live key travel, lighting, remapping across the Base / Fn / Fn2 layers, and
  firmware updates.<br>
  No browser, web driver, background daemons, or telemetry.
</p>

---

## Contents

- [Download](#download)
- [Screenshots](#screenshots)
- [Features](#features)
- [Requirements](#requirements)
- [Build and run](#build-and-run)
- [Input Monitoring permission](#input-monitoring-permission)
- [Usage](#usage)
- [Firmware: important details](#firmware-important-details)
- [Security and limitations](#security-and-limitations)
- [Data storage](#data-storage)
- [Architecture](#architecture)
- [Development and verification](#development-and-verification)
- [UI and sources](#ui-and-sources)
- [License](#license)

## Download

Ready-to-use builds are published automatically (GitHub Actions, workflow **AutoDeploy**) on the
[**Releases**](https://github.com/oixro/DrunkDeer-Control-MacOS/releases/latest) tab whenever the
version in `main` changes:

- **`DrunkDeerControl-forMacOS-v<version>.dmg`** — open the disk image and drag “DrunkDeer Control” into “Applications”;
- **`DrunkDeerControl-forMacOS-v<version>.zip`** — unzip and move the app into “Applications”.

> The app is **ad-hoc signed** (no Developer ID, no notarization). On first launch macOS may say
> the developer cannot be verified: right-click the app → **“Open” → “Open”**, or run in Terminal:
> ```bash
> xattr -dr com.apple.quarantine "/Applications/DrunkDeer Control.app"
> ```

> **After the app rename (v1.0.20):** the app uses the new identifier
> `local.oixro.drunkdeer-control`, so macOS will ask you to grant “Input Monitoring”,
> “Accessibility”, and “Screen & System Audio Recording” again. Saved settings, profiles, and
> keymaps are migrated automatically from the old
> `~/Library/Application Support/DrunkDeerMenu` folder to
> `~/Library/Application Support/DrunkDeerControl`.

## Screenshots

| Rapid Trigger · live key travel | Lighting |
|---|---|
| ![Rapid Trigger](docs/screenshots/trigger-dark.png) | ![Lighting](docs/screenshots/lighting-dark.png) |

| Keys · Base / Fn / Fn2 layers | Firmware |
|---|---|
| ![Keys](docs/screenshots/remap-dark.png) | ![Firmware](docs/screenshots/firmware-dark.png) |

| Light theme | Popover: status and quick lighting |
|---|---|
| ![Light theme](docs/screenshots/trigger-light.png) | ![Popover](docs/screenshots/status-popover.png) |

| App settings |
|---|
| ![Settings](docs/screenshots/settings-dark.png) |

> The interface follows **macOS 27 Liquid Glass**: a floating glass sidebar, glass cards and buttons,
> a transparent titlebar, and a soft gradient background with coloured accents. A full 940×700
> settings window; the menu bar popover shows status and lets you quickly switch lighting, effect,
> and colour without opening the window.

## Features

DrunkDeer Control is a native macOS alternative to the official DrunkDeer web driver for the A75
ANSI keyboard. It talks to the same keyboard directly over USB HID, matches the core features of the
web version (Rapid Trigger, RDT / Last Win, layer remapping, lighting, profiles), does not need a
browser, and adds capabilities the web driver does not have.

### DrunkDeer Control extras

- **Live key travel.** On the Rapid Trigger tab, keys on the A75 map fill bottom-up in proportion to
  travel depth (`0xB7`, re-armed every 20 ms). The scale matches the official driver: Legacy
  (0.033) — 33 counts, OldHighPrec — 200, 0.2 mm dead zone, clamped to 100 %.
  **⌥ + click** adds keys to a multi-selection; the **“Scan threshold”** slider (0…50 %, default
  10 %) hides sensor noise and affects display only — nothing is written to the keyboard.
- **Volume & brightness indicator on the keyboard.** When the knob turns, the keyboard shows the
  level for 1.2 seconds: volume as a green-to-red bottom-up gradient, brightness as a white fill.
  The app reads system volume (CoreAudio) and built-in display brightness, draws a frame with
  “Custom lighting”, then restores the saved effect. The first frame is sent as 7 packets; each
  following step sends only the keys that changed, so there is no blinking. If the app quits while
  the indicator is visible, the original lighting is restored.
- **Knob brightness.** While Fn is held, turning the knob changes display brightness instead of
  volume: the app intercepts system media events and posts standard brightness key events. Without
  Fn the knob works as usual; “Accessibility” permission is required. Fn is detected from the
  live-tracking stream; while lighting is being updated (analog press lighting, indicator), the
  stream is paused for the packet write and resumed immediately afterwards. While the audio
  equalizer is on, knob brightness is disabled (the knob changes volume as usual) so it does not
  compete with the equalizer.
- **Analog press lighting.** An add-on to the “Press to light” effect (enabled in its card): a key
  glows in the selected colour in proportion to press depth. Frames are sent as incremental
  packets without blanking the keyboard; on exit or effect change the normal “Press to light”
  behaviour returns. Disabled while the equalizer is on.
- **Audio equalizer.** Captures audio from the selected source — Mac system audio through a Core
  Audio process tap, or a microphone through Audio Queue (512-frame ≈ 11 ms buffers, stereo mixed
  to mono); audio is never recorded or saved. The microphone can be the macOS default input or a
  specific Core Audio input device picked from the list in the card; the device list refreshes when
  the app becomes active, and switching the source or microphone restarts capture immediately. The
  signal is split into 12 logarithmic bands from 50 Hz to 12 kHz (FFT 2048, Hann window, AGC and
  smoothing, ~30 fps), and drawn as 12 columns across the keys with a fractional top key. The
  colour theme is chosen in the card: **Coloured** (the classic green→red gradient, default) or
  **Single colour** (one colour for all lit keys — 7 palette swatches plus an arbitrary
  ColorPicker); the choice is saved to `state.json`, and the preview and the keyboard use the same
  theme. The analyser levels are targets only: a ~60 Hz display loop interpolates the
  bars toward them with a time-based smoother, and a dedicated 28 ms timer sends only the keys that
  changed to the keyboard (a steady ~36 Hz cadence; writing packets much faster, e.g. 57 per
  second, made the keyboard flicker even on keys that were not in the packet). The in-app preview
  follows every ~60 Hz tick. The fractional top key is gamma-corrected (`fraction^(1/2.2)`), so its
  perceived brightness grows evenly from 0 to full across the key instead of popping on as soon as
  the bar enters it. Before the first colour frame the app sends the custom-lighting mode-select
  packet (`AE 01 00 00 13 00 <brightness> 00`). The A75 firmware briefly falls back to its stored
  preset effect (the orange/red flash) when a full 13-entry colour packet is followed a few
  milliseconds later by a small packet, so incremental change packets carry **at most 12 keys
  each**: a frame with 14+ changed keys is split into 12 + the rest (12+1 … 12+12 tested clean,
  13+1/2/5 flashed) and still goes out in the same tick, keeping the animation responsive. While
  the bars are steady (quiet passages, a paused track, silence) the sender repeats one unchanged
  key’s colour as a keep-alive, so the keyboard stays dark in silence. System audio requires
  “Screen & System Audio Recording”; the microphone requires the “Microphone” permission. While
  the equalizer is on, other effects are hidden and add-ons (knob brightness, volume & brightness
  indicator, analog press lighting, live key travel) are disabled — the equalizer gets the
  keyboard’s HID channel to itself and runs smoothly. The card has a collapsible **“Keyboard
  preview”** (collapsed by default): with the equalizer on it mirrors the lighting in real time;
  with the equalizer off it shows what the equalizer would look like under the selected source
  (analysis for the preview only — the keyboard is not touched), and in silence it switches to an
  animated demo (labels “Live” / “Demo”).
- **Hidden presets.** The crossed-out eye icon moves an effect from the main grid into the
  **“Hidden”** section, where it can be applied or restored. In the popover, hidden effects live in
  a submenu. Hidden state is stored locally and is not written to the keyboard.
- **Mac / Windows mode badge.** The sidebar and popover show the keyboard’s current mode; clicking
  the badge opens a hint. The keyboard itself switches modes: **Fn2 + W** — Windows, **Fn2 + M** —
  Mac; there is no USB command to switch modes, and the keyboard reconnects after switching. Mac
  and Windows modes use different firmware images.
- **Menu bar, Dock, and settings.** The popover shows status, Rapid Trigger, the selected key, and
  firmware, and offers quick lighting, effect, colour, and **Audio equalizer** switching. Settings include language
  Русский / English, theme Auto / Light / Dark, launch at login, automatic firmware check (at most
  once every 6 hours), Dock and menu bar icon visibility, menu bar icon choice (monochrome filled /
  outline app icon or SF Symbols), and help.
- **Security.** On launch and connection the app writes nothing to the keyboard — the first write
  happens only after a user action; HID commands are serialized and values are clamped in packet
  builders.

## Requirements

- macOS **26.0 or later** (tested on macOS 27.3, arm64). UI reference: macOS 27.
- Swift 6.2+ / Command Line Tools (full Xcode is not required).
- DrunkDeer A75 ANSI keyboard over USB: `05AC:024F` (macOS variant) or `352D:2383` (Windows
  variant). Other models are detected but not supported.

## Build and run

```bash
git clone https://github.com/oixro/DrunkDeer-Control-MacOS.git
cd DrunkDeer-Control-MacOS

swift test                   # 100 unit tests (Swift Testing)
scripts/build-app.sh         # release build -> dist/DrunkDeer Control.app (ad-hoc signed)
scripts/package-release.sh   # dist/DrunkDeerControl-forMacOS-v<version>.dmg and .zip for release
open "dist/DrunkDeer Control.app"
```

The built app is at `dist/DrunkDeer Control.app`. It is ad-hoc signed for local use; no installer
or drivers are required. On every push to `main` that changes code, resources, or scripts, the
**AutoDeploy** workflow (`.github/workflows/release.yml`) runs the tests, builds the app, packages
DMG/ZIP, and creates or updates a GitHub Release tagged `v<version from Info.plist>`. To ship a new
version, bump the patch version in `Resources/Info.plist` and push to `main`.

## Input Monitoring permission

On the first normal launch macOS may ask for **Input Monitoring** for `DrunkDeer Control`. If the
window shows the “Keyboard access needed” banner:

1. Click “Open Settings”.
2. Enable `DrunkDeer Control` under “Privacy & Security → Input Monitoring”.
3. Return to the app and click “Check again”.

The app is not sandboxed and makes no network requests except checking for and downloading the
official firmware updater.

## Usage

### Settings window

- **Rapid Trigger.** The toggle applies immediately (turns RT on/off, sends key points and the
  common switch; turning RT off also disables RDT and Last Win). Select a key on the map (W by
  default), adjust the sliders, and click “Apply”. “Copy to all” copies the selected key’s values
  to all 126 slots. The “WASD / All / Letters / Numbers / Main only” presets and “Reset key / Reset
  all” buttons make group edits fast. **Release Dual-Trigger (DKS):** enable the toggle to show the
  groups card. Click a “Press” (or “Release”) slot, then click the desired key on the map; after
  both keys are assigned, click “Apply”. To tune a pair key’s actuation/downstroke, select it on
  the map (with no active slot) and move the sliders. **Last Win (SOCD):** assign key pairs in the
  same way (for example A and D); the “Replace full action” toggle is sent immediately.
  While the tab is open, press keys — the map shows live travel, and the selected key shows a
  percentage (0.033: full travel ≈33 counts → 100 %).
  **Multi-select:** hold **⌥ Option** and click keys to add/remove them from the selection (the
  last clicked key becomes primary). Actuation and sensitivity sliders apply to all selected keys
  at once; “Copy to all” still copies the primary key’s values to all 126 slots. Saving settings
  pauses the tracking stream and resumes it afterwards.
- **Lighting.** Effect grid on the left; colour (if supported), brightness, and speed on the right.
  An effect outside the catalogue is replaced with “Off”. For “Off”, colour and speed are hidden
  and brightness is unavailable. For **“Custom lighting”**, a key map appears below the grid:
  click a key (⌥ + click for several, or “Select all”), then pick a palette swatch or use the
  ColorPicker; the colour is applied and sent to the keyboard immediately. “Clear colour” removes
  the paint from selected keys. The crossed-out eye on a preset (except “Off”) hides it and moves
  it into the collapsible **“Hidden”** section below the grid, where it can be applied or restored
  with the eye button. In the popover, hidden presets are removed from the main effect menu and
  grouped in the “Hidden” submenu; choosing one applies it and returns it to the main list.
- **Keys.** Choose a layer (Base, Fn, or Fn2), then a key on the map and a new assignment in the
  “New key” menu. On Fn/Fn2 layers the assignment triggers while holding Fn/Fn2 + the key; “Not
  assigned” clears it. On the Fn2 layer, keys with factory lighting shortcuts are marked with dots;
  choosing “Default — …” restores the factory function. “Reset layer” + “Apply” restore the
  selected layer’s factory values. Applying writes all three layers (42 packets) while preserving
  the factory Fn2 shortcuts.
  At the bottom there is the **“Knob brightness”** card with the “Fn + knob changes monitor
  brightness” toggle. While enabled, the app continuously reads the `0xB7` depth stream (even in
  the background) to know whether Fn is held (slot 116: 25 % travel threshold; 1–2 counts of sensor
  noise do not trigger it). While Fn is held, knob volume events (`NX_SYSDEFINED` keyType 0/1) are
  intercepted via `CGEventTap` and replaced with standard brightness events (keyType 2/3). The card
  status shows “Fn is held — the knob changes brightness”. “Knob” is the everyday name for the
  rotary encoder.
- **Profiles.** A list of local configurations; clicking a row switches the profile (saving the
  current settings into the previous one). Buttons: create, import JSON, rename, duplicate, export
  JSON, delete (the last profile cannot be deleted). After switching, click “Apply” on the Rapid
  Trigger or Keys tab to write the settings to the keyboard.
- **Firmware.** See the section below.
- **Settings.** Cards for “Language and theme” (Русский / English; Auto / Light / Dark), “Startup
  and updates” (launch at login, automatic firmware check), “Appearance” (Dock, menu bar, menu bar
  icon choice), and “Help” (guide, website, mode hint). Changes apply immediately and are saved to
  `state.json` (`language`, `theme`).

### Menu bar popover

Clicking the keyboard icon in the menu bar opens a status overview and quick lighting controls: an
on/off toggle (turning it on restores the last effect, “Always On” by default), an effect menu
(hidden presets are moved from the main list to the “Hidden” submenu), and seven colour swatches
for effects that support colour. Below them is a dedicated **“Audio equalizer”** switch: turning it
on from the menu bar makes the keyboard a 12-band equalizer driven by the selected source (system
audio or microphone; add-ons and other effects pause while it is on); turning it off restores the
previous effect. The source and microphone device are chosen in the Lighting tab; the row subtitle
reflects the active source, and the row shows the error hint if access is missing. While the
equalizer is on, the popover also shows its colour theme — **Coloured** / **Single colour** tabs
and, for a single colour, the 7 palette swatches plus a ColorPicker; while it is off this block is
hidden so the popover stays compact. With the equalizer on, the quick lighting controls (and the
colour theme) are placed above the “Currently on the keyboard” panel so they are visible without
scrolling; the middle block shows a scroll indicator when content overflows, and the ColorPicker
panel (Color panel) no longer closes the popover while you pick a colour. Changes apply
immediately and are saved. “Open
app” closes the popover and shows the window. Right-clicking the icon offers “Open app” / “Quit”.

## Firmware: important details

Firmware information comes **only from the official `https://drunkdeer-antler.com/` website** —
local archives, folders, and manual file selection are not used:

1. `https://drunkdeer-antler.com/drunk/index.html` — the official Keyboard 1.0 web driver for
   A75 / A75 Pro / G60 / G65 / G75 (on the site’s main page newer models use Keyboard 2.0, while
   classic keyboards redirect to `/drunk/index.html`);
2. the official updater link is extracted from its JS bundle:
   `cdn.shopify.com/.../DrunkdeerUpdaterV*.{zip,7z}` — currently **`DrunkdeerUpdaterV2.3.4.7z`**
   (if the page/bundle is unavailable, a pinned official V2.3.4.7z link is used);
3. the archive is **downloaded fresh every time** (no stale cache), unpacked into a temporary
   folder, and `config/config.ini` is parsed;
4. the entry matching the connected keyboard by **VID/PID and type bytes** (`Identity`) is chosen.

The current official `V2.3.4.7z` archive for A75 ANSI (`Identity 0B 04 01`):

| `config.ini` entry | Connection | Image | Version |
|---|---|---|---|
| `DEVICE1` | `05AC:024F` | `A75_ANSI_MAC/usb_hid_app_v1.0.0_2B61B097.enc` | **0.033** (`0x0021`) |
| `DEVICE0` | `352D:2383` | `A75_ANSI_WIN/usb_hid_app_v1.0.0_E714D38E.enc` | **0.039** (`0x0027`) |

For your macOS connection `05AC:024F`, the website offers version **0.033** — exactly what is
installed on the keyboard. The Firmware tab therefore shows:

> **All good — the latest version is installed**
> DrunkDeer’s website offers version 0.033 (image A75_ANSI_MAC) for your connection — it is already
> installed.

and a separate note:

> The website also has an A75_ANSI_WIN image of version 0.039 — it targets a different connection
> (VID/PID) and is not installed on your keyboard.

If the website starts offering a newer version for your connection, a **“Update X available”**
header and an **“Update firmware…”** button appear.

**Flashing sequence (same as the official Windows updater `DrunkdeerUpdaterV2.3.4`):**

1. A 64-byte report `04 A5 01` (report ID 4) padded with **0xFF** is sent — the command to reboot
   into the ROM bootloader. Zero padding on A75 0.039 is ignored (the keyboard does not enter the
   bootloader).
2. The keyboard enumerates as bootloader **`352D:1101`**; the app waits up to 30 s and pauses 1 s.
3. The bootloader is found by a separate **scheduled** `IOHIDManager` (VID `352D`, PID `1101`,
   product “RY USB Adapter”); `getv` (on macOS — 64 bytes without a leading zero, report ID 0) is
   called twice → `chip_lo`, `chip_hi`, UID, the opcode set (`0x31/0x32/0x33` + ACK `0x34`, or
   `0x01/0x02/0x03` + ACK `0x04`), and the image chip-id check are determined.
4. **Erase** `0x31`: `total u32le`, `chip_id u32le`, the first 32 bytes of the image, and the ARM
   stub (0x19C bytes for `chip_lo & 0xFFF ≥ 0x122`; taken from the official DLL).
5. **232 × Write** `0x32`: 512-byte chunks starting at byte 0x20; each needs an ACK (1 s timeout,
   retried up to 3 times).
6. **Final** `0x33`: XOR of all LE32 words of `data[0x20:]` (not the whole-file XOR from the `.enc`
   filename) + local date/time; the bootloader reboots into the app by itself.
7. The app waits for `352D:2383` (or `05AC:024F` in Mac mode) to return and verifies the version.

Before sending, the app checks: the `.enc` filename and its 8-hex XOR tag, `chip_id` from `v1.0.0`
→ `0xA100`, and bootloader compatibility. During flashing the window cannot be closed, quitting is
cancelled, and the popover shows progress. Success is counted only if the keyboard returns with the
target version.

> **Verified on a real A75 (v1.0.4):** reflashing the same version **0.039** from the app completed
> fully — `A5 01` (0xFF) → bootloader `352D:1101` “RY USB Adapter” → `getv` (`chipLo=0xB123`,
> `chipHi=0xA100`, flag 0) → erase ACK → 232/232 write ACK → final ACK → reboot and return as
> `352D:2383` with 0.039. Important: **Parallels must not grab the USB device** — with a running
> Windows VM it immediately takes over “RY USB Adapter” (`UsbExclusiveOwner = prl_vm_app`) and the
> Mac app cannot see it; stop the VM during flashing. The Firmware card also has a **“Reflash X…”**
> button to write the current version again (like the official Windows updater).

> **Mac and Windows modes use different firmware.** A75 in Mac mode (`05AC:024F`) receives the
> `A75_ANSI_MAC` image (currently 0.033), while Windows mode (`352D:2383`) receives `A75_ANSI_WIN`
> (currently 0.039). If the current mode is up to date but the other mode has a newer version, the
> app shows a warning and suggests switching the keyboard: **Fn2 + W** — Windows mode, **Fn2 + M** —
> Mac mode.

If the website is unreachable (no internet, HTTP error, archive parsing failure), the app shows a
check error and never substitutes a local file.

## Security and limitations

- On launch, connection, and firmware check the app **writes nothing** to the keyboard. The first
  write happens only after a user action (toggle, slider, button).
- All HID commands are serialized (`DeviceSession` + `SerialTaskQueue`); timeouts: identity 2 s,
  ACK 0.8 s; on disconnect a pending request fails and the UI never shows a false success.
- Packet builders clamp values: brightness/speed `0…9`, effect only from the catalogue,
  `colourIndex` UI `0…6` → A75 wire palette `1…7` (colour effects only), HID usage `0…255`, slots
  `0…125`.
- A75 0.033 actuation points and lighting are not readable from the keyboard (the firmware does
  not report them in identity). The app keeps a local model (defaults 2.0 / 0.2 / 0.2 mm; lighting
  “Off”, brightness 5, speed 5).
- After a successful flash settings are not written automatically: a banner “saved settings were
  not written automatically” appears and the “Apply” buttons become active.
- Only A75 ANSI (TypeCode 75) is supported. There are no onboard profiles, per-app auto-switching,
  Last Win / RDT / RT+ / Turbo, arbitrary per-key RGB painting, or macros.
- Live key travel displays the raw sensor on the official driver’s scale (`updateKeyHeight`:
  Legacy — 33 counts full travel, OldHighPrec — 200), not calibrated physical millimetres; the
  stream runs only on the Rapid Trigger tab while the window is active and writes no settings.
  Multi-select (⌥ + click) changes local key-point values only and is written to the keyboard with
  the “Apply” button.
- Fn/Fn2 layers and functions (`0xFB`, multimedia, mouse) are encoded from the official A75 driver
  table and cross-checked against the captured A75 Control Lab baseline; writing all three layers
  and ACKs were verified on A75 0.033, but actual triggering of arbitrary Fn/Fn2 combinations
  depends on firmware and needs physical testing. Protected Fn2 + Esc / W / M cannot be assigned.
- Firmware checks require internet and contact only the official DrunkDeer website; local updater
  archives are not read.

## Data storage

`~/Library/Application Support/DrunkDeerControl/state.json` — atomic JSON write: 126 key-point
settings, remapping for three layers (`remapOverrides`, `fn1Overrides`, `fn2Overrides`), hidden
lighting presets (`hiddenLightingEffects`), the “Knob brightness” toggle
(`fnKnobBrightnessEnabled`), scan threshold (`scanThresholdPercent`), automatic firmware check
(`autoCheckFirmware`), Dock and menu bar visibility (`showDockIcon`, `showStatusItem`), the chosen
menu bar icon (`statusItemIcon`), lighting with `lastActiveEffect`, and the `needsReapply` flag.
Older files without Fn layers and `lastActiveEffect` are read without resetting; a corrupted file
is not deleted — the app starts with defaults and shows a warning.

## Architecture

```text
Sources/DrunkDeerKit/      protocol, IOHID, archives/firmware, DeviceSession; no SwiftUI
  DeviceSpecs.swift        identity, TypeCode, version, flags, precision
  KeyboardLayout.swift     A75 layout (82 keys), default HID map
  RemapCatalog.swift       RemapBinding, layers, assignment catalogue, A75 factory tables
  KeyTracking.swift        0xB7 parser (59+59+8), updateKeyHeight scale (33 / 200), dead zone
  KnobModifier.swift       Fn threshold and volume → brightness mapping for “Knob brightness”
  AppSettingsCatalog.swift menu bar icon catalogue and validation
  Packets.swift            all HID packets and sequences (including the 42-packet remap)
  HIDController.swift      IOHIDManager, 64-byte reports with report ID 4, ACKs, 0xB7 stream
  DeviceSession.swift      serialized write operations; pauses live-tracking during writes
  FirmwareArchive.swift    .7z/.zip unpacking, config.ini, compatible image selection
  FirmwareUpdateService.swift  checks only the official DrunkDeer Antler website
  FlashPlan.swift          legacy 0xF9 plan (kept for history/tests)
  BootloaderProtocol.swift RYMicro bootloader: A5→1101→getv→0x31/0x32/0x33, stubs, ACKs
  StateStore.swift         atomic state storage + legacy folder migration
Sources/DrunkDeerControl/  AppKit shell (NSWindow, NSStatusItem, NSPopover) + SwiftUI Liquid Glass
Sources/ddctl/             dev CLI: info, firmware-check, live-selftest, tracking
Tests/DrunkDeerKitTests/   111 tests (Swift Testing): packets, layers, live-tracking, archives, state, bootloader
Resources/                 Info.plist, AppIcon.icns
scripts/                   build-app.sh, package-release.sh, make-icon.swift
docs/                      design spec, plan, screenshots
```

## Development and verification

```bash
swift test
swift run ddctl info
swift run ddctl firmware-check
swift run ddctl live-selftest   # writes to the keyboard and restores state
swift run ddctl tracking --seconds 2.5   # live 0xB7 stream: cycles / max_raw / active_slots
```

`ddctl live-selftest` applies key points, toggles RT on/off and verifies it via identity, remaps
Caps→Esc and restores defaults, sets lighting Always On → Off, restores key points 2.0/0.0/0.0 and
RT off. **Run it only if you accept temporary changes to keyboard settings.** `ddctl tracking` only
reads the depth stream (enables and disables `0xB6 03 01/00`) and changes no settings; you can
press keys during the measurement.

Debug launch arguments (used for screenshots; do not affect normal operation):
`--tab trigger|lighting|remap|firmware|settings`, `--popover`, `--light`, `--dark`.

### Verification log (2027-01-02)

- **Lighting auto-recovery after a transient HID denial (v1.1.6):** while Secure Event Input is
  active the kernel rejects `IOHIDDeviceSetReport` with `kIOReturnNotPermitted` (`0xe00002e2`).
  The equalizer and analog-lighting loops reset the shown frame in `catch` and exited, so no
  frames were sent to the keyboard any more, and live tracking (`0xB6 03 01`) did not restart
  after such a failure either. `HIDError.notPermitted` (with a localised description) and
  `HIDError.setReportFailure(_:)` now distinguish that refusal; for non-`.transport` errors
  `pushLighting` sets `lightingRecoveryPending` and quietly re-pushes the baseline once a second
  (`scheduleLightingRecovery`/`cancelLightingRecovery`) until it succeeds or is cancelled (device
  closed, permission denied, firmware start, successful push), clearing its own error status;
  recovery is re-armed only while the keyboard is ready (otherwise the loop exits and the next
  attach pushes the baseline), and cancellation (`CancellationError` in `DeviceSession.withDevice`
  and `pushLighting`) is not treated as a failure; `.transport` still reconnects once until a push
  succeeds (`lightingRetryScheduled` is not reset in `deviceClosed()`). `HIDController.sendTrackingStart`
  retries the stream start with exponential backoff 150 ms → 1 s on failure. Verified: `swift test` — **111 tests in 17
  suites** (added `HIDErrorTests`); `scripts/build-app.sh` and
  `codesign --verify --deep --strict "dist/DrunkDeer Control.app"` pass; bundle version 1.1.6
  (33). The live Secure Event Input scenario was not reproduced interactively — verified by tests,
  build and code review. Side observation (not part of this patch): with the preview expanded the
  main thread is almost 100 % busy repainting `EqualizerPreviewView`, process CPU 40–49 %,
  CoreAudio logs `skipping cycle due to overload`.

### Verification log (2026-12-31)

- **Equalizer colour theme in the menu bar popover (v1.1.5):** the Audio equalizer row in the
  popover now shows the same colour theme controls while the equalizer is on — **Coloured** /
  **Single colour** glass tabs (mini) and, for a single colour, 7 palette swatches built from the
  same `LightingPalette.hexColors` shared with the keyboard/preview plus a ColorPicker; the block
  is hidden when the equalizer is off. With the equalizer on, the popover puts the quick lighting
  controls (and colour theme) above the “Currently on the keyboard” panel so they are visible
  without scrolling; with it off the order is unchanged. The popover size stays 320×424, the
  middle block is a `ScrollView` with a visible indicator (`showsIndicators: true` /
  `.scrollIndicators(.visible)`), and swatches get a thin `primary` outline so the white swatch is
  visible on light panels. `AppDelegate`: `popoverShouldClose(_:)` returns `false` only when the
  click (`NSEvent.mouseLocation`) is inside a visible `NSColorPanel`; clicks elsewhere and
  programmatic close still dismiss the popover. `hidePopover()` and the close branch of
  `togglePopover()` use `popover.close()`. An observer of `NSWindow.didBecomeKeyNotification` for
  `NSColorPanel.shared` sets `popoverOwnsColorPanel` only while the popover is shown, and
  `popoverDidClose` hides the panel (`orderOut`) and clears the flag only in that case, so a
  Color panel opened from the main window is not touched.
  Verified: `swift test` — **108 tests in 16 suites**; `scripts/build-app.sh` and
  `codesign --verify --deep --strict "dist/DrunkDeer Control.app"` pass; dark-theme popover
  screenshots without scrolling — ru “Single colour” (`FF8800`) and en “Coloured” (tabs, swatches
  and ColorPicker visible immediately, “Currently on the keyboard” below and reachable by scroll),
  en equalizer-off view unchanged. ColorPicker checks: before the first AppDelegate fix a click in
  the Color panel closed the popover but the colour still applied; the main scenario was checked
  interactively on the earlier AppDelegate revision — the “Colors” panel opens, the popover stays
  open, clicking the wheel changes `equalizerSolidColorHex` (`FF8800 → 00F351`), swatch/colour
  update, and the state is saved; re-opening the popover after that was not confirmed (the AX
  click did not open it). The close edge cases of the final AppDelegate (click outside while the
  panel is visible, forced close from “Open app”/status item, panel opened from the main window,
  panel ownership via `didBecomeKeyNotification`) are verified by build and code review only, not
  interactively. The light popover was not
  captured: `--light` only sets the window appearance and the popover stays dark while the system
  is in dark mode even with `state.json` `theme: "light"` (`NSApp.appearance = .aqua`), so the
  light popover remains unverified. The keyboard-detection bypass was used only temporarily for
  the checks and reverted; `state.json` restored.

- **Equalizer colour theme (v1.1.4):** the Audio equalizer card now offers a colour theme switcher
  — **Coloured** (the previous green→red vertical gradient, default) or **Single colour** (all lit
  keys in one chosen colour: 7 palette swatches plus a ColorPicker; the fractional top key is
  still gamma-dimmed). The setting (`equalizerColorTheme`, `equalizerSolidColorHex`) is stored in
  `state.json`, opens with a saved solid colour, and is applied at once to the preview and — via
  incremental packets — to the keyboard. Verified: `swift test` — **108 tests in 16 suites**;
  `scripts/build-app.sh` and `codesign --verify --deep --strict "dist/DrunkDeer Control.app"`
  pass; screenshots of the Lighting tab with the equalizer on and the “Single colour” theme
  (dark/light, ru/en) show the colour controls fit and the preview is painted in the chosen
  colour. The keyboard-detection bypass was used only temporarily for the screenshots and reverted.

- **Focus ring removed from glass tabs (v1.1.3):** the first `DeerGlassTabs` button received a
  blue system focus ring when the window opened; the tab buttons now use `.focusEffectDisabled()`,
  keeping the amber lens, hover/press feedback and `.disabled` behavior intact. Verified:
  `swift test` — **102 tests in 16 suites**; `scripts/build-app.sh` and
  `codesign --verify --deep --strict "dist/DrunkDeer Control.app"` pass; sidebar screenshot in the
  dark theme shows no blue outline around the tabs.

### Verification log (2026-12-28)

- **Liquid Glass UI redesign (v1.1.2):** the interface follows the rules of
  [`bilalgursen/liquid-glass`](https://github.com/bilalgursen/liquid-glass): plain panels for content
  and cards, glass only on controls (buttons, tabs, menus, sliders, toggles) and toasts/dialogs,
  control heights 32/40/48 from `controlSize`, glass button groups, a travelling lens in tabs, a
  glass menu button, spring animations respecting `accessibilityReduceMotion`, and a plain
  `PillLabel`. Verified: `swift test` — **102 tests in 16 suites**;
  `scripts/build-app.sh` and `codesign --verify --deep --strict "dist/DrunkDeer Control.app"` pass;
  screenshots of all tabs and the popover in dark and light themes (visual check). The
  keyboard-detection bypass was used only temporarily for the screenshots and reverted.

### Verification log (2026-12-26)

- **Microphone source and device picker (v1.1.1):** the first microphone implementation used
  `AVAudioEngine.inputNode.installTap(bufferSize: 1024)`, but on the test Mac (fifine USB
  microphone / MacBook Air Microphone) it delivered **4410-frame buffers at 44.1 kHz (~100 ms per
  callback)**, which made voice/sound reactions visibly lag. It was replaced with Audio Queue
  (`AudioQueueNewInput` + `kAudioQueueProperty_CurrentDevice`, 512-frame buffers, float PCM),
  whose callbacks arrive every ~21 ms. Verified on the MacBook Air Microphone: nonzero equalizer
  levels while speech/TTS was playing, live microphone source selection in the card, and a
  specific Core Audio device (UID) selected and persisted across restarts. `swift test`:
  **102 tests in 16 suites**.

- **Equalizer flash fix (v1.1.0, 2026-12-23):** the flash was not caused by packet idle time
  (without packets the keyboard stays in custom lighting for minutes). A synthetic HID replay and
  the iPhone Continuity Camera (30 fps, 1920×1080) showed that the A75 firmware briefly falls
  back to its stored effect when a full 13-entry colour packet is followed a few milliseconds
  later by a small packet — exactly what frames with 14+ changed keys sent. Incremental
  custom-lighting packets now carry at most 12 keys (12+1 … 12+12 tested clean; 13+1/2/5
  flashed), keeping the fast ACK-paced frame cadence. Verified on the clean build with the
  equalizer running: 120 s + 120 s recordings, **0 flash frames** (before: 49–76 per 120 s).
  `swift test`: **101 tests in 16 suites**.

- **Equalizer flash fix (v1.0.23):** a 120 fps slow-motion recording showed the whole keyboard
  turning a solid red/orange/yellow for 8–33 ms about once a second — the keyboard briefly
  displaying its previously saved “Spectrum” preset over the host-driven custom-lighting frames.
  The app now sends `Packets.customLightingModeSelect(brightness:)`
  (`AE 01 00 00 13 00 <brightness> 00`) before the 7 colour packets of every full custom-lighting
  frame, and the keyboard frames are paced by a dedicated 28 ms timer instead of the 16 ms display
  ticks. Verified with the built-in camera watching the keyboard: before the fix the slow-motion
  recording showed 13 flashes in 6.5 s; after the fix 0 red flashes in six captures totalling
  about 2.9 minutes (25 + 45 + 20 + 20 + 30 + 35 s, ~2300 frames) with the equalizer visibly
  running, and the fix survived an app restart. `swift test`: **100 tests in 16 suites**.

- `swift test`: **99 tests in 16 suites**, all passing (added `EqualizerDisplaySmoother` tests:
  monotonic approach without overshoot, time-based (not tick-based) smoothing, invalid ticks
  ignored, target clamping; updated fractional-top-key tests for gamma correction and the removed
  2 % dead zone).
- Smoother equalizer on a connected A75 (Mac mode, 0.039): with synthetic 30 Hz levels the display
  loop first sent frames at ~57 fps (median gap 17 ms, p90 29 ms), ~12–14 changed keys per frame,
  1–2 packets per frame (~1.27 on average) — all acknowledged, but the keyboard visibly flickered
  on keys that were not in the packets (the always-lit bottom row). Keyboard frames are therefore
  capped at ~30 ms spacing (~31 Hz, one frame per two display ticks) while the preview follows the
  full ~60 Hz interpolation; the smoother (τ = 45 ms) still evens out the steps between frames and
  the top key is gamma-corrected.

### Verification log (2026-12-20)

- `swift test`: **74 tests in 13 suites**, all passing (including the live-tracking scale
  Legacy 33 / OldHighPrec 200, lighting palette UI 0…6 → wire 1…7, hidden presets, “Knob
  brightness”, scan threshold `KeyTracking.filteredPercent`, menu bar icon catalogue,
  `PersistedState` normalization for new settings, legacy decoding with defaults, and
  `BootloaderProtocolTests`: getv/ACK/erase/write/final, stubs from the official DLL, XOR tag,
  chip-id, and incompatible-image protection).
- `ddctl firmware-check` (online): `drunkdeer-antler.com` → `/drunk/index.html` →
  `DrunkdeerUpdaterV2.3.4.7z` → compatible image `A75_ANSI_MAC 0.033 (0x0021)`, sibling
  `A75_ANSI_WIN 0.039 (0x0027)`; installed version matches, no update offered.
- `ddctl live-selftest` on a connected A75 (`05AC:024F`, 0.033): `SELFTEST PASS` — every sequence
  received an ACK, RT reads back as 1/0, state restored.
- `ddctl tracking --seconds 1.5`: `chunks=150 cycles=50 max_raw=0 active_slots=[]` — the `0xB7`
  stream runs and re-arms (~33 cycles/s); checking non-zero values requires physical key presses.
- Applying a keymap with custom Fn2-layer assignments through the UI succeeded (all 42 packets and
  authority packets ACKed, status “Keymap saved”).
- **Keymap save fix (v1.0.16):** after “Apply” on the Keys tab the keyboard sometimes received a
  shifted table (Q→P, V→↑, Tab/Esc stopped working; Tab acted as Fn2+Tab). The cause was extra
  `0xAA 0x00 0x01` packets and `0xA7/0xA8` authority pairs sent for plain remaps even though the
  official web driver sends only the 42 remap packets, plus `PreQuiesce` (`0xB5`) right before
  them. Without active RDT/Last Win only the 42 packets are sent now (verified on A75: after
  applying, Esc→Esc, Q→Q, Tab→Tab, RightAlt→PrintScreen per saved remaps). After flashing, the
  “settings were not written automatically” banner no longer disappears on lighting pushes.
- Visual checks via open-computer-use and screenshots: Rapid Trigger with live badge and
  multi-select (⌥ + click: 2 keys selected, sliders affect both), Base / Fn / Fn2 layer switcher,
  popover with lighting and colour palette, dark and light themes, reconnecting, closing/opening
  the window, Dock icon. The “Hidden” section was checked: hiding presets with the eye icon,
  counter, expanding, restoring with the eye button. **Knob brightness** was verified on the
  keyboard by the user: with Fn held the knob changes monitor brightness and not volume; without Fn
  volume works as before. Checked: the “Scan threshold” slider (10 % default) in Rapid Trigger; the
  Settings tab with launch at login, auto-check, Dock/menu bar toggles, and icon choice (icon choice
  persists in state.json); the **Windows** mode badge next to the connection. Fixed the bottom
  status line overlapping content: removed the outer `GlassEffectContainer` around the window (its
  glass layers ignored `ScrollView` clipping), added `.clipped()` to the `ScrollView`; verified at
  the minimum window size 860×620.
- Screenshots in `docs/screenshots/`: `trigger-dark.png` (with “Scan threshold”),
  `lighting-dark.png`, `lighting-hidden.png`, `remap-dark.png` (with the “Knob brightness” card),
  `firmware-dark.png`, `settings-dark.png`, `trigger-light.png`, `status-popover.png`.

## Versioning

- Every new feature bumps the **patch version**: `1.0.0 → 1.0.1 → 1.0.2 → …`.
- Minor/major (`1.1`, `2.0`) only on the user’s explicit request.
- The version lives in `Resources/Info.plist` (`CFBundleShortVersionString`, `CFBundleVersion`) and
  is shown in the sidebar from the bundle. Current version — **1.1.6** (scan threshold — 1.0.1,
  app settings — 1.0.2, firmware path — 1.0.3, working in-app reflash, Mac/Windows mode hint and
  “Reflash” button — 1.0.4; official web-driver features: RDT/Last Win, key presets and reset,
  “Custom lighting”, profiles, mode badge click hint and help — 1.0.5; Русский/English language
  and Auto/Light/Dark theme — 1.0.6; monochrome app icon in the menu bar (filled/outline) — 1.0.7;
  lighting sync and packet ACK fixes — 1.0.8; volume & brightness indicator on the keyboard —
  1.0.9; incremental indicator packets without blinking — 1.0.10; analog press lighting — 1.0.11;
  music equalizer — 1.0.12; in-app equalizer preview — 1.0.13; collapsible preview available with
  the equalizer off — 1.0.14; live preview with the equalizer off and animated demo — 1.0.15;
  keymap save and post-flash banner fix — 1.0.16; AutoDeploy release publishing — 1.0.17;
  live-tracking fix during lighting updates (Fn + knob) — 1.0.18; add-ons disabled while the
  equalizer is on — 1.0.19; app renamed to DrunkDeer Control and settings migration — 1.0.20;
  smoother equalizer animation (60 Hz display interpolation, gamma-corrected top key) — 1.0.21;
  “Music equalizer” switch in the menu bar popover — 1.0.22; custom-lighting mode-select packet and
  steady 28 ms keyboard timer fixing the periodic orange/red flash over the equalizer — 1.0.23;
  equalizer keep-alive packet when the bars are steady (no fallback to the stored preset) — 1.0.24;
  incremental custom-lighting packets carry at most 12 keys (no 13-entry + small packet bursts),
  eliminating the orange/red flash — 1.1.0; audio equalizer with system-audio and
  selectable-microphone sources, low-latency Audio Queue capture and a microphone device picker —
  1.1.1; Liquid Glass UI redesign (plain panels, glass only on controls, 32/40/48 control heights,
  glass button groups, travelling tab lens, glass menu button, spring animations, plain
  PillLabel) — 1.1.2; system blue focus ring removed from the glass tabs (`focusEffectDisabled`)
  — 1.1.3; equalizer colour theme — Coloured gradient or a single colour (7 palette swatches +
  ColorPicker) saved in `state.json` and shared by the preview and the keyboard — 1.1.4;
  equalizer colour theme controls in the menu bar popover while the equalizer is on — 1.1.5;
  lighting auto-recovery after a transient HID denial (Secure Event Input,
  `kIOReturnNotPermitted`) with a quiet once-a-second baseline retry and a 150 ms → 1 s
  backoff live-tracking retry — 1.1.6).
  The rules are also recorded in [`AGENTS.md`](AGENTS.md).

## UI and sources

- **Visual language:** macOS 27 / Liquid Glass following the
  [`bilalgursen/liquid-glass`](https://github.com/bilalgursen/liquid-glass) design system — plain
  panels for content and cards, glass only on controls (`glassEffect` buttons, tabs, menus, sliders,
  toggles) and toasts/dialogs, control heights 32/40/48 from `controlSize`, glass button groups,
  travelling lens in tabs, glass menu button, spring animations respecting
  `accessibilityReduceMotion`, plain `PillLabel`, floating sidebar with vertical tabs, transparent
  titlebar. `GlassEffectContainer` is intentionally not wrapped around the window/scroll content
  (it previously broke clipping inside `ScrollView`).
- **UI guide:** recommendations from [`nextlevelbuilder/ui-ux-pro-max-skill`](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill) —
  system SF Symbols without emoji, contrast in dark and light themes, explicit disabled/selected
  states, labels and `accessibilityLabel` for icon and colour buttons, respecting
  `accessibilityReduceMotion` for the popover, 8/16/24 spacing rhythm. Skill-generated
  recommendations (FAQ pattern, green accent) were not applied — the amber brand accent was kept.
- **Protocol and layout:** official DrunkDeer website (`drunkdeer-antler.com`, Keyboard 1.0 driver
  `/drunk/index.html` and its JS bundle, tables `ddeerA75KeyProfile` / `ddeerA75Colour`);
  [`3-141593/A75-Control-Lab`](https://github.com/3-141593/A75-Control-Lab) (MIT) — original A75
  live-tracking research (sensor scale, 0.2 mm dead zone, wire palette 1…7), map baseline
  comparison, and Fn2 shortcut protection; [`svumo/DrunkDeer-Control`](https://github.com/svumo/DrunkDeer-Control)
  (MIT) — verified `0xB5/0xB6/0xA0/0xA7/0xA8/0xAE` sequences, A75 layout, HID map;
  [`mojobojo/drunkdeer-daemon`](https://github.com/mojobojo/drunkdeer-daemon),
  [`2xxn/cli-drunkdeer`](https://github.com/2xxn/cli-drunkdeer),
  [`l2-/DrunkDeerDriver`](https://github.com/l2-/DrunkDeerDriver) — additional references.
- **Official updater:** `DrunkdeerUpdaterV2.3.4.7z` — the link returned by the current
  `/drunk/index.html` bundle on `drunkdeer-antler.com`; the archive is downloaded from the official
  CDN during the check, and firmware binaries are not included in the repository.
- Details: [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md),
  [`docs/superpowers/specs/`](docs/superpowers/specs/), [`docs/superpowers/plans/`](docs/superpowers/plans/).

## License

Project code is licensed under [MIT](LICENSE). Third-party materials and trademarks are described
in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md). This project is unofficial and not affiliated
with DrunkDeer.
