# Setup บน Linux จากเครื่องเปล่า

ขั้นตอนนี้พาจากการ clone repository บนเครื่อง Linux ที่ยังไม่มีอะไร ไปจนเครื่องมือทุกตัวใช้งานได้และชุดทดสอบผ่าน ทดสอบบน Ubuntu 24.04 x86-64 (เครื่อง 4 CPU, RAM 15 GB) และ CachyOS x86-64 (Arch-based, Python 3.14) เมื่อ 2026-12-01 บน CachyOS ตรวจ dependency, build MAME, ตรวจ ROM, สร้าง master และรันชุดทดสอบครบ แต่เครื่องมีแพ็กเกจบางส่วนอยู่แล้ว ไม่ใช่เครื่องเปล่า ส่วน Arch Linux โดยตรงยังไม่ได้ทดสอบ ระบบ Linux อื่นใช้ได้ถ้ามีแพ็กเกจเทียบเท่า

ถ้าเครื่องทำตามนี้แล้วผลไม่ตรงกับที่เขียนไว้ ให้จดลงบันทึก handoff ([AGENTS.md](../AGENTS.md))

## สิ่งที่ต้องมี

| รายการ | รายละเอียด |
| --- | --- |
| ระบบ | Linux x86-64 รันแบบไม่มีจอได้ทั้งหมด ไม่ต้องใช้ X หรือ Wayland |
| ดิสก์ | ว่างอย่างน้อย 3 GB: clone ของ MAME 212 MB, worktree กับ build ของ MAME 1.6 GB, ภาพของ master ราว 16 MB |
| หน่วยความจำ | 4 GB ขึ้นไป ตอน build MAME ด้วยหลาย job ใช้มากที่สุด ถ้าหน่วยความจำไม่พอ ให้ลดจำนวน job |
| เครือข่าย | ใช้ครั้งแรกเท่านั้น เพื่อดาวน์โหลดแพ็กเกจจาก Debian และ clone repository จาก GitHub |
| เวลา | เฉพาะชุดทดสอบ master จากซอร์ส ราว 15–20 นาทีบนเครื่อง 4 CPU ส่วนใหญ่เป็นการ build MAME |
| สาขา `defold` | Java 25, Defold 1.14.2 และ `luajit` 2.1 ติดตั้งครบด้วย `bash tools/defold/setup-defold.sh` (หัวข้อ 1 และ 8) ทั้งหมดนี้ใช้เฉพาะงานพอร์ต Defold |
| ไฟล์เกม | `mappy.zip` ของ Mappy (US) ชุด 11 ไฟล์ ซึ่งคุณมีสิทธิ์ใช้ ไม่อยู่ใน Git และโปรเจกต์ไม่ดาวน์โหลดให้ |

## 1. ติดตั้งแพ็กเกจ

เลือกคำสั่งตาม distribution:

### Ubuntu และ Debian-based

```bash
sudo apt-get update
sudo apt-get install -y git build-essential pkg-config python3 python3-pil python3-yaml unzip \
    libsdl2-dev libsdl2-ttf-dev libasound2-dev libxinerama-dev libxi-dev libxrandr-dev \
    libgl-dev libfontconfig-dev
```

- กลุ่ม `lib...-dev` เป็นสิ่งที่ MAME ต้องใช้ตอน build (`mame0289` ใช้ SDL2)
- `python3-pil` (Pillow) และ `python3-yaml` (PyYAML) ใช้ในเครื่องมือและชุดทดสอบ
- ถ้าใช้ virtualenv แทนแพ็กเกจของระบบ ให้ติดตั้ง `pip install Pillow PyYAML`

### Arch Linux

```bash
sudo pacman -S --needed git base-devel pkgconf python python-pillow python-yaml unzip \
    sdl2 sdl2_ttf alsa-lib libxinerama libxi libxrandr mesa libglvnd fontconfig
```

`base-devel` มี `make` และ C++ compiler, `pkgconf` ให้คำสั่ง `pkg-config`, ส่วน `python-pillow` และ `python-yaml` คือ Pillow และ PyYAML สำหรับเครื่องมือและชุดทดสอบ

