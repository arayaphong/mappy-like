# แผนใช้ MAME เป็น master และย้ายโค้ดของโปรเจกต์ไปฝั่ง Native

แผนนี้ครอบคลุมระยะ 1 และต้นระยะ 2 ของ [roadmap](roadmap.md) ยังไม่มีการแก้โค้ดในขั้นนี้ งานแต่ละข้อด้านล่างเริ่มเมื่อแผนได้รับการยืนยัน

## บทบาทใหม่

| บทบาท | เดิม | ใหม่ |
| --- | --- | --- |
| **Master** (ผลอ้างอิง) | emulator ของโปรเจกต์ใน `src/legacy/` | **MAME** build จากซอร์สใน `third_party/mame` รันไดรเวอร์ `mappy` แบบ headless และส่งผลรายเฟรมผ่านสคริปต์ Lua |
| **Native** (สิ่งที่ถูกทดสอบ) | เกมที่จะเขียนใหม่ทั้งหมด | **โค้ด C++ ของโปรเจกต์ทั้งหมด** ตอนนี้คือ emulator ที่ย้ายมาจาก `src/legacy/` ต่อไปคือ Mappy ที่เขียนใหม่ ซึ่งใช้ตัวเปรียบเทียบและจุดตรวจชุดเดียวกัน |
| `third_party/` | เก็บ `MAME-NOTICE.md` และ MC6809 core ที่ดึงมาตอน build | เก็บ git worktree ของ MAME (`third_party/mame`) พร้อมไฟล์ระบุ revision และ notice ตัว worktree ไม่เข้า Git ของโปรเจกต์ |

คำว่า "Legacy" จะเลิกใช้ในโค้ดและเอกสาร เพื่อไม่ให้สับสนระหว่าง emulator ของเรากับ MAME

## ข้อเท็จจริงจาก MAME ที่ตรวจแล้ว

