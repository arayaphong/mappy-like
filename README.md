# Mappy — Defold

## Purpose

This educational project studies how digital logic circuits worked in older
computers and arcade boards. The Namco board provides a concrete example of
how two processors, shared RAM, interrupt lines, video circuits, input chips,
and a wavetable sound chip work together. The project is intended for education
and is not intended to infringe copyright.

This repository contains the project's own source code and build scripts. Game
ROMs, generated files, and executables are kept out of Git. The build
requires a local copy of the original game archive that you have permission to
use. It does not download game data.

### First build after checkout

Git includes [Mappy Arcade](assets/fonts/mappy.ttf) and the TSV
files in `assets/`. The local game inputs are `assets/ui/namco_logo.png`
and 21 WAV files in `assets/audio/`. Follow [Linux setup](docs/setup.md) for the dependencies
including Node.js and npm for SVG rendering and GLB generation, and provide your own authorized `mappy.zip` in the repository root.

```sh
npm ci --prefix tools/house-svg
npm ci --prefix tools/meowky-3d
make rip-assets
make check-assets
```

On Linux x86-64, install `dpkg-deb` (package `dpkg`). The first rip downloads
MAME 0.289 and its runtime libraries from Debian (~120 MB), verifies the pinned
SHA-256 hashes, and caches them under `build/mame-bin/`. To use a local binary
offline, run `MAME_BIN=/path/to/mame make rip-assets` with MAME 0.289.

Run these commands from the repository root. The last check is optional.
Defold verifies the required files before building.
Repeat `make rip-assets` if local media are missing or their checksums change.
The preparation step leaves the tracked font and data untouched.

## Defold บน Linux

ใช้สาขา `main` พัฒนาและทดสอบเกมใน [defold/](defold/README.md) เท่านั้น เมื่อติดตั้งแพ็กเกจและเตรียมภาพกับเสียงแล้ว ให้รันจากรากโปรเจกต์

```bash
bash tools/defold/setup-defold.sh
make defold
tools/defold/bundle.sh wasm-web
```

เมื่อต้องการรัน `make test-defold` ให้เตรียม[ภาพอ้างอิง](docs/setup.md#reference-images) เพิ่มด้วย `make rip-reference-assets` ตรวจซ้ำด้วย `make check-reference-assets` ได้โดยไม่ต้องใช้ ZIP หรือ MAME สำหรับ Act Lab และหน้าเทียบภาพที่ไม่เปิดเกม ใช้เฉพาะชุดอ้างอิงได้เลย

เปิด `build/defold-bundle/wasm-web/mappy.html` เพื่อเล่นบนเว็บ หรือใช้ `tools/defold/bundle.sh arm64-android` สำหรับ Android

- [การติดตั้งและบิลด์](docs/setup.md)
- [เป้าหมายและลำดับงาน](docs/roadmap.md)
- [การทดสอบและบันทึกการเปลี่ยนพฤติกรรม](docs/defold-divergences.md)
- [คลังความรู้](knowledge/README.md)
- [คฤหาสน์ ของสะสม ป้ายคะแนน ไอคอนแถบสถานะ และป้าย GAME OVER กับ HURRY แบบ SVG](tools/house-svg/README.md)
- [ลูกโป่ง ระฆัง ป้ายคะแนน และคลื่น Power Door ใน Defold](tools/msvg/README.md)
- [เว็บทดสอบท่าตัวละคร Mappy Act Lab](tools/acts/README.md)
- [กติกาการทำงาน](AGENTS.md) และ [บันทึกส่งต่องาน](handoff.md)
