# reimpl: บิลด์และรันเกม

`reimpl/` คือ Mappy ที่เขียนใหม่ด้วย C++17 และ SDL2 ไม่ได้จำลองบอร์ด ไม่ต้องใช้ ROM หรือ MAME ในการเล่น
ภาพ เสียง และฟอนต์ที่เกมใช้อยู่ใน `assets/` ของ repo แล้ว ไม่ใช่ข้อมูลที่ถอดมาจากเกมตรงๆ
แต่เป็นชิ้นที่โปรเจกต์ประกอบขึ้นเองให้อยู่ในรูปที่โค้ด `reimpl/` ใช้: sprite sheet ทั้งชุด ชิ้นบ้านที่ต่อจาก tile หลายตัว โลโก้ ฟอนต์ และคลิปเสียงสั้นๆ
(สร้างด้วย `tools/asset-rip.py` และ `tools/sound-cut.py` ดู `README.md` ที่รากของ repo)

เกมเปิดเป็นหน้าต่าง จึงต้องรันบนเครื่องที่มีจอ เครื่องเซิร์ฟเวอร์หรือ cloud ที่ไม่มีจอเปิดได้แค่โหมด `--headless` (สำหรับทดสอบ)

## สิ่งที่ต้องมี

- คอมไพเลอร์ C++17 (`g++` หรือ `clang++`), `make`, `pkg-config`
- SDL2 และ SDL2_ttf
- SDL2_image (ถ้าไม่มี จะใช้ libpng แทน)

ติดตั้งตามระบบ:

| ระบบ | คำสั่ง |
|---|---|
| macOS (Homebrew) | `brew install sdl2 sdl2_ttf sdl2_image pkg-config` |
| Ubuntu / Debian | `sudo apt install build-essential pkg-config libsdl2-dev libsdl2-ttf-dev libsdl2-image-dev` |
| Fedora | `sudo dnf install gcc-c++ make pkgconf-pkg-config SDL2-devel SDL2_ttf-devel SDL2_image-devel` |
| Windows | ใช้ WSL2 (Ubuntu) แล้วติดตั้งแบบ Ubuntu (Windows 11 เปิดหน้าต่างจาก WSL ได้เลย) |

## บิลด์

จากรากของ repo:

```
make reimpl
```

หรือใน `reimpl/`:

```
cd reimpl
make
```

ได้ไฟล์ `reimpl/mappy` และโปรแกรมตั้งค่าคีย์บอร์ดกับจอยสติ๊กแบบ TUI `reimpl/control-setup` (ไฟล์ object อยู่ใน `build/reimpl/` นอก Git)

## รัน

```
./reimpl/mappy
```

เกมเปิดเป็นโหมดเล่นฟรี (`CREDIT ∞` / `FREE PLAY`) เริ่มที่ฉากเปิดเครื่องแล้ววนฉาก attract (title, starring, how-to, demo, TOP 5)
กด `Start` (`1`/`Enter`/ปุ่ม Start บนจอย) หรือปุ่มเปิดประตู (`Space`/`Z`/`Ctrl ซ้าย`/ปุ่ม Door บนจอย) เพื่อเข้าหน้า `PUSH START BUTTON` แล้วกดอีกครั้งเพื่อเริ่มเล่น เกมหา `assets/` เองจากที่อยู่ของไฟล์ `mappy` ถ้าย้ายไฟล์ไปที่อื่นให้ใส่ `--assets <dir>`

ตัวเลือกที่ใช้บ่อย:

| ตัวเลือก | ความหมาย |
|---|---|
| `--scale N` | ขยายหน้าต่าง N เท่า (`1` = ขนาดจริง, ค่าเริ่ม 3) |
| `--scene NAME` | เริ่มที่ฉากนั้นเลย เช่น `play` (เข้าเล่นทันที), `bonus` (รอบโบนัส), `title`, `demo-play`, `top5` |
| `--round N` | ด่านเริ่มต้นตอนเล่น (1-99) |
| `--fps N` | จำกัดเฟรมเรต (0 = ตาม VSync ค่าเริ่ม) |
| `--no-vsync` | ปิด VSync |
| `--joystick-config FILE` | กำหนดพาธไฟล์ตั้งค่าคีย์บอร์ดและจอยสติ๊กเอง (โหมดหน้าต่างเท่านั้น ค่าเริ่ม `$XDG_CONFIG_HOME/mappy/joystick.ini` หรือ `~/.config/mappy/joystick.ini`) |
| `--no-joystick` | ปิดการอ่านจอยสติ๊กในโหมดหน้าต่าง |
| `--record-input FILE` | บันทึกปุ่มที่กดระหว่างเล่นลงไฟล์ เพื่อเทียบกับเกมต้นฉบับด้วย `tools/replay-check.py` (ดูด้านล่าง) |
| `--help` | แสดงตัวเลือกทั้งหมด |

ตัวอย่าง: เข้าเล่นด่าน 5 ทันทีในหน้าต่างขยาย 4 เท่า

```
./reimpl/mappy --scene play --round 5 --scale 4
```

## ปุ่มควบคุม

| ปุ่ม | หน้าที่ |
|---|---|
| `1` หรือ `Enter` | เริ่ม (Attract → หน้า `PUSH START` → เริ่มเล่น; เปิดเมนู Pause ระหว่างเล่น และใช้ยืนยันรายการในเมนู Pause) |
| `←` `→` หรือ `A` `D` | เดินซ้ายขวา (บนแทรมโพลีน: เลือกทางออก; ในเมนู Pause: เลื่อนรายการขึ้น/ลง — กด `↑`/`↓`/`W`/`S` หรือ D-pad/แกน Y บนจอยได้ด้วย) |
| `Space`, `Z` หรือ `Ctrl ซ้าย` | เปิดหรือปิดประตู (และใช้แทน Start ที่หน้า Attract / `PUSH START` / ยืนยันในเมนู Pause) |
| `R` | เริ่มใหม่ที่ฉากเริ่มต้น |
| `N` หรือ `Tab` | ข้ามไปฉากถัดไป |
| `L` | เปิดหรือปิดการวนฉากอัตโนมัติ |
| `Esc` | ระหว่างเล่น: เปิด/ปิดเมนู Pause (`RESUME` / `END GAME` / `QUIT`); นอกการเล่น: ออกจากเกมทันที |

## การตั้งค่าและใช้งานคีย์บอร์ด/จอยสติ๊ก (TUI)

`reimpl/control-setup` เป็นโปรแกรมตั้งค่าคีย์บอร์ดและจอยสติ๊กแบบเทอร์มินัล (TUI) แยกจากตัวเกม ไม่เปิดหน้าต่างกราฟิก และใช้โมดูลคอนฟิกกับ SDL2 ชุดเดียวกับ `reimpl/mappy`

```
./reimpl/control-setup
```

ไฟล์ `$XDG_CONFIG_HOME/mappy/joystick.ini` (หรือ `~/.config/mappy/joystick.ini`) เก็บการตั้งค่าทั้งสองชนิดและเขียนแบบ atomic รองรับทั้งปุ่มเล่นเกมหลัก 4 คำสั่ง (`p1_left`, `p1_right`, `p1_button`, `start1`) และปุ่มลัดควบคุมหน้าต่าง 4 คำสั่ง (`reset`, `next_scene`, `toggle_loop`, `quit`) กด `Tab` เพื่อสลับหน้า **Keyboard** กับ **Joystick**

- `[keyboard]` ผูกได้ **3 คีย์ต่อคำสั่ง** ทำงานแบบ Logical OR ค่าเริ่มต้นตรงกับตารางปุ่มควบคุมด้านบน รวม `Space`/`Z`/`Ctrl ซ้าย` และ `1`/`Enter`/`Keypad Enter` โดยไม่ต้องเสียบจอยก็ตั้งค่าและบันทึกได้
- `[profile.<guid>]` แยกตาม `SDL_JoystickGUID` ผูกได้ช่องละ 2 อินพุต (`Primary` / `Secondary`) พร้อม Deadzone และ Rumble

ไฟล์ `joystick.ini` เก่าที่ยังมีบรรทัด `coin1 = ...` หรือ `start2 = ...` ยังโหลดได้ตามปกติโดยไม่ error และจะไม่เขียนคีย์เก่าเหล่านั้นซ้ำเมื่อกดบันทึก

