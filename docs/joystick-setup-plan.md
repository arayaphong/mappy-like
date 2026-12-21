# แผนและสถาปัตยกรรมโปรแกรมตั้งค่าคีย์บอร์ดและจอยสติ๊กแบบ TUI (TUI Control Setup Plan)

สถานะ: **เสร็จสมบูรณ์ครบทั้ง 4 / 4 เฟส — พร้อมทดลองใช้งานจริงบนสาขา `joystick`** (อัปเดตจอยสติ๊ก 2026-12-20, เพิ่มคีย์บอร์ด 2026-12-21)

## เป้าหมายและข้อตกลงที่เลือกแล้ว

เพิ่มโปรแกรมตั้งค่าจอยสติ๊กแบบ Text UI (TUI) ที่**แยกเป็นโปรแกรมอิสระจากตัวเกม** เพื่อให้ผู้เล่นสามารถผูกปุ่ม แก้ค่า deadzone ทดสอบสัญญาณสด และจัดการโปรไฟล์จอยหลายรุ่นได้ผ่านเทอร์มินัล สอดคล้องกับแกนของโปรเจกต์ใน [roadmap.md](roadmap.md) ที่กำหนดให้อินพุตจากคีย์บอร์ดและจอยสติ๊กแปลงเป็นสถานะปุ่มควบคุมชุดเดียวกันของ `reimpl/`

ข้อตกลงหลักที่ยืนยันกับเจ้าของงานแล้ว (2026-12-20):

- **D1 — เทคโนโลยีและไบนารีแยก:** เขียนด้วย **C++17 + SDL2** อยู่ใน `reimpl/` บิลด์เป็นโปรแกรมแยกชื่อ `reimpl/control-setup` คู่กับตัวเกม `reimpl/mappy` ผ่าน `make reimpl` โดยใช้โมดูลอ่าน/เขียนคอนฟิกและโมเดล `SDL_Joystick` / `SDL_GameController` ชุดเดียวกับตัวเกม 100% (ป้องกันปัญหาเลขปุ่ม เลขแกน หรือ GUID จาก `/dev/input/js*` ไม่ตรงกับที่ SDL2 ในตัวเกมเห็น) และรันในเทอร์มินัลโดยเปิดเฉพาะ `SDL_INIT_JOYSTICK | SDL_INIT_GAMECONTROLLER` **ไม่เปิดหน้าต่างกราฟิก (`SDL_INIT_VIDEO`)**
- **D2 — ขอบเขตคำสั่งและการผูก 2 ช่องต่อคำสั่ง:** รองรับทั้งหมด **8 คำสั่ง** (อัปเดต 2026-12-20: ตัด `coin1` และ `start2` ออกตามโหมดเล่นฟรีผู้เล่นคนเดียว โดยไฟล์ `joystick.ini` เดิมที่มี `coin1` หรือ `start2` ยังอ่านได้โดยไม่ error และไม่เขียนกลับตอนบันทึก) แบ่งเป็น:
  - **ปุ่มเล่นเกมหลัก 4 คำสั่ง** (แปลงเข้า `mappy::ControlState`):
    - `p1_left` — เดินซ้าย / เลือกทางออกแทรมโพลีน / เลื่อนอักษรซ้าย
    - `p1_right` — เดินขวา / เลือกทางออกแทรมโพลีน / เลื่อนอักษรขวา
    - `p1_button` — เปิด-ปิดประตู / ยืนยันอักษร (และใช้แทน Start ที่หน้า Attract / `CreditScene`)
    - `start1` — เริ่มเกม (Attract → CreditScene → Play; กันไว้รองรับ Pause ตอนเล่นในอนาคต)
  - **ปุ่มลัดควบคุมหน้าต่างเกม 4 คำสั่ง** (ทริกเกอร์ขอบขาขึ้นเฉพาะโหมดหน้าต่าง):
    - `reset` — เริ่มฉากใหม่ (เทียบเท่า `R`)
    - `next_scene` — ข้ามไปฉากถัดไป (เทียบเท่า `N` / `Tab`)
    - `toggle_loop` — สลับโหมดวนฉาก `[LOOP]` (เทียบเท่า `L`)
    - `quit` — ออกจากเกม (เทียบเท่า `Esc`)
  - ในหน้า **Joystick** ทุกคำสั่งมี **2 ช่องผูกปุ่ม (Slot 1: Primary และ Slot 2: Secondary)** ทำงานแบบ Logical OR เพื่อให้ผู้เล่นใช้ทั้ง D-Pad (`hat`) และก้าน Analog (`axis`) หรือปุ่มกดสำรองคู่กันได้ทันที ส่วนหน้า **Keyboard** มี **3 ช่องต่อคำสั่ง** และกด `Tab` สลับระหว่างสองหน้า (เพิ่ม 2026-12-21)
