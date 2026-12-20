# Third-Party Notices

DrunkDeer Control is an independent, unofficial local tool. It is not affiliated with DrunkDeer.

## Protocol reference — svumo/DrunkDeer-Control (MIT)

Protocol sequences, the A75 ANSI layout table, HID usage defaults, lighting catalog ordering and
firmware archive layout were derived with reference to
[svumo/DrunkDeer-Control](https://github.com/svumo/DrunkDeer-Control), licensed under the MIT License:

```
MIT License

Copyright (c) 2026 svumo

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Firmware bootloader protocol reference — fedes1to/drunkdeer-a75-linux

The RYMicro bootloader flow of the official Windows updater (`A5 01` enter bootloader →
`352D:1101` → `getv` → `0x31/0x32/0x33`, checksum of `data[0x20:]`, chip-id guard and ARM stub
selection) was implemented from the protocol documentation of
[fedes1to/drunkdeer-a75-linux](https://git.fedesito.me/fedes1to/drunkdeer-a75-linux)
(`docs/PROTOCOL.md`, GPL-3.0-or-later) and cross-checked against the official Windows updater
archive. No source code from that project is included; the Swift implementation is independent.
The ARM flash stub bytes embedded in `BootloaderProtocol.swift` are the unchanged vendor data
blocks from the official `UsbHid_v1.2.7.dll` (file offsets 0x1a9850 / 0x1a99f0) of
`DrunkdeerUpdaterV2.3.4`.

## Official DrunkDeer artifacts

- DrunkDeer web driver at `https://drunkdeer-antler.com/` (Keyboard 2.0) and its official Keyboard
  1.0 driver at `https://drunkdeer-antler.com/drunk/index.html` with bundle
  `drunk/js/index.QC8Mvgui.js`: packet builders, model identification, the A75 factory remap tables
  (`ddeerA75KeyProfile`: Default / Fn / Fn2 layers, Fn2 lighting shortcuts), modifier-mask entry
  encoding, user-facing lighting order/translations, the `0xF9` updater flow and the current
  updater archive URL were matched against the publicly served site.
- DrunkDeer firmware updater archive: resolved at runtime from the official `drunkdeer-antler.com`
  driver bundle (currently `DrunkdeerUpdaterV2.3.4.7z` on Shopify CDN) and downloaded fresh for each
  firmware check. Local firmware archives are not used and firmware binaries are not redistributed
  in this repository.

## UI guidance

- Visual and interaction guidance was informed by
  [`nextlevelbuilder/ui-ux-pro-max-skill`](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill)
  (search tool outputs used as recommendations). No source code from that project is bundled.

## Other community references

- [3-141593/A75-Control-Lab](https://github.com/3-141593/A75-Control-Lab) (MIT): original-A75 live
  key-tracking research (0–255 sensor byte range and 20-count display dead-band), captured remap
  baseline cross-check and the protected Fn2 recovery shortcuts (Esc / W / M). No code or assets
  were copied.
- [mojobojo/drunkdeer-daemon](https://github.com/mojobojo/drunkdeer-daemon)
- [2xxn/cli-drunkdeer](https://github.com/2xxn/cli-drunkdeer)
- [l2-/DrunkDeerDriver](https://github.com/l2-/DrunkDeerDriver)

Only protocol understanding was cross-checked against these projects; no code was copied.