ตรวจจาก branch `master` ของ [mamedev/mame](https://github.com/mamedev/mame) เมื่อ 2026-11-30 release ล่าสุดคือ `mame0289` ทุกข้อต้องตรวจซ้ำกับ revision ที่ตรึงไว้ในงาน M1

| เรื่อง | สิ่งที่พบ | ใช้ในแผนอย่างไร |
| --- | --- | --- |
| ไดรเวอร์ | `GAME( 1983, mappy, ... ROT90, "Namco", "Mappy (US)")` ใน `src/mame/namco/mappy.cpp` | build เฉพาะไดรเวอร์นี้ด้วย `SOURCES=src/mame/namco/mappy.cpp` |
| จอ | `set_raw(MASTER_CLOCK/3, HTOTAL 384, HBEND 0, HBSTART 288, VTOTAL 264, VBEND 0, VBSTART 224)` | เฟรมละ 384 × 264 พิกเซลคล็อกที่ 6.144 MHz = 16.5 ms เท่ากับนาฬิกา 25,344 tick ของเรา และ VBlank เริ่มที่บรรทัด 224 ตรงกับ tick 21,504 ของเรา |
| ภาพจาก Lua | `screen:pixels()` คืนพิกเซลในพื้นที่มองเห็นเป็น 32 บิตแบบ host-endian เรียงแถวจากบนลงล่าง พร้อมความกว้างและสูง | ใช้เป็น raster ของ master ตรวจใน M2 แล้วว่าเป็นภาพก่อนหมุน 288 × 224 และ alpha เป็น 0xFF ทุกพิกเซล แต่ ณ callback จบเฟรมจะได้ภาพของ VBlank ก่อนหน้า (ดูผล M2) |
| จังหวะเฟรม | `emu.add_machine_frame_notifier(callback)` เรียกตอนเริ่ม VBlank ของแต่ละเฟรม `screen.frame_number` เพิ่มทีละหนึ่ง (ใน `mame0289` เป็น method เรียกด้วย `screen:frame_number()` ส่วนเอกสารบน master เขียนเป็น property) | เขียน record หนึ่งชุดต่อเฟรม ต้องตรวจว่าภาพที่ได้ ณ จุดนั้นคือภาพของ VBlank เฟรมเดียวกับของเรา |
| เสียง | ชิป `NAMCO_15XX` ที่ `MASTER_CLOCK/768` = 24 kHz สร้างสตรีมภายในที่ 192 kHz (`INTERNAL_RATE`) เสียงเข้าสตรีมผ่าน `add_int(..., MIX_RES)` | 192 kHz × 16.5 ms = 3,168 ตัวอย่างต่อเฟรม เป็น 4 เท่าของ 792 พอดี ส่วน emulator ของเราก็รวม 4 ขั้นภายในต่อหนึ่งตัวอย่างที่ 48 kHz |
| เสียงจาก Lua | `emu.register_sound_update(callback)` รับตัวอย่างของอุปกรณ์ที่ตั้ง `sound.hook = true` เป็นค่า −1..1 แยกตามช่อง | ดึงเสียงของ 15XX ก่อน resample ไปยังเอาต์พุตของเครื่อง ต้องตรวจว่าคูณกลับเป็นจำนวนเต็มได้ตรงทุกค่า |
| แทรกการแก้ | `space:write_u8(addr, val)` เขียนหน่วยความจำ, `field:set_value(v)` สั่งปุ่ม, `machine:exit()` จบการรัน | ใช้แทรกการแก้ใน MAME ชุดที่สองแทนการแก้ใน emulator ของเรา |

## โครงสร้างหลังปรับ

```
third_party/
├── MAME-NOTICE.md
├── mame.revision            ระบุ tag หรือ commit ของ MAME ที่ใช้ (เข้า Git)
├── mame.git/                repository แบบ bare ที่ใช้สร้าง worktree (ไม่เข้า Git)
└── mame/                    git worktree ของ MAME และ build output ของมัน (ไม่เข้า Git)
src/
├── native/                  โค้ดทั้งหมดที่เคยอยู่ใน src/legacy/ และ frame_output.*
└── shared/                  assets
tools/
├── mame/trace.lua           สคริปต์ Lua สำหรับส่งผลและแทรกการแก้ใน MAME
├── av_trace.py              ตัวอ่าน trace ของ MAME และ Native
└── compare_av.py            ตัวเปรียบเทียบ (master = MAME, ฝั่งขวา = MAME หรือ Native)
tests/                       ชุดทดสอบเดิมที่ปรับบทบาท และชุดทดสอบใหม่ของ MAME
```

ไฟล์ที่ตอนนี้อยู่ใน `src/legacy/` จะย้ายด้วย `git mv` โดยไม่แก้พฤติกรรม `build/mappy` ยังเป็นตัวเล่นเกมของโปรเจกต์ ส่วน `legacy-inject` เปลี่ยนชื่อเป็น `native-inject` และยังใช้ทดสอบเส้นทาง Native ได้

## การตรึง revision ของ MAME

ผลอ้างอิงทุกค่า เช่น SHA-256 และจุดตรวจ ขึ้นกับรุ่นของ MAME จึงควรตรึงไว้ที่ release tag หนึ่งตัว ตอนเริ่มจะใช้ `mame0289` บันทึกไว้ใน `third_party/mame.revision` ไฟล์เดียว การเลื่อนรุ่นทำได้เมื่อต้องการ แต่ต้องวัดผลอ้างอิงใหม่และบันทึกความต่างไว้ในรายงาน

- สร้าง worktree: `git clone --bare --depth 1 --branch <tag> https://github.com/mamedev/mame.git third_party/mame.git` แล้วตามด้วย `git -C third_party/mame.git worktree add ../mame <tag>`
- `.gitignore` เพิ่ม `/third_party/mame/` และ `/third_party/mame.git/` และลบ `/mame/` เดิม
- MAME โดยรวมใช้สัญญาอนุญาต GPL-2.0-or-later ซอร์สและ binary ของ MAME อยู่นอก Git ของโปรเจกต์ ใช้เป็นเครื่องมืออ้างอิงในเครื่องทดสอบเท่านั้น ส่วนสคริปต์ Lua เป็นของโปรเจกต์ ให้ปรับ `MAME-NOTICE.md` ตามนี้

## จุดวัดร่วม

| สัญญาณ | Master (MAME) | Native |
| --- | --- | --- |
| เฟรม | callback จบเฟรมครั้งที่ `f` นับจาก cold boot | เฟรม `f` จาก cold boot |
| เวลา | เวลาเสมือนของ MAME (`attotime`) แปลงเป็น tick 1.536 MHz | tick จากนาฬิกาของตัวเอง |
| ภาพ | `screen:pixels()` 288 × 224 ก่อนหมุน | raster ก่อนหมุน `0xAARRGGBB` |
| เสียง | สตรีม 15XX ที่ 192 kHz 3,168 ตัวอย่างต่อเฟรม ก่อน resample | จะกำหนดในงาน M3: ให้ Native ส่งสตรีมที่ 192 kHz เทียบตรงตัว หรือรวมทีละ 4 ตัวอย่างเป็น 48 kHz ทั้งสองฝั่ง |

**ภาพต้องตรงทุกพิกเซลก่อน** เสียงเป็นเกณฑ์รองตามที่ตกลงกันไว้ ให้รายงานผลเสียงแยกจากภาพ และกำหนดเกณฑ์เสียงหลังจากวัดจริงในงาน M3

รูปแบบ trace จะขยายจาก `MPNF` เวอร์ชัน 1 เป็นเวอร์ชัน 2 ที่ header ระบุอัตราและจำนวนตัวอย่างเสียงต่อเฟรม MAME (ผ่าน Lua) และ Native ใช้รูปแบบเดียวกัน ตัวอ่านจึงตรวจเลขเฟรมและ tick ได้ทั้งสองฝั่ง

## งานและเกณฑ์ผ่าน

| งาน | สิ่งที่ต้องทำ | เกณฑ์ผ่าน |
| --- | --- | --- |
| M1 เตรียม MAME **(เสร็จ 2026-11-30)** | สร้าง worktree ตาม revision ที่ตรึง ติดตั้ง dependency ที่ build ต้องใช้ แล้ว build เฉพาะไดรเวอร์ `mappy` เช่น `make SUBTARGET=mappy SOURCES=src/mame/namco/mappy.cpp TOOLS=0` (ต้องยืนยัน flag จริงกับ revision ที่ใช้) | รันแบบ headless จาก `mappy.zip` จน `machine:exit()` ได้ บันทึกคำสั่ง build, เวลา, พื้นที่ดิสก์ และ SHA-256 ของ binary |
| M2 ภาพจาก MAME **(เสร็จ 2026-11-30)** | เขียน `tools/mame/trace.lua` รับค่าผ่านตัวแปรสภาพแวดล้อม (จำนวนเฟรม, ปลายทางเขียน trace) เขียน record ต่อเฟรมลง FIFO ที่ตัวเปรียบเทียบสร้าง รันด้วยไดเรกทอรี cfg และ nvram ว่างทุกครั้ง เพื่อให้เป็น cold boot ที่ค่า DIP เป็นค่าเริ่มต้น | ยืนยันว่าภาพเป็น 288 × 224 ก่อนหมุน, ค่า alpha และว่าภาพยังวาดเมื่อใช้ `-video none` (ถ้าไม่วาด ให้หาตัวเลือกอื่นที่ยังไม่ต้องมีจอ) ยืนยันการจับคู่เฟรม 0 และ tick VBlank MAME สองโปรเซสต้องให้ภาพตรงกันครบ 7,800 เฟรม แล้วบันทึก SHA-256 ภาพและจุดตรวจใหม่ (เฟรมที่จอดำ, ไตเติล, แนะนำตัวละคร, สาธิต, TOP 5) |
| M3 เสียงจาก MAME | ตั้ง `sound.hook` ให้ 15XX แล้วเก็บตัวอย่างจาก `register_sound_update` ตัดเป็นช่วงต่อเฟรม | ยืนยันอัตรา 192 kHz และ 3,168 ตัวอย่างต่อเฟรม แปลงกลับเป็นจำนวนเต็มได้ตรงทุกค่า MAME สองโปรเซสให้เสียงตรงกัน บันทึก SHA-256 เสียงและเสียงแรกที่ไม่เป็นศูนย์ แล้วเลือกจุดเทียบเสียงกับ Native |
| M4 ย้ายโค้ดไป Native | `git mv src/legacy/* src/native/` ปรับ include, Makefile และชื่อ (`legacy-inject` → `native-inject`, คลาส `LegacyTrace` → ตัวอ่าน Native) ปรับ README | ไม่เปลี่ยนพฤติกรรม ผลของ `build/mappy` เท่ากับก่อนย้าย (stdout `736da6c0…` ภาพ `9253a080…` PCM `ec82e52a…`) ค่าเหล่านี้กลายเป็นค่าตรวจถดถอยของ Native ไม่ใช่ค่าอ้างอิงของเกมอีกต่อไป ชุดทดสอบเดิมผ่านทั้งหมด |
| M5 ตัวเปรียบเทียบกับ master | ตัวอ่าน trace ของ MAME และ `compare_av.py` ที่ใช้ MAME เป็นฝั่งซ้าย ทำข้อ 1.1–1.3 ใหม่โดยใช้ MAME สองโปรเซส ฝั่งขวาแทรกการแก้ผ่าน Lua ได้แก่ เขียน Video RAM, sprite RAM, รีจิสเตอร์เสียง และ Work RAM ที่ขอบเฟรม, กดเหรียญ, แก้ภาพหรือเสียงของหนึ่งเฟรม, ตัดหรือเพิ่ม record, เลขเฟรมหรือ tick ผิด และออกด้วยสถานะผิดพลาด | เกณฑ์เดิมของข้อ 1.1–1.3 แต่ค่าอ้างอิงเป็นของ MAME ไม่มีจุดต่างก่อนจุดที่แทรก exit code 0/1/2 ตามกติกาเดิม |
| M6 Native เทียบ MAME | ให้ `build/mappy` ส่ง trace รูปแบบเวอร์ชัน 2 (`--trace-av`) แล้วรัน `compare_av.py` เทียบกับ MAME | ได้รายงานจุดต่างแรกที่ตรวจซ้ำได้ ถ้าไม่ตรงทั้งหมด จะเป็นจุดเริ่มงานแก้ Native ตามจุดตรวจสะสมในแผน [Native](native-cpp-idle-av-plan.md) |

## ผลงานที่เสร็จแล้ว

### M1 เตรียม MAME (เสร็จ 2026-11-30)

| รายการ | ผล |
| --- | --- |
| revision | `mame0289` = `f34f02505e32c1993c6a782b6814232cbfc74e36` (2026-07-30) บันทึกใน `third_party/mame.revision` |
| worktree | bare clone แบบ `--depth 1` ที่ `third_party/mame.git` 212 MB และ worktree ที่ `third_party/mame` 935 MB ทั้งสองอยู่ใน `.gitignore` |
| คำสั่ง | `make mame` สร้าง clone และ worktree เมื่อยังไม่มี ตรวจว่า HEAD ตรงกับ commit ที่ตรึง แล้ว build ด้วย `SUBTARGET=mappy SOURCES=src/mame/namco/mappy.cpp TOOLS=0 USE_QTDEBUG=0 NO_USE_PORTAUDIO=1 NO_USE_PULSEAUDIO=1 NO_USE_PIPEWIRE=1 NO_USE_MIDI=1` |
| เครื่องที่ build | Ubuntu 24.04 x86-64, 4 CPU, RAM 15 GB, g++ 13.3, GNU Make 4.3, Python 3.13 |
| dependency | `apt-get install libsdl2-dev libsdl2-ttf-dev libasound2-dev libxinerama-dev libxi-dev libxrandr-dev libgl-dev libfontconfig-dev` (release นี้ใช้ SDL2 เป็นค่าเริ่มต้น) |
| เวลาและพื้นที่ | build ด้วย `-j4` ใช้ 458 วินาที โฟลเดอร์ `build/` ของ MAME 584 MB รวม worktree 1.6 GB |
| binary | `third_party/mame/mappy` 70,240,128 ไบต์ SHA-256 `1936a8afa0a11a4bdaeefe238118249b936fca0c9a7c584a52f3149981371328` ค่านี้ขึ้นกับคอมไพเลอร์ จึงใช้ยืนยันเฉพาะ build นี้ |
| ROM | CRC ของทั้ง 11 ไฟล์ใน `mappy.zip` ตรงกับ `ROM_START( mappy )` ของ MAME |

ทดสอบด้วย [`tools/mame/smoke.lua`](../tools/mame/smoke.lua) ซึ่งนับ callback จบเฟรม รายงานจอ แล้วเรียก `machine:exit()` ทุกครั้งใช้ไดเรกทอรีชั่วคราวใหม่เป็น home, cfg และ nvram

```bash
T=$(mktemp -d)
MAPPY_FRAMES=7800 timeout -s KILL 300 third_party/mame/mappy mappy -rompath . \
    -video none -sound none -nothrottle -skip_gameinfo -noreadconfig \
    -homepath $T -cfg_directory $T/cfg -nvram_directory $T/nvram \
    -autoboot_script tools/mame/smoke.lua
```

| จำนวนเฟรม | ผลที่พิมพ์ | เวลาจริง | สถานะออก |
| ---: | --- | ---: | ---: |
| 60 | `screen frame_number 59, 288x224 pixels, time 0.990000000 s` | 0.045 วินาที | 0 |
| 7,800 | `screen frame_number 7799, 288x224 pixels, time 128.699999999 s` | 2.2 วินาที | 0 |

ตรวจ `make mame` เพิ่ม: บน worktree ที่ build แล้วผ่านภายใน 0.7 วินาทีโดย binary ไม่เปลี่ยน, สร้าง clone และ worktree ใหม่ในโฟลเดอร์ว่างได้ HEAD เป็น `f34f0250` และปฏิเสธเมื่อ commit ไม่ตรง (สถานะ 2) ส่วนการ build จากศูนย์ใช้ flag ชุดเดียวกับ `make mame` แต่สั่งผ่าน `make -C third_party/mame` โดยตรง

ข้อสังเกตสำหรับ M2

- callback ครั้งที่ `n` เกิดที่เวลาเสมือน `n × 16.5 ms` และ `frame_number` เป็น `n − 1` ภาพที่ได้ ณ จุดนั้นเป็นของเฟรมใดเมื่อเทียบกับเฟรม 0 ของ Native ยังต้องตรวจใน M2 (ตรวจแล้ว: ภาพนั้นเป็นของ VBlank ก่อนหน้า ดูผล M2)
- พื้นที่มองเห็นจาก `screen:pixels()` เป็น 288 × 224 ยังไม่ได้ตรวจทิศภาพและค่าพิกเซล (ตรวจแล้วใน M2)
- error ใน callback ของ Lua ไม่หยุด MAME สคริปต์จะพิมพ์ error ทุกเฟรมและรันต่อไม่จบ และ MAME ไม่ออกเมื่อได้ SIGTERM ในสภาพนั้น สคริปต์จึงต้องเรียก `machine:exit()` แม้เกิด error และตัวเรียกควรใช้ `timeout -s KILL`
- MAME เขียน `cfg/mappy.cfg` ตอนออกแม้ใช้ `-noreadconfig` จึงต้องใช้ไดเรกทอรีใหม่ทุกรอบเพื่อให้เป็น cold boot ที่ค่าเริ่มต้นเสมอ

### M2 ภาพจาก MAME (เสร็จ 2026-11-30)

[`tools/mame/trace.lua`](../tools/mame/trace.lua) รับ `MAPPY_FRAMES` และ `MAPPY_TRACE` ผ่านตัวแปรสภาพแวดล้อม แล้วเขียน record `MPNF` เวอร์ชัน 2 ทีละเฟรม ตัวอ่าน `MameTrace` ใน [`tools/av_trace.py`](../tools/av_trace.py) สร้าง FIFO และไดเรกทอรีชั่วคราวใหม่ให้ home, cfg และ nvram ทุกครั้ง เปิด MAME แล้วอ่านแบบสตรีม หยุด MAME ด้วย SIGKILL ส่วนชุดทดสอบอยู่ที่ [`tests/check_mame_trace.py`](../tests/check_mame_trace.py) ใช้เวลารันราว 27 วินาที

รูปแบบ `MPNF` เวอร์ชัน 2 เป็น little-endian ทุกค่า

| ส่วน | ขนาด | เนื้อหา |
| --- | ---: | --- |
| header | 40 ไบต์ | magic `MPNF`, u32 เวอร์ชัน 2, u64 เฟรม, u64 tick ของ raster, u64 tick ของตัวอย่างเสียงแรก, u32 อัตราเสียง (Hz), u32 จำนวนตัวอย่างในเฟรม |
| raster | 258,048 ไบต์ | 288 × 224 พิกเซล `0xAARRGGBB` ก่อนหมุน เรียงแถวจากบนลงล่าง |
| PCM | 2 × จำนวนตัวอย่าง | signed 16 บิต ใน M2 MAME ยังเขียนอัตรา 0 และ 0 ตัวอย่าง จะกำหนดค่าจริงในงาน M3 |

| เรื่องที่ตรวจ | ผล |
| --- | --- |
| ขนาดและทิศภาพ | `screen:pixels()` คืน 288 × 224 ซึ่งเป็นภาพก่อนหมุน เมื่อหมุนภาพ 270° (`ROTATE_270` ของ Pillow) จะตรงกับ snapshot ขนาด 224 × 288 ของ MAME ทุกไบต์ |
| alpha | 0xFF ทุกพิกเซลทั้ง 7,800 เฟรม เท่ากับฝั่ง Native |
| `-video none` | ยังวาดภาพทุกเฟรม เพราะ MAME ยังมี render target ที่มองเห็นจออยู่หนึ่งตัว (`is_live` เป็นจริง) ไม่ต้องใช้ตัวเลือกอื่น |
| ภาพ ณ callback | callback จบเฟรมทำงานหลัง MAME วาดภาพและสลับ bitmap สองชุดของจอแล้ว `pixels()` ใน callback ของ VBlank n จึงได้ภาพของ VBlank n − 1 ตรวจกับ snapshot ซึ่งใช้ภาพที่เพิ่งวาด ช่วงเฟรม 600–998: snapshot ของ callback n เท่ากับ `pixels()` ของ callback n + 1 ครบ 399 เฟรม ส่วน 20 เฟรมที่ภาพเปลี่ยนจากเฟรมก่อนนั้นไม่เท่ากับ `pixels()` ของ callback n เลย สคริปต์จึงเขียนภาพของ VBlank n ตอน callback n + 1 และรันเกินหนึ่งเฟรม การสลับนี้เกิดทุกเฟรมเมื่อไม่ข้ามเฟรม (frameskip 0) และภาพถูกวาดทุกเฟรม |
| เวลาของ VBlank | เวลา 0 ของ MAME อยู่ที่ต้น VBlank (ตอน callback `time_until_vblank_start` เท่ากับหนึ่งเฟรมเต็ม) VBlank n จึงอยู่ที่ tick 25,344 (n + 1) ส่วนของ Native อยู่ที่ 25,344 n + 21,504 สองฝั่งต่างกัน 3,840 tick (40 บรรทัด) เมื่อนับจากการเปิดเครื่อง |
| คาบเฟรม | MAME ตัดคาบพิกเซลให้เป็นจำนวนเต็มของ attosecond คาบเฟรมจึงเป็น 16.499999999932416 ms ถ้าแปลงเวลาเป็น tick ด้วยการปัดเศษ ค่าจะคลาดราว 0.8 tick ที่เฟรม 7,800 สคริปต์จึงตรวจว่าเวลาเท่ากับ (n + 1) × `refresh_attoseconds` พอดี และ `frame_number` เท่ากับ n แล้วจึงเขียน tick เป็น 25,344 (n + 1) |
| การจับคู่เฟรม 0 | VBlank n ของ MAME คู่กับเฟรม n ของ Native โดยไม่ต้องเลื่อนเฟรม ภาพตรงกัน 7,710 จาก 7,800 เฟรม และภาพของจุดตรวจทุกภาพปรากฏครั้งแรกที่เฟรมเดียวกันทั้งสองฝั่ง ตัวอ่านไม่เลื่อนเฟรมเอง |
| MAME สองโปรเซส | ภาพตรงกันครบ 7,800 เฟรม (503,193,600 พิกเซล) SHA-256 ของภาพ `cacafbe08955c51bbec008d748f9928145367e6ecdc6e268ddf6698a08ade298` หน่วยความจำของตัวเปรียบเทียบเพิ่ม 120 KiB เมื่อเทียบกับการรัน 60 เฟรม |
| ความผิดพลาด | trace สั้นกว่า ยาวกว่า และสคริปต์ล้มเหลว (สถานะ 3) รายงานเป็น `TraceError` ทุกกรณี |

จุดตรวจจาก MAME ตัวเลขคือเฟรมแรกที่เห็นภาพนั้น SHA-256 ของแต่ละเฟรมอยู่ใน `tests/check_mame_trace.py`

| ภาพ | เฟรม | SHA-256 ของ raster |
| --- | ---: | --- |
| เฟรมแรก | 0 | `03cf64b4…3d01e07` |
| จอดำ (ทุกพิกเซล `0xFF000000`) | 287–409 | `36f99c0b…b5fe1ec` |
| ไตเติล | 834 | `429c5375…e3e7135c` |
| แนะนำตัวละคร | 1,536 | `3c5da194…60592a96` |
| สาธิตวิธีเล่น | 2,160 | `d729ce8a…28ade122` |
| ฉากเล่นสาธิต | 3,720 | `67a5c7fd…215274d7` |
| ตาราง TOP 5 | 5,759 | `7d993e77…6d922c67` |
| กลับมาเห็นไตเติล | 6,344 | `4cca7b9e…3167f152` |
| เฟรมสุดท้าย | 7,799 | `594b2348…ab4d8a09` |

ภาพที่ต่างจาก Native (`build/mappy` ที่ revision นี้) มี 90 เฟรม ข้อมูลนี้ใช้เป็นจุดเริ่มงาน M6 ยังไม่ได้แก้

- เฟรม 13–281: ต่างเป็นแถบแนวนอนครั้งละ 1–2 เฟรม ทุกประมาณ 8–9 เฟรม ระหว่างช่วงบูต สอดคล้องกับเวลาเริ่มต้นที่ต่างกัน 40 บรรทัด ซึ่งทำให้การเขียน Video RAM ไปตกคนละช่วงของการวาดจอ
- เฟรม 410: MAME ออกจากจอดำเร็วกว่า Native หนึ่งเฟรม (จอดำของ Native คือ 287–410)
- เฟรม 453, 470, 487, 504, 521, 538, 555, 572, 632, 649, 666 และ 3,640: ต่างเฉพาะบริเวณเล็กๆ บริเวณเดียว ฝั่ง MAME วาดตัวละครหรือ tile ก่อนหนึ่งเฟรม

## ประเด็นที่ยังต้องตัดสินหรือตรวจ

1. **จังหวะการแทรกกลางเฟรม** Lua ได้สัญญาณตอนจบเฟรม การเขียนหน่วยความจำจึงทำได้แน่นอนที่ขอบเฟรม การแทรก ณ tick ใดๆ ต้องอาศัย debugger ของ MAME (ต้องรันด้วย `-debug`) หรือตัวจับเวลาที่ละเอียดพอ ถ้าทำไม่ได้แม่นยำ ให้ทดสอบการแทรกกลางเฟรมกับ `native-inject` แทน
2. **การจับคู่เฟรม 0** (ตัดสินใน M2) VBlank n ของ MAME คู่กับเฟรม n ของ Native header ของ MAME บอก tick 25,344 (n + 1) และตัวอ่านตรวจค่านี้ ส่วน Native เริ่มที่ 25,344 n + 21,504 ความต่างของจังหวะเริ่มต้นนี้เป็นงานของ Native ใน M6
3. **ค่าเริ่มต้นของ RAM** MAME และ emulator ของเราอาจเริ่ม RAM ด้วยค่าต่างกัน ภาพขยะช่วง self-test จะเห็นผลนี้ก่อน
4. **dependency และเวลา build** แม้ build ไดรเวอร์เดียว MAME ยังต้องคอมไพล์ส่วนกลางของ emulator และ 3rdparty ทั้งหมด ต้องวัดเวลาและพื้นที่ในงาน M1 และตรวจว่าเครื่องทดสอบมีไลบรารีที่ต้องใช้ เช่น SDL2 และ fontconfig
5. **งานที่ทำไปแล้ว** ตัวเปรียบเทียบ, รูปแบบ `MPNF`, `TraceWriter`, ตัวสร้างเฟรมสังเคราะห์ และกลไกแทรกการแก้ใน `machine.cpp` ยังใช้ต่อได้ แต่ชุดทดสอบข้อ 1.1–1.3 ที่ใช้ emulator ของเราเป็นฝั่งอ้างอิง จะลดบทบาทเป็นการตรวจถดถอยของ Native หลังงาน M5 เสร็จ