- **D3 — การจัดเก็บไฟล์คอนฟิกหลายโปรไฟล์ตามรุ่นจอย:** บันทึกแยกโปรไฟล์ตาม `SDL_JoystickGUID` ไว้ในไฟล์เดียวที่ `$XDG_CONFIG_HOME/mappy/joystick.ini` (หรือ `~/.config/mappy/joystick.ini` เมื่อไม่ได้ตั้ง `XDG_CONFIG_HOME`) พร้อมตัวเลือก CLI `--joystick-config <path>` ทั้งใน `reimpl/control-setup` และ `reimpl/mappy`

---

## สถาปัตยกรรมและหลักการออกแบบสำคัญ

### 1. ชั้นเทอร์มินัล TUI ไร้ไลบรารีภายนอกเพิ่ม (Zero Extra Dependencies)

- ใช้ POSIX `termios` (จัดการแบบ RAII คืนค่าโหมดเทอร์มินัลอัตโนมัติเสมอ รวมถึงเมื่อรับ `SIGINT` / `SIGTERM`), `ioctl(TIOCGWINSZ)` ร่วมกับ `SIGWINCH`, `poll()` แบบไม่บล็อก และบัฟเฟอร์วาดหน้าจอ ANSI/UTF-8 บน Alternate Screen (`\x1b[?1049h` / `\x1b[?1049l`)
- ไม่ต้องเพิ่ม `ncurses` เป็น dependency ใหม่ใน [setup.md](setup.md) หรือ [reimpl/README.md](../reimpl/README.md) และหลีกเลี่ยงปัญหา C macro ของ `<ncurses.h>` (เช่น `move`, `clear`, `refresh`, `timeout`) ชนกับชื่อในโค้ด C++ มาตรฐาน
- แยก State Machine ของหน้าจอ TUI (`SetupApp`) ออกจากตัวเขียนเทอร์มินัลจริง (`Terminal`) ทำให้ชุดทดสอบอัตโนมัติสามารถป้อนเหตุการณ์จำลองตรวจทุกหน้าจอและทุกโหมดได้โดยไม่ต้องมี TTY หรือจอยจริง

### 2. โมเดลอินพุตจอยสติ๊ก การกันแกนลั่นเอง และ Hysteresis

- ชนิดอินพุตต่อช่อง (`JoyBinding`):
  - `none` — ไม่ได้ผูก
  - `btn<N>` — ปุ่มกดหมายเลข `N`
  - `hat<H>:<up|down|left|right>` — D-Pad ตรวจแบบ bitmask เพื่อให้กดเฉียง (เช่น `LEFTUP`) แล้วยังคงสถานะซ้ายได้ไม่หลุด
  - `axis<A>:<+|->` — แกนแอนะล็อกพร้อมทิศทางบวกหรือลบ
- **การดักจับสัญญาณแบบเทียบค่าพักเริ่มต้น (Resting-Baseline Capture):** บนจอยสมัยใหม่ (เช่น `Generic X-Box pad` ที่มี 6 แกน 11 ปุ่ม 1 Hat) แกนปุ่มไกปืนแอนะล็อก L2/R2 จะมีค่าพักตอนปล่อยอยู่ที่ `-32768` ไม่ใช่ `0` ดังนั้นเมื่อเข้าโหมดรอรับปุ่ม ระบบต้องบันทึกค่าพักของทุกแกนและรอจนไม่มีปุ่มใดค้างอยู่ก่อนเริ่มดักจับ:
  - แกนปกติที่พักใกล้ศูนย์ (`|rest| < 12000`): จับเมื่อเบี่ยงออกจากศูนย์เกินเกณฑ์ (`max(deadzone_raw, 16384)`) เป็น `axis<A>:+` หรือ `axis<A>:-`
  - แกนไกปืนที่พักฝั่งลบสุด (`rest < -20000`): จับเฉพาะเมื่อกดดันค่าข้ามฝั่งบวก (`val > +8000`, ระยะขยับ `> 28000`) เป็น `axis<A>:+` เพื่อไม่ให้ลั่นผูกเองทันทีในจังหวะแรกและไม่ค้างตอนปล่อยมือ