บน CachyOS ซึ่งใช้ทดสอบคู่มือนี้ แพ็กเกจ SDL2 ชื่อ `sdl2-compat` (ทำหน้าที่แทน `sdl2`) ใช้คำสั่งนี้แทน:

```bash
sudo pacman -S --needed git base-devel pkgconf python python-pillow python-yaml unzip \
    sdl2-compat sdl2_ttf alsa-lib libxinerama libxi libxrandr mesa libglvnd fontconfig
```

### แพ็กเกจเพิ่มสำหรับสาขา `defold`

งานบนสาขา `defold` ต้องมี Java 25, Defold 1.14.2 และ `luajit` 2.1 (`luajit` ใช้รันลอจิก Lua ของโปรเจกต์ `defold/` โดยไม่ต้อง build ด้วย `MAPPY_DEFOLD_LUAJIT=1` ดูหัวข้อ 8) เครื่องหรือ container ใหม่ไม่มีมาให้ ติดตั้งครบด้วยคำสั่งเดียว:

```bash
bash tools/defold/setup-defold.sh   # ติดตั้ง Defold และติดตั้ง Java 25 + luajit เมื่อจำเป็น
luajit -v                           # ต้องขึ้นต้นด้วย LuaJIT 2.1
```

สคริปต์หลักรองรับ apt (Ubuntu และ Debian-based), dnf, pacman, zypper และ apk โดยรันคำสั่งแพ็กเกจด้วย `sudo` หรือ `doas` เฉพาะเมื่อจำเป็น ไม่ต้องรันสคริปต์เองด้วย `sudo` ค่าเริ่มต้นเก็บ toolchain ใต้ `${XDG_DATA_HOME:-$HOME/.local/share}/defold` ดังนั้นผู้ใช้ปกติเขียนได้ ถ้าเครื่องมี `/opt/defold` รุ่นเดิมอยู่แล้วจะใช้ที่เดิมเพื่อไม่ต้องดาวน์โหลดซ้ำ และตั้ง `DEFOLD_DIR` ได้เมื่อต้องการพาธอื่น

ถ้าจะติดตั้ง `luajit` เอง: `sudo apt-get install -y luajit` (Ubuntu และ Debian-based) หรือ `sudo pacman -S --needed luajit` (Arch Linux) บนเครื่องที่ทดสอบ (Ubuntu 24.04) ได้ LuaJIT 2.1.1703358377 ส่วน Arch ยังไม่ได้ทดสอบ

### ตรวจ dependency

```bash
pkg-config --modversion sdl2 SDL2_ttf alsa xinerama xi xrandr gl fontconfig   # ต้องได้ 8 บรรทัด ไม่มี error
python3 --version                                                              # 3.10 ขึ้นไป (ทดสอบกับ 3.13 บน Ubuntu และ 3.14 บน CachyOS)
python3 -c "import PIL, yaml; print(PIL.__version__, yaml.__version__)"
```

บนเครื่องที่ทดสอบได้ SDL2 2.30.0, SDL2_ttf 2.22.0, alsa 1.2.11, xinerama 1.1.4, xi 1.8.1, xrandr 1.5.2, gl 1.2, fontconfig 2.15.0, g++ 13.3, GNU Make 4.3, Pillow 13.0 และ PyYAML 6.0

บน CachyOS ที่ตรวจ dependency ได้ SDL2 2.32.74 (`sdl2-compat`), SDL2_ttf 2.24.0, alsa 1.2.16, xinerama 1.1.6, xi 1.8.4, xrandr 1.5.5, gl 1.2, fontconfig 2.18.4, g++ 16.2.1, GNU Make 4.4.1, Pillow 13.0 และ PyYAML 6.0.4

## 2. Clone และเลือกสาขา

```bash
git clone https://github.com/arayaphong/mappy-like.git
cd mappy-like
git switch main
```

งานปัจจุบันอยู่บนสาขา `main` รวมทั้ง Defold และ `reimpl/` ส่วนงาน emulator เดิมเก็บไว้เป็นประวัติที่ tag `native-final` (`63227b4`, เดิมคือสาขา `native-cpp`) ไม่ต้องใช้

## 3. วางไฟล์เกม