หมายเหตุ: แป้น **D-Pad ซ้าย/ขวา** ทำงานให้อัตโนมัติทันทีโดยไม่ต้องตั้งค่าใน `joystick.ini` (รวมถึงเมื่อผูกเฉพาะก้าน Analog ไว้แล้ว) เว้นแต่จะตั้งใจผูกปุ่ม D-Pad นั้นไปเป็นคำสั่งอื่นเอง

ปุ่มควบคุมในหน้า TUI:

| ปุ่ม | หน้าที่ |
|---|---|
| `↑` `↓` (`k`/`j`) | เลือกคำสั่งหรือแถบ Deadzone |
| `Tab` | สลับหน้า Keyboard / Joystick |
| `←` `→` (`h`/`l`) | เลือกช่องผูก (คีย์บอร์ด 3 ช่อง, จอย 2 ช่อง), ปรับ Deadzone ทีละ `0.05` (`0.10–0.90`) หรือสลับเปิด/ปิด Rumble |
| `Enter` | จับคีย์บอร์ดหรือสัญญาณจอยในช่องที่เลือก หรือสลับเปิด/ปิด Rumble |
| `Delete` / `Backspace` / `X` | ล้างช่องที่เลือก |
| `Ctrl+X` | ยกเลิกการจับคีย์บอร์ด (จอยใช้ `Esc`) |
| `W` | เริ่ม Quick Setup Wizard ของจอย ตั้งค่า 4 ปุ่มหลักทีละขั้น (`Tab`/`Space` ข้าม) |
| `P` | หน้า Keyboard: คืนค่าเริ่มต้นทั้ง 8 คำสั่ง; หน้า Joystick: โหลดค่ามาตรฐาน `SDL_GameController` |
| `T` | ทดสอบสั่นจอยสติ๊ก (Low 56% / High 70%, `115 ms`) |
| `[` / `]` | สลับจอยสติ๊กเมื่อเสียบหลายตัว (รองรับ Hotplug) |
| `S` | บันทึกไฟล์คอนฟิก |
| `Q` / `Esc` | ออก (ถามยืนยันหากยังมีค่าที่ยังไม่บันทึก) |

ตัวเลือก CLI เสริมของ `reimpl/control-setup`:
- `--joystick-config FILE` — ระบุพาธไฟล์คอนฟิกเอง
- `--list-devices` — แสดงรายชื่อจอยสติ๊กที่ SDL2 ตรวจพบพร้อม GUID และจำนวน Axes/Buttons/Hats
- `--show-config` — แสดงไฟล์คอนฟิกที่อ่านได้แล้วออก
- `--dump-screen` — แสดงภาพหน้าจอ TUI แบบข้อความล้วน 1 ครั้ง (สำหรับตรวจหน้าจอในเทอร์มินัลที่ไม่ใช่ TTY)

โหมด `--headless` ของ `reimpl/mappy` จะไม่อ่านอินพุตหรือคอนฟิกคีย์บอร์ด/จอยสติ๊กจาก `joystick.ini` เพื่อให้ชุดทดสอบคงความ deterministic เสมอ

## เล่นแล้วเทียบกับเกมต้นฉบับ

```
./reimpl/mappy --record-input my-game.inputs
python3 tools/replay-check.py my-game.inputs
```