- **Deadzone พร้อม Hysteresis:** ตั้งค่า `deadzone` แยกตามโปรไฟล์จอยได้ในช่วง `0.10–0.90` (ค่าเริ่มต้น `0.30`) โดยมีแถบ hysteresis ตอนปล่อย (เปิดสถานะเมื่อเกิน `deadzone` และปลดสถานะเมื่อต่ำกว่า `max(0.08, deadzone - 0.08)`) ป้องกันสัญญาณแอนะล็อกแกว่งปริ่มขอบแล้วรัวปุ่มประตูซ้ำ
- **Preset จอยมาตรฐานจาก `SDL_GameController`:** หาก `SDL_IsGameController` รู้จักจอยตัวนั้น สามารถดึง mapping มาตรฐานแปลงเป็น `JoyBinding` พื้นฐานได้ทันที (เดินซ้าย/ขวา = `DPAD` + `LEFTX`, ประตู = `A` / `B`, Start 1P = `Start`) โดย**ไม่ผูกปุ่มลัดหน้าต่าง** (`reset`, `next_scene`, `toggle_loop`, `quit`) อัตโนมัติเว้นแต่ผู้ใช้ตั้งเอง เพื่อป้องกันการเผลอกดออกหรือรีเซ็ตเกมระหว่างเล่น

### 3. สคีมาไฟล์คอนฟิก `joystick.ini` และการเขียนแบบ Atomic

ตัวอย่างโครงสร้างไฟล์ INI:

```ini
version = 1
preferred_guid = 030000005e0400008e02000010010000

[keyboard]
p1_left = Left, A, none
p1_right = Right, D, none
p1_button = Space, Z, LCtrl
start1 = 1, Enter, KPEnter
reset = R, none, none
next_scene = N, Tab, none
toggle_loop = L, none, none
quit = Esc, none, none

[profile.030000005e0400008e02000010010000]
name = Generic X-Box pad
deadzone = 0.30
p1_left = hat0:left, axis0:-
p1_right = hat0:right, axis0:+
p1_button = btn0, btn1
start1 = btn7, none
reset = none, none
next_scene = none, none
toggle_loop = none, none
quit = none, none
```

- **ลำดับการเลือกจอยเมื่อเสียบหลายตัว:**
  1. เลือกจอยที่ต่ออยู่ซึ่งตรงกับ `preferred_guid` ก่อน
  2. หากไม่อยู่ ให้เลือกจอยตัวแรกที่มีเซกชัน `[profile.<guid>]` ในไฟล์
  3. หากไม่มีโปรไฟล์ตรงเลยแต่ `SDL_IsGameController` รู้จัก ให้ใช้ preset เฉพาะปุ่มเล่นเกมในหน่วยความจำโดยไม่เขียนไฟล์ลงดิสก์เอง
- **ความปลอดภัยในการเขียนไฟล์:** โปรแกรม TUI เขียนลงไฟล์ชั่วคราว `<path>.tmp` แล้ว `rename` ทับแบบ atomic (สร้างโฟลเดอร์แม่ `$XDG_CONFIG_HOME/mappy` ให้อัตโนมัติถ้ายังไม่มี) ส่วนตัวเกม `reimpl/mappy` เปิดอ่านอย่างเดียวเสมอ
- **Keyboard bindings (เพิ่ม 2026-12-21):** ส่วน `[keyboard]` เก็บ SDL key names 3 ค่าต่อคำสั่ง (`none` เมื่อเว้นช่อง) ไฟล์เก่าที่ไม่มีส่วนนี้ใช้ค่าเริ่มต้นเดิมอัตโนมัติ การกดหลายคีย์ของคำสั่งเดียวกันทำงานแบบ Logical OR จึงปล่อยคีย์หนึ่งโดยที่อีกคีย์ยังกดค้างได้ถูกต้อง
- **การจับคีย์ใน TUI:** กด `Tab` สลับหน้า, `Enter` จับคีย์ช่องที่เลือก, `Delete` ล้าง, `P` คืนค่าเริ่มต้น และ `Ctrl+X` ยกเลิกการจับ โดย `Esc`, `Tab`, `Delete` และปุ่มลูกศรสามารถถูกผูกเป็นค่าได้ ตัวเกมโหมดหน้าต่างใช้ `KeyboardInput` อ่าน mapping เดียวกัน ส่วน `--headless` ไม่อ่าน config