วาง `mappy.zip` ไว้ที่ root ของ repository (ระดับเดียวกับ `Makefile`) ไฟล์นี้อยู่ใน `.gitignore` แล้ว

```bash
unzip -l mappy.zip   # ต้องเห็น 11 ไฟล์: mp1-3.3m mp1-5.5b mp1-6.4c mp1-7.5k mp1_2.1c mp1_4.1k mp1_5.3b mp1_6.3m mp1_7.3n mpx_1.1b mpx_3.1d
```

## 4. เตรียมภาพและเสียงก่อนบิลด์เกม

หลัง checkout ใหม่ Git จะมีฟอนต์และไฟล์ TSV ใน `assets/` เท่านั้น เมื่อวาง `mappy.zip` ตามข้อ 3 แล้ว รันที่ราก repository

```bash
make rip-assets
make check-assets
```

คำสั่งแรกเรียกเครื่องมือเดิมทั้งสองตัวในพื้นที่ชั่วคราว ตรวจผลกับ `tests/masters/assets.sha256` และ `tests/masters/sounds.sha256` แล้วนำเฉพาะภาพ PNG และเสียง WAV มาใช้ ฟอนต์และ TSV เดิมจะไม่ถูกเขียนทับ คำสั่งที่สองใช้ตรวจซ้ำได้โดยไม่ต้องเรียก MAME

ถ้าไฟล์ขาดหรือไม่ตรงกับรายการอ้างอิง ให้แก้ต้นเหตุแล้วเตรียม assets อีกครั้ง สคริปต์บิลด์จะหยุดก่อนสร้างผลลัพธ์ใหม่ ไม่ดาวน์โหลดข้อมูลเกมเอง สำหรับ Defold ไปข้อ 8 ต่อได้เลย ข้อ 5 เป็นการสร้างภาพอ้างอิงสำหรับทดสอบ

บน Linux x86-64 ต้องมี Python 3, Pillow, make และ `dpkg-deb` (แพ็กเกจ `dpkg`) ครั้งแรกจะดาวน์โหลด MAME 0.289 และไลบรารีจาก Debian ประมาณ 120 MB ตรวจ SHA-256 ทุกแพ็กเกจตาม `third_party/mame-linux-amd64.sha256` ก่อนแตกไฟล์ใน `build/mame-bin/` ใช้พื้นที่ประมาณ 540 MiB ไม่ติดตั้งลงระบบ ไม่ต้องใช้ sudo หรือคอมไพล์ MAME ครั้งต่อไปใช้แคชเดิมได้ หากลบแคชจะดาวน์โหลดใหม่เมื่อสั่ง rip อีกครั้ง

ถ้ามีไบนารี MAME 0.289 อยู่แล้ว หรือใช้เครื่องสถาปัตยกรรมอื่น ระบุพาธเองได้ด้วย `MAME_BIN=/path/to/mame make rip-assets` คำสั่งนี้ข้ามการดาวน์โหลด หากต้องการตรวจ ROM ด้วยไบนารีที่ดาวน์โหลดแล้ว ใช้ `build/mame-bin/*/mappy -verifyroms mappy -rompath .` เมื่อมีแคชรุ่นเดียว

สำหรับบิลด์เกม หยุดขั้นตอนเตรียม MAME ได้ที่นี่ ข้อ 4.1 ใช้กับเครื่องมือเทียบ master ตั้งแต่ข้อ 5 ที่อ้างถึง `third_party/mame/mappy` โดยตรง

## 4.1 เฉพาะงานอ้างอิงที่ต้องใช้ MAME จากซอร์ส

```bash
make -j"$(nproc)" mame
```

- ครั้งแรกจะ clone MAME แบบ `--depth 1` ไปที่ `third_party/mame.git` สร้าง worktree ที่ `third_party/mame` ตาม revision ใน `third_party/mame.revision` (`mame0289`) แล้ว build เฉพาะไดรเวอร์ `mappy`
- ทั้งสองโฟลเดอร์อยู่นอก Git
- คำสั่งสร้าง worktree ระบุ bare repository ด้วย `--git-dir` เพื่อให้ใช้ได้เมื่อ Git ตั้ง `safe.bareRepository=explicit`
- ถ้า worktree ไม่ได้อยู่ที่ commit ที่กำหนด คำสั่งจะหยุดพร้อมข้อความ `is not at mame0289 ...`
- ใช้เวลาราว 10 นาทีบนเครื่อง 4 CPU ได้ไฟล์ `third_party/mame/mappy` ขนาดราว 70 MB
- ถ้าหน่วยความจำไม่พอ ใช้ `make -j2 mame`

