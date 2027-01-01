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

See the [asset guide](assets/README.md) for the SVG artwork, 3D models, font and data.
Follow [Linux setup](docs/setup.md) and place an authorized `mappy.zip` at the repository root.
The build uses the NAMCO logo and 21 WAV files in `assets/local/game/`.

```sh
bash tools/defold/setup-defold.sh
./rebuild-assets.sh
```

[`rebuild-assets.sh`](rebuild-assets.sh) installs the locked Node dependencies when
needed, checks the 22 local media files and extracts them from `mappy.zip` if
missing or corrupt. It generates the atlas, character models and other Defold
resources in `defold/generated/`. Once the local media are valid, rerun it
without the ZIP. Use `./rebuild-assets.sh --force-rip` to read the ZIP again.

On Linux x86-64, the first rip downloads MAME 0.289 and its runtime libraries
from Debian (~120 MB), verifies the pinned
SHA-256 hashes, and caches them under `build/mame-bin/`. If `dpkg-deb` is not
installed, Python extracts the packages using `tarfile.data_filter` and `lzma`.
To use a local MAME 0.289 binary offline, run
`MAME_BIN=/path/to/mame ./rebuild-assets.sh`.

หากเคยเตรียมไฟล์ไว้ก่อน D082 ให้รัน `npm ci` แล้วใช้ `make migrate-assets` เพื่อย้ายไฟล์เดิม จากนั้นตรวจด้วย `make check-assets` ดู[ตำแหน่งไฟล์และวิธีแก้ภาพ](assets/README.md)

## วิธีเล่น

ใส่ชื่อ 3 ตัวอักษรครั้งแรก แล้วเลือกด่านจากแผนที่ ผ่านด่านแล้วด่านถัดไปเปิด ครบ 16 ด่านคือจบเกม และย้อนเล่นด่านที่เปิดแล้วได้ทุกด่าน

- ทุกด่านเริ่มที่ 0 คะแนนและชีวิตเต็ม แต่ละด่านจำคะแนนสูงสุดของตัวเอง
- ตัวเลขใต้ชื่อคือคะแนนสูงสุดของทุกด่านรวมกัน ROUND SCORE คือคะแนนที่กำลังทำในด่าน หรือสถิติของด่านที่ยืนอยู่บนแผนที่
- คะแนนสูงสุดของทุกด่านรวมกันถึง 20,000 / 50,000 / 100,000 แล้วเริ่มด้วยชีวิตสำรอง 3 / 4 / 5
- โบนัส PERFECT ครั้งแรกของแต่ละด่านโบนัสได้ทักษะติดตัว 1 อย่าง ทำงานเองแล้วพัก 10 วินาที อย่างแรกคือระเบิดพลัง ช่วยตอนโดนแมวประกบ อย่างที่สองคืออะดรีนาลีน วิ่งหนีลงปล่องเองเมื่อแมวจับได้จากด้านหลัง อย่างที่สามคือดอกโคลเวอร์ ทำให้แมวที่ออกจากปล่องตามมาติดๆ หันกลับไป ดู [แผน](docs/skills-plan.md)
- เมนูในด่านมี MAP กลับแผนที่ เมนูบนแผนที่มี RESET ล้างข้อมูลทั้งหมด

กติกาเต็มอยู่ใน[แผนหน้าแผนที่](docs/world-map-plan.md)

## Defold บน Linux

พัฒนาและทดสอบเกมใน [defold/](defold/README.md) บนสาขา `development` แล้วค่อย merge งานที่ผ่านการตรวจไปยัง `main` เมื่อติดตั้งเครื่องมือและเตรียมภาพกับเสียงตาม[คู่มือ](docs/setup.md) แล้ว ให้รัน [rebuild.sh](rebuild.sh) จากรากโปรเจกต์

```bash
./rebuild.sh            # เลือกจากเมนู
./rebuild.sh android    # APK สำหรับ ARM64
./rebuild.sh linux      # Linux x86-64
./rebuild.sh web        # เว็บไฟล์เดียว
./rebuild.sh all        # ทั้งสามแพลตฟอร์ม
```

แต่ละคำสั่งสร้าง Release และแสดงพาธไฟล์เมื่อเสร็จ ทุกรุ่นวาดเกมที่ 4× (896×1152) โดยอัตโนมัติ ดู[ตำแหน่งไฟล์และการเซ็น APK](docs/setup.md#rebuild)

เมื่อต้องการรัน `make test-defold` ให้เตรียม[ภาพอ้างอิง](docs/setup.md#reference-images) เพิ่มด้วย `make rip-reference-assets` ตรวจซ้ำด้วย `make check-reference-assets` ได้โดยไม่ต้องใช้ ZIP หรือ MAME สำหรับ Act Lab และหน้าเทียบภาพที่ไม่เปิดเกม ใช้เฉพาะชุดอ้างอิงได้เลย

- [การติดตั้งและบิลด์](docs/setup.md)
- [เป้าหมายและลำดับงาน](docs/roadmap.md)
- [แผน D086–D092 เดโมแมพปี้เล่นเองในแมนชั่น](docs/defold-demo-ai.md)
- [การทดสอบและบันทึกการเปลี่ยนพฤติกรรม](docs/defold-divergences.md)
- [แผนหน้าแผนที่ 16 ด่านและระบบบันทึก](docs/world-map-plan.md)
- [คลังความรู้](knowledge/README.md)
- [แมนชั่น ของสะสม ป้ายคะแนน ไอคอนแถบสถานะ และป้าย GAME OVER กับ HURRY แบบ SVG](tools/house-svg/README.md)
- [ลูกโป่ง ระฆัง ป้ายคะแนน และคลื่น Power Door ใน Defold](tools/msvg/README.md)
- [เว็บทดสอบท่าตัวละคร Mappy Act Lab](tools/acts/README.md)
- [กติกาการทำงาน](AGENTS.md) และ [บันทึกส่งต่องาน](handoff.md)