### 4. การออกแบบหน้าจอและการใช้งาน TUI (`reimpl/control-setup`)

- **ส่วนหัวและตัวเลือกจอย:** แสดงพาธไฟล์คอนฟิก สถานะ `[ยังไม่บันทึก *]` / `[บันทึกแล้ว]` รายชื่อจอยที่พบ (`[1/N] ชื่อจอย + GUID + จำนวน Axes/Buttons/Hats`) สลับจอยด้วย `[` / `]` และรองรับ **Live Hotplug** (`SDL_JOYDEVICEADDED` / `SDL_JOYDEVICEREMOVED`) เสียบหรือถอดจอยระหว่างเปิด TUI ได้ทันทีโดยไม่ต้องปิดเปิดใหม่
- **ตารางตั้งค่า 8 คำสั่ง:** หน้า Joystick มี 2 ช่องต่อคำสั่งพร้อม Deadzone/Rumble ส่วนหน้า Keyboard มี 3 ช่องและใช้ `Tab` สลับหน้า:
  - แสดงชื่อคำสั่ง ช่องหลัก (Primary) ช่องรอง (Secondary) พร้อมชื่อปุ่มมาตรฐานกำกับถ้าทราบ (เช่น `btn0 (A)`)
  - แสดงป้ายเตือนทันทีกรณีผูกอินพุตเดียวกันซ้ำในโปรไฟล์เดียวกัน
  - คอลัมน์ **สถานะสด (`[●]` / `[ ]`)** ติดไฟทันทีเมื่อกดจอยทดสอบในหน้าเมนู
- **3 โหมดแก้ไขที่สะดวก:**
  1. กด `Enter` จับสัญญาณเฉพาะช่องที่เลือก (`Esc` ยกเลิก, `Delete`/`Backspace` ล้างช่องเป็น `none`)
  2. กด `W` เข้า **Quick Setup Wizard** ไล่ถามทีละปุ่มตามลำดับใช้งานจริง พร้อมจังหวะรอปล่อยปุ่มคั่นแต่ละขั้น (`Space`/`Tab` ข้ามปุ่มที่ไม่ใช้, `Esc` ออกจาก Wizard)
  3. กด `P` โหลดค่าเริ่มต้นจอยมาตรฐาน (`SDL_GameController` preset)
- **แผงมอนิเตอร์ค่าดิบด้านล่าง (Live Raw Monitor & Mini Preview):** แสดงหมายเลขปุ่มที่กดสด สถานะ Hat ค่าตัวเลขและกราฟแท่งของทุกแกนแอนะล็อก พร้อมภาพจำลองการตอบสนองของ Mappy แบบข้อความย่อๆ เพื่อช่วยวินิจฉัยจอยทุกรุ่นได้ในหน้าเดียว
- **คีย์ลัดใน TUI:**
  - `↑` / `↓` — เลือกแถวคำสั่ง หรือแถบ Deadzone
  - `←` / `→` — เลือกช่องผูก (หรือปรับค่า Deadzone ทีละ `0.05`)
  - `Tab` — สลับหน้า Keyboard / Joystick
  - `Enter` — เริ่มจับคีย์บอร์ดหรือสัญญาณจอยในช่องที่เลือก (`Ctrl+X` ยกเลิกการจับคีย์บอร์ด, `Esc` ยกเลิกการจับจอย)
  - `Delete` / `Backspace` — ล้างช่องที่เลือกเป็น `none`
  - `W` — เริ่ม Quick Setup Wizard
  - `P` — โหลด preset จอยมาตรฐาน (`SDL_GameController`)
  - `[` / `]` — สลับจอยสติ๊กเมื่อเชื่อมต่อหลายตัว
  - `S` — บันทึกไฟล์คอนฟิกลงดิสก์แบบ atomic
  - `Q` / `Esc` — ออกจากโปรแกรม (มีหน้าถามยืนยันหากยังมีค่าที่ยังไม่บันทึก)