ตรวจผล:

```bash
T=$(mktemp -d); third_party/mame/mappy -verifyroms mappy -rompath . -homepath $T
```

ต้องจบด้วย `1 romsets found, 1 were OK.` ส่วนบรรทัด `58xx.bin ... NOT FOUND - NO GOOD DUMP KNOWN` เป็นเรื่องปกติ ชิปตัวนี้ไม่เคยมีใคร dump ได้ MAME จึงไม่ต้องใช้ไฟล์นี้

ทดสอบรันแบบไม่มีจอ:

```bash
T=$(mktemp -d)
MAPPY_FRAMES=7800 timeout -s KILL 300 third_party/mame/mappy mappy -rompath . \
    -video none -sound none -nothrottle -skip_gameinfo -noreadconfig \
    -homepath $T -cfg_directory $T/cfg -nvram_directory $T/nvram \
    -autoboot_script tools/mame/smoke.lua
```

ต้องได้ `smoke: 7800 frames, screen frame_number 7799, 288x224 pixels, time 128.699999999 s` และสถานะ 0 ในไม่กี่วินาที

## 5. สร้างภาพของ master

ใน Git มีแค่ digest ของ master ส่วนภาพทุกเฟรมต้องสร้างในเครื่อง:

```bash
python3 tools/master-record.py idle                      # ไม่ถึง 2 นาทีครั้งแรก ถ้ามีภาพอยู่แล้วราว 15 วินาที
python3 tools/master-record.py --scripted-play coin-start  # ไม่ถึง 1 นาที
```

ทั้งสองคำสั่งต้องจบด้วย `Matches .../tests/masters/<ชื่อ>.sha256` ภาพอยู่ที่ `build/master/idle/` และ `build/master/coin-start/`

**ห้ามใส่ `--update` ในขั้นนี้** ถ้าได้ `Differs from ...` (สถานะ 1) แปลว่า MAME หรือไฟล์เกมบนเครื่องนี้ให้ผลไม่ตรงกับที่บันทึกไว้ ให้ตรวจ revision ใน `third_party/mame.revision`, ผล `-verifyroms` และไฟล์ `mappy.zip` ก่อน การใช้ `--update` จะเขียนทับค่าอ้างอิงใน Git

## 6. รันชุดทดสอบ

| คำสั่ง | บรรทัดสุดท้ายที่ต้องได้ | เวลาโดยประมาณ |
| --- | --- | ---: |
| `python3 tests/check_scenarios.py` | `All scenario checks passed (without MAME).` | 10 วินาที |
| `python3 tests/check_master_av.py` | `All 19 cases reported as expected against the stored master.` | 35 วินาที |
| `python3 tests/check_mame_trace.py` | `Live MAME matches the stored master over frames 0-2152 (raster and PCM)` | 25 วินาที |
| `python3 tests/check_scenarios.py --with-mame` | `All scenario checks passed.` | 1 นาที |
| `python3 tests/check_trace_state.py` (ต้อง `make reimpl` ก่อน) | `All trace-state, record-input and fuzz-playtest harness checks passed.` | 5 วินาที |
| `python3 tests/check_state_catalog.py` | `State catalog schema checks passed (...)` | 1 วินาที |
| `python3 tests/check_rom_map.py` (ต้องมี `mappy.zip`) | `All rom-map checks passed (without MAME).` | 5 วินาที |
| `python3 tests/check_rom_map.py --with-mame` | `All rom-map checks passed (with MAME).` | 1 นาที |
| `python3 tests/check_write_scan.py` (ต้องมี `mappy.zip`) | `All write-scan checks passed (without MAME).` | 10 วินาที |
| `python3 tests/check_write_scan.py --with-mame` | `All write-scan checks passed (with MAME).` | 1 นาที (ครั้งแรกที่ยังไม่มี log ราว 3 นาที) |
| `python3 tests/check_coverage.py` | `All coverage checks passed (without MAME).` | 5 วินาที |
| `python3 tests/check_coverage.py --with-mame` (ต้องมี `mappy.zip`; ไม่รัน MAME ใช้ผลใน `tests/cases/coverage/`) | `All coverage checks passed (with MAME).` | 10 วินาที |