- คำสั่งแรกเล่นตามปกติ ปุ่มที่กดถูกบันทึกเป็นเลขเฟรมของเกมต้นฉบับ (สเต็ป + 410) แบบเดียวกับ `tests/masters/*.inputs`
- ต้องเริ่มจากเปิดเครื่อง (ใช้กับ `--scene` หรือ `--round` ไม่ได้) และกด `Start` เพื่อเข้าเกมก่อนฉาก TOP 5 ของรอบ attract แรกจบ เพราะตอนวนกลับไปหน้า title ใหม่ เกมนี้กระโดดข้ามแบบที่เกมต้นฉบับไม่ทำ การบันทึกจึงหยุด
- `R` เริ่มบันทึกใหม่ ส่วน `N`/`Tab` (ข้ามฉาก) หยุดบันทึก
- คำสั่งที่สอง (ต้องมี MAME) เล่นปุ่มชุดเดียวกันบน MAME เทียบทุกเฟรม และบอกว่าเพิ่มความครอบคลุมเท่าไร ผลอยู่ใน `build/replay-check/NAME/report.md` พร้อมภาพของเฟรมที่ต่าง (รายละเอียดใน `tests/cases/README.md`)
- เกมบน MAME อาจไม่เหมือนที่เห็นตอนเล่น เพราะแมวตัดสินใจจากเลขสุ่มของเกมต้นฉบับ ไม่เป็นปัญหา การเทียบใช้ MAME เป็นหลักเสมอ

## ปัญหาที่พบบ่อย

- `Package sdl2 was not found` ตอน `make`: ยังไม่ได้ติดตั้ง SDL2 แบบ dev หรือ `pkg-config` หาไม่เจอ
  (macOS ที่ใช้ Homebrew บน Apple Silicon อาจต้อง `export PKG_CONFIG_PATH=/opt/homebrew/lib/pkgconfig`)
- เปิดแล้วไม่มีหน้าต่าง หรือขึ้นว่าหาจอไม่เจอ: เครื่องไม่มีจอ (เช่น SSH หรือ cloud) ให้รันบนเครื่องที่มีจอ
- ไม่มีภาพหรือเสียง: ตรวจว่ามีโฟลเดอร์ `assets/` อยู่ข้าง `reimpl/` หรือใส่ `--assets <dir>`

## สำหรับนักพัฒนา

การเทียบกับเกมต้นฉบับ (MAME) และชุดทดสอบอยู่ใน `README.md` ที่รากของ repo
(`tools/pixel-diff.py`, `tools/poke-master.py`, `tests/check_range_and_assets.py`)

เดโมบ้านเต็มหลังใช้สคริปต์คันโยกของ Mappy จาก `assets/data/demo_play_inputs.tsv`
ร่วมกับการตัดสินใจเลือกทางของ Meowky ทุกตัวและ Goro จาก `assets/data/demo_cat_decisions.tsv`
ไฟล์หลังอัดจาก MAME ด้วย `python3 tools/cat-choices.py idle --from 3632 --to 5265 --demo-trace --out assets/data/demo_cat_decisions.tsv`
เกมยังคำนวณฟิสิกส์และวาดภาพเองตามปกติ ส่วน `asset-rip` สร้างและตรวจ digest ของ trace นี้พร้อม assets อื่น

เทส attract รันด้วย `make test-attract` ครอบคลุม 5,902 สเต็ปตั้งแต่เปิดเครื่องจนจบรอบโดยไม่มี input ตรวจ game state, draw commands และ sound events เทียบกับ `tests/intent/idle.intent.jsonl.gz` โดยไม่ใช้ MAME, ไฟล์ master, SDL rendering หรือไฟล์ `.png`/`.ttf`/`.wav`

ชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนาและกฎเปลี่ยนสถานะ 57 เคส (149,745 สเต็ป) ที่ไม่พึ่ง MAME, ROM หรือไฟล์ `.png`/`.ttf`/`.wav` (ใช้เฉพาะสคริปต์ข้อความ `assets/data/*.tsv`) รันได้ในคำสั่งเดียว:

```
make test-intent
```

คำสั่งนี้ตรวจทั้งความสะอาดของโค้ด (`--clean-source-only`), ระบบคอนฟิกและ TUI คีย์บอร์ด/จอยสติ๊ก (`check_joystick_setup.py`), สคีมา `--trace-state`/`--trace-intent`, Transition Matrix 2 ชั้น (`81/81`, `30/30`, `63/63`), ชุดทดสอบตัวตรวจเจตนา และการเทียบ `tests/intent/*.intent.jsonl.gz` ครบทั้ง 57 เคส รายละเอียดและวิธีใช้งานตอนเปลี่ยนกราฟิก แก้เกมเพลย์ หรือพอร์ตเอนจินอยู่ใน [../docs/intent-baseline-plan.md](../docs/intent-baseline-plan.md)