- **ตัวเลือก CLI เสริมของ `reimpl/control-setup`:** `--help`, `--joystick-config <path>`, `--list-devices` (แสดงรายการจอยที่ SDL2 ตรวจพบพร้อม GUID และปิดตัวทันที), `--show-config` (พิมพ์คอนฟิกที่อ่านได้แล้วปิดตัวทันที)

### 5. การแยกส่วนจากโหมดทดสอบและกฎโค้ดสะอาด (`--clean-source-only`)

- **โหมด `--headless` ของ `reimpl/mappy` ต้องไม่แตะจอยสติ๊กและไม่อ่าน `joystick.ini` เด็ดขาด** เพื่อให้ `make test-intent` (57 เคส, `149,745` สเต็ป), `make test-attract`, `tools/pixel-diff.py` และ `tools/transition-matrix.py` คงความ deterministic 100% ไม่ว่าเครื่องจะมีจอยเสียบอยู่หรือไม่
- ในโหมดหน้าต่าง (`run_windowed()`) แยกตัวแปรสถานะคีย์บอร์ด (`kb_keys`) กับจอยสติ๊ก (`joy_keys`) แล้วรวมด้วย Logical OR ก่อนส่งเข้า `compute_step_events` และ `InputRecorder`:
  - ปล่อยปุ่มฝั่งหนึ่งแล้วจะไม่ไปตัดอีกฝั่งที่กำลังกดค้างอยู่
  - รองรับ `--record-input` บันทึกการเล่นจากจอยสติ๊กส่งเข้า `tools/replay-check.py` ได้ทันที
  - เมื่อจอยหลุด (`SDL_JOYDEVICEREMOVED`) ต้องล้าง `joy_keys` เป็นศูนย์ทันทีเพื่อกันตัวละครเดินค้าง
- **กฎคำต้องห้ามของ `tests/check_range_and_assets.py --clean-source-only`:** โค้ดและคอมเมนต์ทุกไฟล์ใน `reimpl/src/` ต้องไม่มีคำต้องห้ามของโปรเจกต์ (โดยเฉพาะคำที่เผลอเขียนได้ง่ายในบริบทจอย เช่น `arcade`, `mame`, `rom`, `ram`, `tile`, `palette`, `cpu`, `master`, `dip switch`, `power-on`, ชื่อตัวแปร `*_frames` หรือการระบุเวลาเป็น `N frames` — ให้ใช้คำว่า `cabinet` / `fightstick` / `game controls` และหน่วยเวลา `ms` หรือ `sec` เท่านั้น)

---

## โครงสร้างไฟล์ที่จะเพิ่มและแก้ไข

- **โมดูลใช้ร่วมกันระหว่างตัวเกมและตัวตั้งค่า (เพิ่มในเฟส 1):**
  - `reimpl/src/platform/joystick_config.hpp`
  - `reimpl/src/platform/joystick_config.cpp`
  - `reimpl/src/platform/joystick_input.hpp`
  - `reimpl/src/platform/joystick_input.cpp`
  - `reimpl/src/platform/keyboard_input.hpp` — แปลง SDL key events ตาม `[keyboard]` เป็น controls/shortcuts (เพิ่ม 2026-12-21)
  - `reimpl/src/platform/keyboard_input.cpp`
- **โมดูลเฉพาะของโปรแกรม TUI `reimpl/control-setup` (เพิ่มในเฟส 2):**
  - `reimpl/src/tui/terminal.hpp`
  - `reimpl/src/tui/terminal.cpp`
  - `reimpl/src/tui/setup_app.hpp`
  - `reimpl/src/tui/setup_app.cpp`
  - `reimpl/src/joy_setup_main.cpp`
- **ไฟล์เดิมที่จะแก้ไขและชุดทดสอบ (ทยอยทำในเฟส 1–4):**
  - `reimpl/Makefile` — เพิ่มเป้าหมายบิลด์ `reimpl/control-setup` คู่กับ `reimpl/mappy` (ลิงก์เฉพาะ `sdl2`)
  - `.gitignore` — เพิ่ม `/reimpl/control-setup`
  - `reimpl/src/app/cli_options.hpp`, `reimpl/src/app/cli_options.cpp` — เพิ่ม `--joystick-config <path>` และ `--no-joystick`
  - `reimpl/src/main.cpp` — เชื่อม `JoystickManager` เฉพาะใน `run_windowed()`
  - `tests/check_joystick_setup.py` — ชุดทดสอบอัตโนมัติ (parser/writer, resting-baseline capture, hysteresis, TUI state machine และ CLI)
  - `Makefile`, `reimpl/README.md`, `README.md` — เพิ่มด่านตรวจใน `test-intent` และอัปเดตคู่มือการใช้งาน