ทุกชุดต้องจบด้วยสถานะ 0 (`echo $?`) ผ่านครบแปลว่าเครื่องพร้อมทำงานต่อ

## 7. เครื่องมือที่ใช้บ่อย

| คำสั่ง | ทำอะไร |
| --- | --- |
| `python3 tools/pixel-diff.py --program PROGRAM [--master NAME]` | เทียบภาพของโปรแกรมที่ทดสอบกับ master ที่บันทึกไว้ทีละเฟรม `PROGRAM` ต้องรับ `--headless N --trace-av --input FILE` (ดู `docs/master.md`) |
| `python3 tools/master-record.py NAME` / `--scripted-play NAME` | สร้างหรือตรวจ master ของฉาก |
| `python3 tools/timeline-sheet.py NAME` | สร้างตารางและภาพ timeline จาก `tests/masters/NAME.timeline.yaml` |
| `python3 tools/master-replay.py --headless N --trace-av` | ตัวแทนโปรแกรมที่ทดสอบ ใช้ลองตัวเปรียบเทียบ |

## 8. เครื่องมือ Defold

ใช้ Defold แบบบรรทัดคำสั่ง ไม่ต้องใช้ตัว editor: `bob.jar` build โปรเจกต์ ส่วน `dmengine` (มีหน้าต่าง) และ `dmengine_headless` (ไม่มีจอและไม่มีเสียง ใช้ทดสอบ) รันผลที่ build แล้ว ตรึงรุ่นไว้ที่ Defold 1.14.2 (stable, sha1 `6e41e89f...`) ใน `tools/defold/setup.sh`

| คำสั่ง | ทำอะไร |
| --- | --- |
| `bash tools/defold/setup-defold.sh` | ติดตั้งทุกอย่างของสาขา `defold`: เรียก `setup.sh` ข้างล่าง แล้วติดตั้ง `luajit` 2.1 ถ้ายังไม่มี และตรวจว่าเป็นรุ่น 2.1 |
| `bash tools/defold/setup.sh` | ติดตั้ง Java 25 (ถ้ายังไม่มี) และดาวน์โหลด `bob.jar`, `dmengine`, `dmengine_headless` ไปยังพาธใต้ home (เปลี่ยนด้วย `DEFOLD_DIR`) ข้ามการดาวน์โหลดถ้ารุ่นตรงแล้ว |
| `. tools/defold/env.sh` | ตั้ง `DEFOLD_DIR`, `DEFOLD_JAVA` และฟังก์ชัน `bob` ใน shell |
| `bash tools/defold/smoke.sh` | build โปรเจกต์ทิ้งชั่วคราวแล้วรันใน `dmengine_headless` 60 รอบ update ผ่านเมื่อพิมพ์ `SMOKE_OK 1.14.2` |

ตัวอย่าง build และรันแบบไม่มีจอ (ในโฟลเดอร์ที่มี `game.project`):

```bash
. tools/defold/env.sh
bob --variant headless --platform x86_64-linux build
(cd build/default && "$DEFOLD_DIR/dmengine_headless" ./game.projectc)
```

เครื่องมือของโปรเจกต์ `defold/` (เฟส 0 ของ [แผนพอร์ต](defold-port-plan.md))

