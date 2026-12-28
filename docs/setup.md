# Setup บน Linux จากเครื่องเปล่า

คู่มือนี้ใช้เตรียมโปรเจกต์บน Linux ตั้งแต่ checkout จนถึงการบิลด์เกมและตรวจผลกับ Master โดยใช้ไบนารี MAME 0.289 ร่วมกัน

ถ้าเครื่องทำตามนี้แล้วผลไม่ตรงกับที่เขียนไว้ ให้จดลงบันทึก handoff ([AGENTS.md](../AGENTS.md))

## สิ่งที่ต้องมี

| รายการ | รายละเอียด |
| --- | --- |
| ระบบ | Linux x86-64 รันแบบไม่มีจอได้ทั้งหมด ไม่ต้องใช้ X หรือ Wayland |
| ดิสก์ | เผื่อพื้นที่สำหรับแคช MAME ประมาณ 540 MiB รวมทั้งไฟล์ชั่วคราว ภาพอ้างอิง และผลบิลด์เกม |
| หน่วยความจำ | แนะนำ 4 GB ขึ้นไป |
| เครือข่าย | ใช้ครั้งแรกเท่านั้น เพื่อดาวน์โหลดแพ็กเกจจาก Debian และ clone repository จาก GitHub |
| Defold | Java 25, Defold 1.14.2 และ `luajit` 2.1 ติดตั้งครบด้วย `bash tools/defold/setup-defold.sh` (หัวข้อ 1 และ 6) ทั้งหมดนี้ใช้สำหรับเกม Defold |
| ไฟล์เกม | `mappy.zip` ของ Mappy (US) ชุด 11 ไฟล์ ซึ่งคุณมีสิทธิ์ใช้ ไม่อยู่ใน Git และโปรเจกต์ไม่ดาวน์โหลดให้ |

## 1. ติดตั้งแพ็กเกจ

เลือกคำสั่งตาม distribution:

### Ubuntu และ Debian-based

```bash
sudo apt-get update
sudo apt-get install -y git nodejs npm build-essential pkg-config python3 python3-pil python3-yaml unzip \
    libsdl2-dev libpng-dev
```
- Defold อ่าน Mappy Arcade จากไฟล์ TTF ผ่าน `render/mappy.font` โดยตรง ชุดทดสอบตัวเลขใน `tests/check_defold_support.py` ยังใช้ g++
- ติดตั้ง `python3-numpy xvfb xauth imagemagick` เพื่อทดสอบหน้าต่างและภาพนิ่งบน Debian หรือ Ubuntu
- `python3-pil` (Pillow) และ `python3-yaml` (PyYAML) ใช้ในเครื่องมือและชุดทดสอบ
- ถ้าใช้ virtualenv แทนแพ็กเกจของระบบ ให้ติดตั้ง `pip install Pillow PyYAML`

### Arch Linux

```bash
sudo pacman -S --needed git nodejs npm base-devel pkgconf python python-pillow python-yaml unzip \
    sdl2 libpng python-numpy xorg-server-xvfb xorg-xauth imagemagick
```

`base-devel` มี `make` และ C++ compiler, `pkgconf` ให้คำสั่ง `pkg-config`, ส่วน `python-pillow` และ `python-yaml` คือ Pillow และ PyYAML สำหรับเครื่องมือและชุดทดสอบ

บน CachyOS ซึ่งใช้ทดสอบคู่มือนี้ แพ็กเกจ SDL2 ชื่อ `sdl2-compat` (ทำหน้าที่แทน `sdl2`) ใช้คำสั่งนี้แทน:

```bash
sudo pacman -S --needed git nodejs npm base-devel pkgconf python python-pillow python-yaml unzip \
    sdl2-compat libpng
```

### ตรวจ dependency

```bash
pkg-config --modversion sdl2
python3 --version                                                              # 3.10 ขึ้นไป (ทดสอบกับ 3.13 บน Ubuntu และ 3.14 บน CachyOS)
python3 -c "import PIL, yaml; print(PIL.__version__, yaml.__version__)"
```