---

## การแบ่งงานออกเป็น 4 เฟส

### เฟส 1: สัญญาไฟล์คอนฟิก (`joystick.ini`) และชั้นอ่านจอยสติ๊กด้วย SDL2 ที่ใช้ร่วมกัน — เสร็จแล้ว (`16d821c`)

- **สิ่งที่ทำ:**
  1. สร้าง `reimpl/src/platform/joystick_config.{hpp,cpp}` สำหรับโครงสร้าง `JoyBinding`, `JoyProfile`, `JoystickConfig`, ตัวแปลงสตริง, ค่าพาธ XDG, การอ่าน/เขียน INI แบบ atomic และลำดับการเลือกโปรไฟล์ตาม `SDL_JoystickGUID`
  2. สร้าง `reimpl/src/platform/joystick_input.{hpp,cpp}` สำหรับ `JoystickManager` (hotplug, preset จาก `SDL_GameController`, deadzone + hysteresis, resting-baseline capture รองรับทั้งแกนพักใกล้ `0` และไกปืน `-32768`, และแปลงเป็น `ControlState` + ปุ่มลัด 4 คำสั่ง)
  3. สร้างชุดทดสอบ `tests/check_joystick_setup.py` ชุดแรก ตรวจ INI round-trip, atomic save, XDG path, multi-GUID profile, hysteresis และ resting-baseline capture โดยไม่พึ่งจอยจริง
- **เกณฑ์ตรวจจบเฟส 1:** ผ่านทั้งหมด (`make -j$(nproc) reimpl` 0 warnings, `check_range_and_assets.py --clean-source-only` 83 ไฟล์, `check_joystick_setup.py`)

### เฟส 2: โปรแกรมตั้งค่าจอยสติ๊กแบบ TUI แยกจากตัวเกม (`reimpl/control-setup`) — เสร็จแล้ว (`88239b0`)

- **สิ่งที่ทำ:**
  1. สร้าง `reimpl/src/tui/terminal.{hpp,cpp}` (RAII `termios`, `SIGWINCH`, `poll()`, Alternate Screen ANSI/UTF-8 พร้อมตัวคำนวณความกว้างอักขระภาษาไทย)
  2. สร้าง `reimpl/src/tui/setup_app.{hpp,cpp}` (ตาราง 10 คำสั่ง × 2 ช่องกว้าง 22 คอลัมน์ไม่ตัดชื่อปุ่ม, Deadzone, สถานะสด, ป้ายเตือนปุ่มซ้ำ `[!ซ้ำ]`, Single Capture, Quick Setup Wizard `W`, Preset `P`, Live Raw Monitor & Mini Preview, หน้าถามยืนยันเมื่อมีค่าที่ยังไม่บันทึก)
  3. สร้าง `reimpl/src/joy_setup_main.cpp` (รองรับ `--help`, `--joystick-config <path>`, `--list-devices`, `--show-config`, `--dump-screen`, Live Hotplug และไม่เปิด `SDL_INIT_VIDEO`)
  4. อัปเดต `reimpl/Makefile` และ `.gitignore` ให้ `make reimpl` สร้างทั้ง `reimpl/mappy` และ `reimpl/control-setup` (ลิงก์เฉพาะ `sdl2`)
  5. ขยาย `tests/check_joystick_setup.py` ทดสอบ State Machine ของ TUI ทุกโหมด, CLI (`--list-devices`, `--show-config`, `--dump-screen`, malformed INI, non-TTY) และเซสชัน `pty.openpty()` จริงที่แก้ค่า deadzone แล้วบันทึกแบบ atomic
- **เกณฑ์ตรวจจบเฟส 2:** บิลด์ผ่านทั้ง 2 ไบนารี (`0` warnings), เทสต์อัตโนมัติผ่านครบ และตรวจ `--list-devices` / `--dump-screen` กับ `Generic X-Box pad` จริงแล้ว (รอเจ้าของงานทดลองกดใช้งานจริงในเทอร์มินัล)