| คำสั่ง | ทำอะไร |
| --- | --- |
| `tools/defold/build.sh` | เรียก `sync-assets.py` แล้ว build สองชุด: `defold/build/default` (เกม) และ `defold/build/headless` (ตัวรันทดสอบ, `--settings headless.settings`) |
| `python3 tools/defold/sync-assets.py` | ตรวจ `assets/` กับ `tests/masters/assets.sha256` และ `tests/masters/sounds.sha256` แล้วสร้าง `defold/generated/atlas.png` กับ `atlas_map.lua` (อยู่นอก Git) พร้อมไอคอนแอปจาก `defold/icon/police_mouse.png` (`generated/icon/`, `generated/bundle/`) ตัวอักษรวาดด้วย SDL_ttf ผ่าน `tools/defold/glyph-cells.cpp` ซึ่ง compile ลง `build/defold-tools/` เอง (ต้องมี g++ และ SDL2_ttf เหมือน `make reimpl`) รวมฐานจอย SDL จาก `bob.jar` กับ [ผังจอยเสริม](../defold/input/gamecontrollerdb.txt) เป็น `generated/gamecontrollerdb.txt` (ใช้ `--skip-gamepads` เฉพาะเทส Lua ที่ไม่บิลด์เกม) |
| `tools/defold/mappy-headless` | ตัวห่อที่รับตัวเลือกแบบเดียวกับ `reimpl/mappy --headless` (`--trace-intent`, `--trace-state`, `--input`, `--cat-choices`, `--round`, `--scene`, `--assets` ค่าเริ่มเป็น `assets/` ของ repo, `MAPPY_TEST_POKE`, `MAPPY_TEST_SUBSTEPS`) แล้วรัน `dmengine_headless` ใช้เป็น `--program` ของ `intent-check.py`, `transition-matrix.py` และ `tests/check_trace_state.py` ได้ |
| `MAPPY_DEFOLD_LUAJIT=1 tools/defold/mappy-headless ...` | รัน Lua ชุดเดียวกันใน `luajit` ตรงผ่าน `tools/defold/luajit_main.lua` ไม่ต้อง build และเร็วกว่า ใช้ตอนพัฒนา ผลที่นับเป็นเกณฑ์ของแผนต้องรันใน engine ต้องมี `luajit` (ติดตั้งด้วย `setup-defold.sh`) |
| `python3 tools/defold/progress.py [--list]` | ตัวนับความคืบหน้าของการพอร์ต: สเต็ปที่ตรงก่อนจุดต่างแรกของทุกเคสใน `tests/cases/` รวมเทียบกับ 149,745 |
| `python3 tests/check_defold_schema.py` | เทียบรูปแบบ trace ของ Defold กับ `reimpl/mappy` ทุกบรรทัดใน 14 จุดเริ่ม และ exit status กับไฟล์ `--input`/`--cat-choices` แปลกๆ |
| `python3 tests/check_defold_support.py` | build แล้วตรวจผังจอย Linux ที่คอมไพล์แล้วทั้งรุ่นเดิมและรุ่นเสริม และเทียบตัวช่วยใน `defold/mappy/support/` กับ C++ (`%.3f`, การปัด, การหาร) |
| `python3 tools/defold/still-diff.py --set` | ชุดภาพนิ่ง (39 ภาพ รวม 5 ภาพที่ล็อกไว้ของ D006): รันเกม (`defold/build/default`) ใน `dmengine` ใต้ Xvfb โหมดภาพนิ่ง เดินถึงสเต็ป S แล้วจับภาพด้วย `import` เทียบทุกพิกเซลกับเฟรม S ของ `reimpl/mappy --dump-frames` เก็บภาพไว้ใน `build/defold-still/` เลือกเองได้ด้วย `--case NAME --steps S[,S...]` (เคสใน `tests/cases/`) และ `--pause 0-2` (เปิดเมนู Pause ภาพอ้างอิงจาก `tools/defold/pause-check.cpp`) |
| `python3 tests/check_defold_pause.py` | เทียบลอจิกเมนู Pause ของ Lua กับ `PauseMenu` ของ C++ ด้วยลำดับปุ่มชุดเดียวกัน |
| `python3 tests/check_defold_touch.py` | ป้อนนิ้วและเมาส์เข้าปุ่มบนจอ (ก้าน, ประตู, MENU) ในหน้าต่างเกมจริงใต้ `xvfb-run` แนวตั้ง แนวนอน และหมุนจอ แล้วตรวจว่าเกมได้รับคำสั่งตามที่เจ้าของงานยอมรับ |
| `make test-defold` | ด่านตรวจทั้งหมดของการพอร์ต: build, เทสต์หน่วย, กฎโค้ดสะอาด, รูปแบบ trace, เมนู Pause, ฐานอ้างอิงเจตนา 57 เคส (ยอมเฉพาะความต่างที่ลงทะเบียนใน `defold/divergences.yaml`), transition matrix, ภาพนิ่ง (เมื่อมี `xvfb-run` และ `import`) และปุ่มบนจอสัมผัส (เมื่อมี `xvfb-run`) ใช้เวลาราว 2–3 นาที |
| `python3 tests/check_defold_divergences.py` | ฐานอ้างอิงเจตนา 57 เคสของเกม Defold โดยยอมเฉพาะความต่างที่ลงทะเบียนใน `defold/divergences.yaml` ([ความต่างที่ตั้งใจ](defold-divergences.md)) ใช้ใน `make test-defold` แทน `intent-check verify --all` |
| `python3 tools/defold/lock.py --entry D00x` | ล็อกผลของเกม Defold ไว้ใน `tests/intent-defold/` หลังเจ้าของงานยอมรับรายการนั้น (เทสกันพัง) ภาพนิ่งล็อกด้วย `still-diff.py --set --lock-meant` |
| `python3 tests/check_defold_clean_source.py` | กฎโค้ดสะอาดของ `reimpl/src` กับไฟล์ใน `defold/` และตรวจว่า `defold/mappy/` ไม่เรียก API ของ Defold |
| `tools/defold/bundle.sh [PLATFORM...]` | สร้างเกมแบบรันเดี่ยว (release) ลง `build/defold-bundle/PLATFORM/` ค่าเริ่มคือ `x86_64-linux x86_64-win32 x86_64-macos arm64-macos` ไม่ต้องใช้เน็ต ชุด macOS ไม่ได้ลงนาม |
| `tools/defold/bundle.sh wasm-web` | สร้างเกมบนเว็บ แล้วรวมเป็นไฟล์เดียว `build/defold-bundle/wasm-web/mappy.html` (`tools/defold/web-page.py`) เปิดจากดิสก์ได้โดยไม่ต้องมี web server ไฟล์มีกราฟิกและเสียงของเกม ห้ามใส่ Git |
| `tools/defold/bundle.sh arm64-android` | สร้าง APK ของ Android (ARM 64 บิต, Android 5.0 ขึ้นไปที่มี OpenGL ES 3) `build/defold-bundle/arm64-android/Mappy/Mappy.apk` ลงนามด้วยกุญแจ debug ที่ bob สร้างเองครั้งแรก (`defold/debug.keystore` อยู่นอก Git) กุญแจต่างกันลงทับกันไม่ได้ ต้องถอนตัวเก่าก่อน ไฟล์มีกราฟิกและเสียงของเกม ห้ามใส่ Git |
| `tools/defold/android-engine.sh` | (`bundle.sh arm64-android` เรียกให้เอง) engine ของ Android ที่มีคำสั่งสั่นโทรศัพท์จาก `tools/defold/android-extension/` คอมไพล์ที่ `build.defold.com` ครั้งแรกหรือเมื่อโค้ดส่วนนี้เปลี่ยน จึงต้องต่อโฮสต์นี้ได้ ส่งไปเฉพาะโปรเจกต์เปล่ากับโค้ดสั่น เก็บผลที่ `build/defold-android-engine/` |
| `. tools/defold/env.sh; "$DEFOLD_DIR/dmengine" defold/build/default/game.projectc` | เล่นเกมในหน้าต่าง (รันจากโฟลเดอร์ไหนก็ได้ ข้อมูลเกมอยู่ในผล build แล้ว) คีย์บอร์ด `←`/`→`/`A`/`D` เดิน, `Space`/`Z`/`Ctrl` ประตู, `1`/`Enter` Start, `Esc` เมนู Pause หรือออก (ใน attract), `↑`/`↓`/`W`/`S` เลื่อนเมนู; จอย D-pad หรือก้านซ้ายเดินและเลื่อนเมนู, A ประตู, Start เริ่ม/เมนู Pause ไม่มีปุ่ม debug `R`/`N`/`L` ของ `reimpl/` ไม่อ่าน `joystick.ini` (ปุ่มอยู่ใน `defold/main/controls.lua`) |