## 2. Clone และเลือกสาขา

```bash
git clone https://github.com/arayaphong/mappy-like.git
cd mappy-like
git switch development
```

พัฒนาและทดสอบบนสาขา `development` แล้ว merge ไป `main` เมื่อเจ้าของงานอนุมัติ

### แพ็กเกจเพิ่มสำหรับ Defold

โปรเจกต์ Defold ต้องมี Java 25, Defold 1.14.2 และ `luajit` 2.1 (`luajit` ใช้รันลอจิก Lua ของโปรเจกต์ `defold/` โดยไม่ต้อง build ด้วย `MAPPY_DEFOLD_LUAJIT=1` ดูหัวข้อ 6) เครื่องหรือ container ใหม่ไม่มีมาให้ ติดตั้งครบด้วยคำสั่งเดียว:

```bash
bash tools/defold/setup-defold.sh   # ติดตั้ง Defold และติดตั้ง Java 25 + luajit เมื่อจำเป็น
luajit -v                           # ต้องขึ้นต้นด้วย LuaJIT 2.1
```

สคริปต์หลักรองรับ apt (Ubuntu และ Debian-based), dnf, pacman, zypper และ apk โดยรันคำสั่งแพ็กเกจด้วย `sudo` หรือ `doas` เฉพาะเมื่อจำเป็น ไม่ต้องรันสคริปต์เองด้วย `sudo` ค่าเริ่มต้นเก็บ toolchain ใต้ `${XDG_DATA_HOME:-$HOME/.local/share}/defold` ดังนั้นผู้ใช้ปกติเขียนได้ ถ้าเครื่องมี `/opt/defold` รุ่นเดิมอยู่แล้วจะใช้ที่เดิมเพื่อไม่ต้องดาวน์โหลดซ้ำ และตั้ง `DEFOLD_DIR` ได้เมื่อต้องการพาธอื่น

ถ้าจะติดตั้ง `luajit` เอง: `sudo apt-get install -y luajit` (Ubuntu และ Debian-based) หรือ `sudo pacman -S --needed luajit` (Arch Linux) บนเครื่องที่ทดสอบ (Ubuntu 24.04) ได้ LuaJIT 2.1.1703358377 ส่วน Arch ยังไม่ได้ทดสอบ

## 3. วางไฟล์เกม

วาง `mappy.zip` ไว้ที่ root ของ repository (ระดับเดียวกับ `Makefile`) ไฟล์นี้อยู่ใน `.gitignore` แล้ว

```bash
unzip -l mappy.zip   # ต้องเห็น 11 ไฟล์: mp1-3.3m mp1-5.5b mp1-6.4c mp1-7.5k mp1_2.1c mp1_4.1k mp1_5.3b mp1_6.3m mp1_7.3n mpx_1.1b mpx_3.1d
```

## 4. เตรียมภาพและเสียงก่อนบิลด์เกม

เมื่อติดตั้งเครื่องมือตามข้อ 1–2 และวาง `mappy.zip` ข้าง [rebuild-assets.sh](../rebuild-assets.sh) แล้ว ให้รันคำสั่งเดียวจากรากโปรเจกต์

```bash
./rebuild-assets.sh
```

สคริปต์ตรวจไฟล์ด้วย `make check-assets` ติดตั้ง Three.js กับ resvg ผ่าน `npm ci` เมื่อแพ็กเกจขาด ใช้งานไม่ได้ หรือรุ่นไม่ตรงกับ lockfile หากสื่อเกมขาดหรือเสียจะเรียก `make rip-assets` ให้ จากนั้น `tools/defold/sync-assets.py` สร้างแอตลาส 1× โมเดล GLB ทั้งสี่ตัว เสียง ฟอนต์ ไอคอน และผังจอยใน `defold/generated/` ตาม[ต้นฉบับ](../assets/README.md)