### เฟส 3: เชื่อมระบบจอยสติ๊กเข้ากับโหมดหน้าต่างของตัวเกม (`reimpl/mappy`) — เสร็จแล้ว (`9ae99d6`)

- **สิ่งที่ทำ:**
  1. เพิ่ม `combine_control_states()` ใน `reimpl/src/core/control_events.hpp` และเพิ่ม `--joystick-config <path>` กับ `--no-joystick` ใน `reimpl/src/app/cli_options.{hpp,cpp}`
  2. เชื่อม `JoystickManager` เข้า `run_windowed()` ใน `reimpl/src/main.cpp` แบบแยก `kb_keys` OR `joy_keys` รองรับ `--record-input`, ปุ่มลัด 4 คำสั่ง และล้าง `joy_keys` / `prev_shortcuts` ทันทีเมื่อจอยหลุดหรือเปลี่ยนอุปกรณ์
  3. ยืนยันว่า `run_headless()` ไม่แตะจอยสติ๊กและไม่อ่าน `joystick.ini` (เพิ่มเทสต์ตรวจ JSONL `--trace-intent` ตรงกันทุกไบต์ใน `tests/check_joystick_setup.py`)
- **เกณฑ์ตรวจจบเฟส 3:** บิลด์ผ่าน 0 warnings, `check_range_and_assets.py --clean-source-only` (88 ไฟล์), `check_joystick_setup.py`, และ `check_trace_state.py` ผ่านทั้งหมด (รอเจ้าของงานทดลองเล่นจริงด้วยจอยสติ๊กในโหมดหน้าต่าง)

### เฟส 4: ผนวกเข้าชุดตรวจมาตรฐาน (`make test-intent`) และอัปเดตเอกสารคู่มือ — เสร็จแล้ว

- **สิ่งที่ทำ:**
  1. เพิ่ม `python3 tests/check_joystick_setup.py` เข้าเป้าหมาย `test-intent` ใน `Makefile`
  2. อัปเดตคู่มือภาษาไทยใน [reimpl/README.md](../reimpl/README.md) (วิธีบิลด์ รัน `./reimpl/control-setup` และตัวเลือก `--joystick-config` / `--no-joystick`) และตารางคำสั่งใน [README.md](../README.md)
- **เกณฑ์ตรวจจบเฟส 4:**
  - `make test-intent`: ผ่านครบทุกด่าน (`exit 0`, `88` ไฟล์สะอาด, `check_joystick_setup.py` ผ่าน, `check_trace_state.py` ผ่าน, `81/81`, `30/30`, `63/63`, `0` violations จาก 56 เคส, `check_intent_baseline.py` ผ่าน, `Verified 57/57 intent baselines (149745 steps)`)
  - `SDL_JOYSTICK_DEVICE=/dev/null python3 tests/check_joystick_setup.py`: ผ่านครบทั้งหมด

## ส่วนต่อยอดหลังจบแผน (2026-12-20)

- **เปิดแป้น D-Pad ซ้าย/ขวาอัตโนมัติ (`a63cfb3`):** ทำงานได้ทันทีโดยไม่ต้องตั้งค่าใน `joystick.ini` (เว้นแต่ตั้งใจ remap ปุ่ม D-Pad ไปเป็นคำสั่งอื่นเอง)
- **ระบบสั่นจอยสติ๊ก (Controller Rumble):** แยกช่องทาง `drain_rumble()` จาก `drain_sfx()` และไม่กระทบ `--trace-intent` โดยใช้ความแรงเดียวกันทุกเหตุการณ์ตามที่เจ้าของงานปรับเลือก (`low=56%`, `high=70%`, `115 ms` / `36700`, `45875`):
  - เด้งแทรมโปลีน (ทั้งฉากปกติและรอบโบนัส รวมถึงจังหวะแทรมโปลีนแดงขาด / ร่วงทะลุ)
  - ประตูฟาดใส่ตัว Mappy (`DoorKnockback`)
  - ไม่สั่นในโหมด Attract/Demo, เก็บค่า `rumble = on|off` ต่อโปรไฟล์ใน `joystick.ini` (ค่าเริ่มต้น `on`) และเพิ่มแถวเปิด/ปิด Rumble กับปุ่มทดสอบสั่น `T` ใน `reimpl/control-setup`