ข้อควรรู้
- ทั้ง `dmengine` และตัวเกม Linux แบบรันเดี่ยวใช้ `libSDL2-2.0.so.0` (SDL2 ≥ 2.0.18 หรือ `sdl2-compat`) สำหรับการสั่นของจอยเท่านั้น จอยต้องรองรับ rumble และผู้เล่นต้องมีสิทธิ์เขียนอุปกรณ์จอย ไม่ต้องรันเกมด้วย `sudo`
- `bob.jar` 1.14.x ต้องใช้ Java 25 แบบ JDK (class file 69; `jarsigner` ใช้ลงนาม APK) Java 21 ที่ติดมากับเครื่องรันไม่ได้
- ต้องเข้าถึง `d.defold.com` ได้ (ใน environment `mappy-like` บน claude.ai อนุญาตไว้แล้ว 2026-12-21)
- ค่าใน `game.project` ที่ชี้ไฟล์ต้องเป็นชื่อหลัง compile (ลงท้าย `c`) เช่น `/main/main.collectionc` และต้องกำหนด `[input] game_binding` (ใช้ `/builtins/input/all.input_bindingc` ได้)
- `xvfb-run` ใช้ตัวแปรสภาพแวดล้อม `ARGS` เอง สคริปต์ที่รันใต้มันอย่าใช้ชื่อตัวแปรสั้นๆ แบบนี้ (`still-diff.py` ใช้ `MAPPY_STILL_*`)
- `dmengine` แบบมีหน้าต่างรันใต้ `xvfb-run -a` ได้ Vulkan ไม่มีจึงตกไปใช้ OpenGL (ซอฟต์แวร์) และเสียงเปิดไม่ได้เพราะเครื่อง cloud ไม่มีอุปกรณ์เสียง ซึ่งไม่กระทบการทดสอบ