เมื่อเห็น `Game assets ready` บิลด์เกมตามข้อ 5 ได้เลย เช่น `./rebuild.sh linux` ถ้าแก้ SVG หรือโมเดลให้รัน `./rebuild-assets.sh` ซ้ำได้โดยไม่ต้องมี ZIP เมื่อสื่อเกมในเครื่องผ่านการตรวจ ใช้ `./rebuild-assets.sh --force-rip` เมื่อต้องการอ่าน ZIP ใหม่ทั้งชุด ส่วน[ภาพอ้างอิง](#reference-images) สำหรับทดสอบยังเตรียมแยกต่างหาก

### คำสั่งแยกสำหรับตรวจและย้ายไฟล์

**เครื่องที่เคยเตรียมสื่อก่อน D082** รัน `npm ci` ที่รากโปรเจกต์ แล้วรัน `make migrate-assets` หนึ่งครั้งเพื่อใช้ไฟล์เก่าได้โดยไม่มี ZIP หรือ MAME คำสั่งนี้ตรวจไฟล์ก่อนย้ายและข้ามปลายทางที่มีไฟล์แล้ว ตรวจด้วย `make check-assets` และใช้ `make check-reference-assets` หากต้องการภาพอ้างอิงด้วย ถ้าชุดไหนขาดให้เตรียมใหม่เฉพาะชุดนั้น

`make rip-assets` เตรียมสื่อเกม 22 ไฟล์ในพื้นที่ชั่วคราว ตรวจ SHA-256 แล้วจึงนำไปไว้ใน `assets/local/game/`

- `ui/namco_logo.png` ดึงจาก ZIP โดยตรงด้วย `tools/asset-rip.py --namco-only`
- `audio/*.wav` เสียง 21 ไฟล์จาก `tools/sound-cut.py` โดยใช้ MAME รุ่นที่กำหนด

`make check-assets` ตรวจโลโก้และเสียงกับ `tests/masters/assets.sha256` และ `tests/masters/sounds.sha256` พร้อมตรวจฟอนต์ที่เก็บใน Git คำสั่งนี้และการบิลด์หลังเตรียมไฟล์แล้วทำงานได้โดยไม่มี ZIP หรือ MAME

ถ้าโลโก้หรือเสียงขาดหรือไม่ตรงกับรายการอ้างอิง ให้แก้ต้นเหตุแล้วรัน `make rip-assets` อีกครั้ง หากฟอนต์เปลี่ยน ให้ตรวจสำเนาใน Git ก่อน สคริปต์บิลด์จะหยุดเมื่อไฟล์ที่จำเป็นไม่ผ่านการตรวจ

ตั้งแต่ D086 ไฟล์บทเดโมสองไฟล์ใน [assets/data/](../assets/data/) เก็บไว้เป็นข้อมูลอ้างอิง การบิลด์เกมและการเล่นเดโมไม่ต้องใช้ไฟล์เหล่านี้ สำหรับชุดทดสอบที่เปิดฉากตรวจเครื่อง ให้คง `boot_sprite_test.tsv` ไว้ตาม Git ตัวเลือก `--boot-sprites` จะตรวจไฟล์นี้ด้วย

บน Linux x86-64 ครั้งแรกจะดาวน์โหลด MAME 0.289 และไลบรารีจาก Debian ประมาณ 120 MB ตรวจ SHA-256 ทุกแพ็กเกจตาม `third_party/mame-linux-amd64.sha256` ก่อนแตกไฟล์ใน `build/mame-bin/` ใช้พื้นที่ประมาณ 540 MiB ไม่ติดตั้งลงระบบ ไม่ต้องใช้ sudo ครั้งต่อไปใช้แคชเดิมได้ หากลบแคชจะดาวน์โหลดใหม่เมื่อเรียก MAME อีกครั้ง

ไม่ต้องติดตั้ง `dpkg` เพิ่มบน Arch, CachyOS หรือดิสโทรอื่น หากมี `dpkg-deb` สคริปต์จะใช้ตามเดิม หากไม่มีจะใช้ Python ที่มี `tarfile.data_filter` และ `lzma` แทน ตรวจได้ด้วย `python3 -c "from tarfile import data_filter; import lzma"` ถ้าไม่ผ่านให้อัปเดต Python ของดิสโทรหรือใช้ไบนารีในเครื่อง

ถ้ามี MAME 0.289 ในเครื่องแล้ว ให้ตั้ง `export MAME_BIN=/path/to/mame` ก่อนรันคำสั่งเตรียมไฟล์หรือเทียบ Master เพื่อใช้ไบนารีนั้นโดยตรง

### ตรวจไบนารีและ ROM (เลือกทำ)

```bash
T=$(mktemp -d); tools/mame/run -verifyroms mappy -rompath . -homepath $T
```

ต้องจบด้วย `1 romsets found, 1 were OK.` ส่วนบรรทัด `58xx.bin ... NOT FOUND - NO GOOD DUMP KNOWN` เป็นเรื่องปกติ ชิปตัวนี้ไม่เคยมีใคร dump ได้ MAME จึงไม่ต้องใช้ไฟล์นี้

ทดสอบรันแบบไม่มีจอ:

```bash
T=$(mktemp -d)
MAPPY_FRAMES=7800 timeout -s KILL 300 tools/mame/run mappy -rompath . \
    -video none -sound none -nothrottle -skip_gameinfo -noreadconfig \
    -homepath $T -cfg_directory $T/cfg -nvram_directory $T/nvram \
    -autoboot_script tools/mame/smoke.lua
```

ต้องได้ `smoke: 7800 frames, screen frame_number 7799, 288x224 pixels, time 128.699999999 s` และสถานะ 0 ในไม่กี่วินาที


## 5. บิลด์และทดสอบ

<a id="rebuild"></a>

### บิลด์ Release ใหม่

หลังเตรียมสื่อเกมตามข้อ 4 แล้ว เรียก `./rebuild.sh` ที่รากโปรเจกต์เพื่อเลือกจากเมนู หรือระบุเป้าหมายในคำสั่งได้เลย

| คำสั่ง | ผลบิลด์ที่ความละเอียด 1× |
| --- | --- |
| `./rebuild.sh android` | `build/defold-bundle/arm64-android/Mappy/Mappy.apk` |
| `./rebuild.sh linux` | `build/defold-bundle/x86_64-linux/Mappy/Mappy.x86_64` เก็บทั้งโฟลเดอร์ `Mappy/` เมื่อย้ายเครื่อง |
| `./rebuild.sh web` | `build/defold-bundle/wasm-web/mappy.html` เปิดจากดิสก์ได้โดยตรง |
| `./rebuild.sh all` | ทั้งสามรายการข้างต้น |

ค่าเริ่มต้นคือ 1× เพิ่ม `--2x` หรือ `--4x` เพื่อเปลี่ยนความละเอียด เช่น `./rebuild.sh web --4x` จะได้ `build/defold-4x/wasm-web/mappy.html` รุ่น 2× อยู่ใต้ `build/defold-2x/` ใช้ `./rebuild.sh --help` เพื่อดูวิธีเรียก

สคริปต์ตรวจสื่อเกมและสร้างแอตลาสด้วยขั้นตอนเดิม ล้างเฉพาะไฟล์คอมไพล์ของ Bob ตามแพลตฟอร์มและความละเอียดที่เลือก แล้วแทนที่ชุด Release ของแต่ละแพลตฟอร์มเมื่อบิลด์และตรวจผ่านแล้ว เก็บสื่อใน `assets/local/` กุญแจ Android และแคชเอนจินไว้ใช้ซ้ำได้

APK เป็นรุ่น Release สำหรับทดลองบน ARM64 ลงนามด้วยกุญแจ debug ที่ Bob สร้างในโฟลเดอร์โปรเจกต์ของความละเอียดนั้น การติดตั้งทับต้องใช้กุญแจเดียวกัน ครั้งแรกหรือเมื่อส่วนสั่นเปลี่ยน ต้องเชื่อมต่อ `build.defold.com` เพื่อสร้างเอนจิน Android ตามข้อ 6

### บิลด์สำหรับพัฒนาและตรวจหน่วยความจำ

```bash
make defold
make test-defold-allocations
```

<a id="reference-images"></a>

### ภาพอ้างอิงสำหรับทดสอบและเปรียบเทียบ

เลือกเตรียมสื่อตามงานที่ต้องการทำจากรากโปรเจกต์

| งาน | เตรียมสื่อจาก `mappy.zip` | ตรวจไฟล์ในเครื่อง |
| --- | --- | --- |
| บิลด์เกม รวมถึงเว็บและ APK | `./rebuild-assets.sh` | `make check-assets` |
| Act Lab และหน้าเปรียบเทียบที่ไม่เปิดเกม | `make rip-reference-assets` | `make check-reference-assets` |
| ชุดทดสอบเต็มหรือหน้าเปรียบเทียบที่จับภาพจากเกม | เตรียมทั้งสองชุด ลำดับใดก็ได้ | `make check-assets check-reference-assets` |

`make rip-reference-assets` ใช้ MAME 0.289 แบบไบนารีตามข้อ 4 เพื่ออ่านส่วนประกอบแมนชั่น ตรวจ SHA-256 ของ PNG ครบทั้งชุดในพื้นที่ชั่วคราวก่อนนำ 47 ไฟล์ไปไว้ใน `assets/local/reference/house/` (27), `assets/local/reference/sprites/` (12) และ `assets/local/reference/ui/` (8) โลโก้ namco เสียง ฟอนต์ และ TSV คงเดิม หลังย้ายภาพชุดเดิมแล้ว เรียก `make check-reference-assets` ได้เลย การตรวจไฟล์ทั้งสองชุดทำงานได้โดยไม่มี ZIP หรือ MAME

หลังเตรียมสื่อเกมตามข้อ 4 แล้ว รันชุดทดสอบเต็มได้ดังนี้

```bash
make rip-reference-assets
make test-defold
```

ชุดทดสอบเต็มอ่านภาพอ้างอิงสองไฟล์จากชุดนี้ ใช้ `sprites/mappy.png` ตรวจฉากเปิดเครื่อง และ `house/trap_floor.png` ตรวจสีพื้นกับดัก ดู [หลักการตรวจ](defold-divergences.md) และ [เครื่องมือสำหรับศึกษาต้นฉบับ](master.md)

## 6. เครื่องมือ Defold

ใช้ Defold แบบบรรทัดคำสั่ง ไม่ต้องใช้ตัว editor: `bob.jar` build โปรเจกต์ ส่วน `dmengine` (มีหน้าต่าง) และ `dmengine_headless` (ไม่มีจอและไม่มีเสียง ใช้ทดสอบ) รันผลที่ build แล้ว ตรึงรุ่นไว้ที่ Defold 1.14.2 (stable, sha1 `6e41e89f...`) ใน `tools/defold/setup.sh`

| คำสั่ง | ทำอะไร |
| --- | --- |
| `bash tools/defold/setup-defold.sh` | ติดตั้งทุกอย่างของDefold: เรียก `setup.sh` ข้างล่าง แล้วติดตั้ง `luajit` 2.1 ถ้ายังไม่มี และตรวจว่าเป็นรุ่น 2.1 |
| `bash tools/defold/setup.sh` | ติดตั้ง Java 25 (ถ้ายังไม่มี) และดาวน์โหลด `bob.jar`, `dmengine`, `dmengine_headless` ไปยังพาธใต้ home (เปลี่ยนด้วย `DEFOLD_DIR`) ข้ามการดาวน์โหลดถ้ารุ่นตรงแล้ว |
| `. tools/defold/env.sh` | ตั้ง `DEFOLD_DIR`, `DEFOLD_JAVA` และฟังก์ชัน `bob` ใน shell |

| คำสั่ง | ทำอะไร |
| --- | --- |
| `make defold` | เตรียมแอตลาสแล้วสร้างตัวรันแบบมีหน้าต่างและแบบไม่มีหน้าต่าง |
| `tools/defold/mappy-headless --headless 60 --trace-state /tmp/state.jsonl` | เก็บสถานะ 60 สเต็ป |
| `tools/defold/mappy-headless --game-start --scene demo-play --demo-seed 2 --headless 1500 --trace-state /tmp/demo.jsonl` | เริ่มที่เดโมด่าน 8 ด้วย seed คงที่ ตรวจการตัดสินใจและการเข้า Top 5 |
| `make test-attract` | ตรวจลำดับฉากก่อนเดโม ระหว่างเดโม และหลังเข้า Top 5 |
| `python3 tests/check_defold_schema.py` | ตรวจโครงสร้าง JSON และการอ่านไฟล์อินพุต |
| `python3 tests/check_defold_pause.py` | ตรวจเหตุการณ์และภาพเมนูพักจากชุดคำสั่งคงที่ |
| `python3 tools/defold/still-diff.py --set` | ตรวจภาพนิ่งกับค่า SHA-256 ที่บันทึกไว้ |
| `tools/defold/bundle.sh [PLATFORM...]` | สร้างเกมแบบรันเดี่ยว (release) ลง `build/defold-bundle/PLATFORM/` ค่าเริ่มคือ `x86_64-linux x86_64-win32 x86_64-macos arm64-macos` ไม่ต้องใช้เน็ต ชุด macOS ไม่ได้ลงนาม |
| `tools/defold/bundle.sh wasm-web` | สร้างเกมบนเว็บ แล้วรวมเป็นไฟล์เดียว `build/defold-bundle/wasm-web/mappy.html` (`tools/defold/web-page.py`) เปิดจากดิสก์ได้โดยไม่ต้องมี web server ไฟล์มีกราฟิกและเสียงของเกม ห้ามใส่ Git |
| `tools/defold/bundle.sh arm64-android` | สร้าง APK ของ Android (ARM 64 บิต, Android 5.0 ขึ้นไปที่มี OpenGL ES 3) `build/defold-bundle/arm64-android/Mappy/Mappy.apk` ลงนามด้วยกุญแจ debug ที่ bob สร้างเองครั้งแรก (`defold/debug.keystore` อยู่นอก Git) กุญแจต่างกันลงทับกันไม่ได้ ต้องถอนตัวเก่าก่อน ไฟล์มีกราฟิกและเสียงของเกม ห้ามใส่ Git |
| `tools/defold/android-engine.sh` | (`bundle.sh arm64-android` เรียกให้เอง) engine ของ Android ที่มีคำสั่งสั่นโทรศัพท์จาก `tools/defold/android-extension/` คอมไพล์ที่ `build.defold.com` ครั้งแรกหรือเมื่อโค้ดส่วนนี้เปลี่ยน จึงต้องต่อโฮสต์นี้ได้ ส่งไปเฉพาะโปรเจกต์เปล่ากับโค้ดสั่น เก็บผลที่ `build/defold-android-engine/` |
| `. tools/defold/env.sh; "$DEFOLD_DIR/dmengine" defold/build/default/game.projectc` | เปิดหน้าต่างเกมหลังบิลด์ |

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
| ดาวน์โหลดไบนารีไม่ได้ | ตรวจการเชื่อมต่อกับ Debian หรือกำหนด `MAME_BIN` เป็นพาธไบนารี MAME 0.289 ที่มีอยู่ |