## ปัญหาที่พบบ่อย

| อาการ | สาเหตุและวิธีแก้ |
| --- | --- |
| มีข้อความ `XDG_RUNTIME_DIR is invalid` หรือ `-video none doesn't make much sense` | เป็นคำเตือนของ MAME ตอนรันแบบไม่มีจอ ไม่กระทบผล |
| `58xx.bin NOT FOUND` | ปกติ ดูขั้นที่ 4 |
| MAME ค้างไม่จบเมื่อสั่งรันเองแบบมีหน้าต่าง | MAME ค้างที่หน้าคำเตือนก่อนโหลดสคริปต์ เครื่องมือของโปรเจกต์ใช้ `-video none` เสมอ ถ้าสั่งเองให้ใส่ `-video none` |
| หน่วยความจำเต็มหรือ MAME ถูก kill (สถานะ -9) | ใน `mame0289` การเปิด sound hook ของ Lua รั่วราว 100 KB ต่อเฟรม `master-record` ปิดเสียงไว้แล้ว ปัญหานี้จะเกิดถ้ารันฉากยาวด้วย `pixel-diff --live-mame` หรือสคริปต์ที่เปิดเสียงเอง |
| `No master digests ...` หรือ `No stored image for frame ...` | ยังไม่ได้ทำขั้นที่ 5 หรือทำในโฟลเดอร์อื่น |
| `... changed since its master was recorded` | ไฟล์ฉาก `tests/masters/NAME.yaml` ถูกแก้หลังบันทึก master ให้ใช้ไฟล์จาก Git (`git checkout -- tests/masters/NAME.yaml`) หรือบันทึก master ใหม่โดยตั้งใจด้วย `--update` |
| `make mame` ล้มตอน clone | ต้องเข้าถึง `github.com` ได้ ถ้าเครื่องอยู่หลัง proxy ให้ตั้งค่า proxy ของ git ก่อน |
| ดิสก์เต็มระหว่าง build | ลบ `third_party/mame` กับ `third_party/mame.git` ทิ้ง เพิ่มพื้นที่ แล้ว build ใหม่ |

## ยังไม่ต้องติดตั้ง

SDL_image และ SDL_mixer (`libsdl2-image-dev`, `libsdl2-mixer-dev`) จะต้องใช้ตอนเริ่มเขียน `reimpl/` ในภายหลัง ตอนนี้ยังไม่มีโค้ดที่ใช้
