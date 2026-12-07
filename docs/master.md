# MAME master

MAME คือ master ของโปรเจกต์ เป็นแหล่งความจริงของพฤติกรรมเกมที่ `reimpl/` ยึดตาม (ดู [roadmap](roadmap.md)) เอกสารนี้รวมวิธี build, ข้อเท็จจริงที่ตรวจแล้ว, รูปแบบ trace, ค่าอ้างอิง และเครื่องมือที่ใช้กับ master

## Build

| รายการ | ค่า |
| --- | --- |
| revision | `mame0289` = `f34f02505e32c1993c6a782b6814232cbfc74e36` (2026-07-30) บันทึกใน `third_party/mame.revision` ค่าอ้างอิงทุกค่าขึ้นกับ revision นี้ ถ้าเลื่อนรุ่นต้องวัดใหม่และบันทึกความต่าง |
| คำสั่ง | `make mame` สร้าง bare clone แบบ `--depth 1` ที่ `third_party/mame.git` และ worktree ที่ `third_party/mame` เมื่อยังไม่มี ตรวจว่า HEAD ตรงกับ commit ที่ตรึง (ไม่ตรงคืนสถานะ 2) แล้ว build ด้วย `SUBTARGET=mappy SOURCES=src/mame/namco/mappy.cpp TOOLS=0 USE_QTDEBUG=0 NO_USE_PORTAUDIO=1 NO_USE_PULSEAUDIO=1 NO_USE_PIPEWIRE=1 NO_USE_MIDI=1` |
| dependency | `libsdl2-dev libsdl2-ttf-dev libasound2-dev libxinerama-dev libxi-dev libxrandr-dev libgl-dev libfontconfig-dev` ตรวจด้วย `pkg-config --modversion sdl2 SDL2_ttf alsa xinerama xi xrandr gl fontconfig` |
| เวลาและพื้นที่ | build จากศูนย์ด้วย `-j4` บนเครื่อง 4 CPU ราว 458 วินาทีเฉพาะคอมไพล์ หรือ 617 วินาทีรวม clone clone 212 MB, worktree 1.6 GB (ในนั้น `build/` 584 MB) |
| binary | `third_party/mame/mappy` 70,240,128 ไบต์ SHA-256 `1936a8afa0a11a4bdaeefe238118249b936fca0c9a7c584a52f3149981371328` (g++ 13.3 บน Ubuntu 24.04 x86-64 ค่านี้ขึ้นกับคอมไพเลอร์) |
| ROM | CRC ของทั้ง 11 ไฟล์ใน `mappy.zip` ตรงกับ `ROM_START( mappy )` |
| สัญญาอนุญาต | MAME ใช้ GPL-2.0-or-later ซอร์สและ binary อยู่นอก Git และไม่ได้ลิงก์เข้ากับโปรเจกต์ (ดู `third_party/MAME-NOTICE.md`) |

ทดสอบการรันแบบ headless ด้วย `tools/mame/smoke.lua`:

```bash
T=$(mktemp -d)
MAPPY_FRAMES=7800 timeout -s KILL 300 third_party/mame/mappy mappy -rompath . \
    -video none -sound none -nothrottle -skip_gameinfo -noreadconfig \
    -homepath $T -cfg_directory $T/cfg -nvram_directory $T/nvram \
    -autoboot_script tools/mame/smoke.lua
```

ผลที่ได้คือ `smoke: 7800 frames, screen frame_number 7799, 288x224 pixels, time 128.699999999 s` และสถานะ 0 ใช้เวลาจริงราว 2–3 วินาที

## ข้อเท็จจริงของไดรเวอร์และ MAME

| เรื่อง | สิ่งที่พบ |
| --- | --- |
| ไดรเวอร์ | `GAME( 1983, mappy, ... ROT90, "Namco", "Mappy (US)")` ใน `src/mame/namco/mappy.cpp` |
| จอ | `set_raw(MASTER_CLOCK/3, HTOTAL 384, HBEND 0, HBSTART 288, VTOTAL 264, VBEND 0, VBSTART 224)` เฟรมละ 384 × 264 พิกเซลคล็อกที่ 6.144 MHz = 16.5 ms หรือ 25,344 tick ของนาฬิกา 1.536 MHz |
| คาบเฟรมจริง | MAME ตัดคาบพิกเซลให้เป็นจำนวนเต็มของ attosecond คาบเฟรมจึงเป็น 16.499999999932416 ms ถ้าแปลงเวลาเป็น tick ด้วยการปัดเศษ ค่าจะคลาดราว 0.8 tick ที่เฟรม 7,800 |
| เวลา 0 | อยู่ที่ต้น VBlank VBlank ครั้งที่ n (นับจากศูนย์) จึงอยู่ที่เวลา (n + 1) คาบเฟรม |
| callback จบเฟรม | `emu.add_machine_frame_notifier` ทำงานตอนเริ่ม VBlank หลัง MAME วาดภาพและสลับ bitmap สองชุดของจอแล้ว ใน `mame0289` `frame_number` เป็น method (`screen:frame_number()`) และ callback ครั้งที่ n เห็นค่า n |
| ภาพ | `screen:pixels()` คืนพื้นที่มองเห็น 288 × 224 ก่อนหมุน เป็น 32 บิต host-endian `0xAARRGGBB` alpha เป็น 0xFF ทุกพิกเซล เมื่อหมุน 270° (`ROTATE_270` ของ Pillow) จะตรงกับ snapshot 224 × 288 ของ MAME ทุกไบต์ |
| ภาพ ณ callback | เพราะ bitmap สลับแล้ว `pixels()` ใน callback ของ VBlank n จึงได้ภาพของ VBlank n − 1 ตรวจกับ snapshot (ซึ่งใช้ภาพที่เพิ่งวาด) ช่วงเฟรม 600–998 ตรงกันครบ 399 เฟรม และ 20 เฟรมที่ภาพเปลี่ยนไม่ตรงกับ `pixels()` ของ callback เดียวกันเลย |
| `-video none` | ยังวาดภาพทุกเฟรม เพราะยังมี render target ที่มองเห็นจออยู่หนึ่งตัว (`is_live` เป็นจริง) และไม่มีการข้ามเฟรม (frameskip 0) |
| เสียง | ชิป `NAMCO_15XX` ที่ `MASTER_CLOCK/768` = 24 kHz สร้างสตรีมภายในที่ 192 kHz (`INTERNAL_RATE`) แต่ละ voice บวก waveform (−8..7) × volume (0..15) / 1,024 (`MIX_RES` ของ 8 voice) เข้าบัฟเฟอร์ float |
| เสียงจาก Lua | ตั้ง `manager.machine.sounds[":namco"].hook = true` แล้ว `emu.register_sound_update` ได้บัฟเฟอร์เอาต์พุตของสตรีม 15XX ก่อนผ่าน speaker, การปรับระดับเสียง และ resample ใช้ได้แม้ใช้ `-sound none` MAME ส่ง 50 ครั้งต่อวินาทีตามเวลาเสมือน ครั้งแรก 3,841 ตัวอย่าง (ดัชนี 0–3,840) ต่อไปครั้งละ 3,840 ต่อเนื่องกัน ตัวอย่าง i อยู่ที่เวลา i / 192,000 วินาที |
| input | `field:set_value(v)` สั่งปุ่มได้เหมือนคนกด ยังไม่ได้ใช้ |
| ข้อควรระวัง | error ใน callback ของ Lua ไม่หยุด MAME และ MAME อาจไม่ออกเมื่อได้ SIGTERM ในสภาพนั้น สคริปต์จึงต้องออกเองเมื่อเกิด error และตัวเรียกควรหยุดด้วย SIGKILL MAME เขียน `cfg/mappy.cfg` ตอนออกแม้ใช้ `-noreadconfig` จึงต้องใช้ไดเรกทอรี home, cfg และ nvram ใหม่ทุกรอบ เพื่อให้เป็น cold boot ที่ค่า DIP เป็นค่าเริ่มต้นเสมอ ถ้ามีหน้าต่าง MAME จะค้างที่หน้าคำเตือนก่อนโหลดสคริปต์ จึงใช้ `-video none` |

## Trace `MPNF` เวอร์ชัน 2

`tools/mame/trace.lua` รับ `MAPPY_FRAMES` และ `MAPPY_TRACE` ผ่านตัวแปรสภาพแวดล้อม แล้วเขียน record หนึ่งชุดต่อเฟรม โปรแกรมที่ทดสอบต้องเขียนรูปแบบเดียวกันลง stdout เมื่อรันเป็น `PROGRAM --headless N --trace-av` ตัวอ่านอยู่ใน `tools/lib/av_trace.py`

| ส่วน | ขนาด | เนื้อหา (little-endian ทุกค่า) |
| --- | ---: | --- |
| header | 40 ไบต์ | magic `MPNF`, u32 เวอร์ชัน 2, u64 เฟรม, u64 tick ของ raster, u64 tick ของตัวอย่างเสียงแรก, u32 อัตราเสียง 192,000, u32 จำนวนตัวอย่าง 3,168 |
| raster | 258,048 ไบต์ | 288 × 224 พิกเซล `0xAARRGGBB` ก่อนหมุน เรียงแถวจากบนลงล่าง ซ้ายไปขวา |
| PCM | 6,336 ไบต์ | 3,168 ตัวอย่าง signed 16 บิตของสตรีม 15XX ที่ 192 kHz หน่วย 1/1,024 (ผลรวม waveform × volume ทุก voice ในหนึ่งขั้น) |

เส้นเวลา: tick 0 คือต้น VBlank ภาพของเฟรม n ถ่าย ณ VBlank n ที่ tick 25,344 (n + 1) เสียงของเฟรม n ครอบคลุมตั้งแต่ VBlank n − 1 ถึง VBlank n (tick 25,344 n ถึงก่อน 25,344 (n + 1)) ตัวอย่าง j อยู่ที่ tick 25,344 n + 8 j ตัวอ่านตรวจทุกช่องของ header กับลำดับที่เฟรมมาถึง และไม่เลื่อนเฟรมเอง

วิธีที่สคริปต์ได้ค่าเหล่านี้

- ภาพของ VBlank n อ่านใน callback ของ VBlank n + 1 เพราะการสลับ bitmap
- ทุก callback ตรวจว่าเวลาเท่ากับ (n + 1) × `refresh_attoseconds` พอดี และ `frame_number` เท่ากับ n แล้วจึงเขียน tick เป็น 25,344 (n + 1) ไม่แปลงเวลาด้วยการปัดเศษ
- เสียงตัดตามดัชนี: เฟรม n ใช้ตัวอย่าง 3,168 n ถึง 3,168 n + 3,167 คาบเฟรมที่สั้นกว่า 16.5 ms เล็กน้อยไม่ทำให้ตัวอย่างใดย้ายเฟรม เพราะคลาดกันไม่ถึง 1 ns ตลอด 7,800 เฟรม น้อยกว่าระยะห่างระหว่างตัวอย่าง (5.2 µs) มาก
- ทุกตัวอย่างคูณ 1,024 ต้องเป็นจำนวนเต็ม 16 บิต และจำนวนตัวอย่างสะสมต้องตรงกับเวลาทุกครั้งที่ได้เสียง
- record ถูกเขียนเมื่อได้ทั้งภาพและเสียงครบ สคริปต์จึงรันเกิน VBlank สุดท้ายไปอีกราว 1–2 เฟรม
- ถ้าเกิด error สคริปต์ออกด้วยสถานะ 3 trace ที่สั้นหรือผิดจึงไม่ถูกนับเป็นการรันปกติ

## ค่าอ้างอิงของฉาก `idle`

ค่าในหัวข้อนี้มาจาก MAME สด 7,800 เฟรม ใช้ใน `tests/check_mame_trace.py` ส่วน master `idle` ที่บันทึกไว้ (หัวข้อถัดไป) เก็บเฟรม 0–6,311 SHA-256 ของภาพต่อกันจึงเป็น `d42c2825…` ไม่ใช่ `cacafbe0…`

เปิดเครื่องด้วยค่า DIP เริ่มต้น ไม่กดปุ่ม 7,800 เฟรม (128.7 วินาทีตามนาฬิกาเกม) MAME สองโปรเซสให้ภาพและเสียงตรงกันทุกไบต์

| รายการ | ค่า |
| --- | --- |
| ภาพ | 503,193,600 พิกเซล มีภาพไม่ซ้ำ 3,602 ภาพ SHA-256 ของภาพทุกเฟรมต่อกัน `cacafbe08955c51bbec008d748f9928145367e6ecdc6e268ddf6698a08ade298` |
| เสียง | 24,710,400 ตัวอย่าง มี 898 เฟรมที่มีเสียงต่างจากศูนย์ ช่วงค่า −276 ถึง 240 SHA-256 `6cc8ceb0b0a319cdfee2679a125a8b3327b927d1196aa3cbef6a3646fced7a42` |
| เสียงแรกที่ต่างจากศูนย์ | เฟรม 2,153 ตัวอย่างที่ 68 ในเฟรม (ดัชนีสะสม 6,820,772) tick 54,566,176 ค่า 72 |

จุดตรวจ ตัวเลขคือเฟรมแรกที่เห็นภาพนั้น SHA-256 เต็มอยู่ใน `tests/check_mame_trace.py`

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

จำนวนเฟรมสะสมที่มีเสียงต่างจากศูนย์: 0 ถึงเฟรม 2,152, 1 ที่ 2,154 เฟรม, 314 ที่ 3,600 เฟรม, 883 ที่ 5,700 เฟรม และ 898 ที่ 7,800 เฟรม

## Master ที่บันทึกไว้

รัน MAME ครั้งเดียวต่อฉาก แล้วเก็บผลไว้เทียบ ไม่ต้องรัน MAME ทุกครั้งที่ทดสอบ ตอนนี้เก็บเฉพาะภาพ

| ส่วน | ที่เก็บ | เนื้อหา |
| --- | --- | --- |
| ฉาก | `tests/masters/NAME.yaml` (เข้า Git) | ฉากไม่กดปุ่ม: เพดานจำนวนเฟรม และช่วงที่เก็บ (`from`, `to`) หรือจุดหยุด (`stop`) ฉาก scripted-play: ขั้นตอน `steps` รูปแบบอยู่ใน `tools/lib/play.py` |
| ตัวตรวจสถานการณ์ | `tests/masters/situations.yaml` (เข้า Git) | กรอบบนจอแนวตั้งกับ hash FNV-1a 64 บิตของกรอบนั้นใน raster มี `title` (NAMCO PRESENTS. แถว 5), `credit` (PUSH START BUTTON แถว 11) และ `ready` (PLAYER 1 READY! แถว 17) ตรวจแล้วว่าใน `idle` ตัว `title` ตรงเฉพาะเฟรม 802–1,016 และอีกสองตัวไม่ตรงเลย |
| digest | `tests/masters/NAME.sha256` (เข้า Git) | revision ของ MAME, เฟรมแรกที่เก็บ (`from`), จำนวนเฟรม, SHA-256 ของภาพทุกเฟรมต่อกัน, ของไฟล์ฉาก และของเหตุการณ์ปุ่มที่ใช้จริง ตามด้วย SHA-256 ของภาพแต่ละเฟรมเป็นช่วง |
| เหตุการณ์ปุ่ม | `tests/masters/NAME.inputs` (เข้า Git) | ปุ่มที่กดจริงตอนบันทึก บรรทัดละ `เฟรม ปุ่ม press|release` (เฉพาะฉาก scripted-play) |
| ภาพ | `build/master/NAME/HASH.png` (ไม่เข้า Git) | ภาพไม่ซ้ำแต่ละภาพเป็น PNG RGBA แบบไม่สูญเสียข้อมูล ขนาด 288 × 224 ก่อนหมุน ชื่อไฟล์คือ SHA-256 ของ raster |
| timeline | `tests/masters/NAME.timeline.yaml`, `docs/scenarios/NAME.md` และ `NAME-timeline.png` (เข้า Git) | ช่วงเฟรมของแต่ละฉากย่อย ตารางอธิบาย และภาพตัวอย่าง สร้างด้วย `tools/timeline-sheet.py` |

| ฉาก | เฟรม | สรุป |
| --- | --- | --- |
| `idle` | 0–6,311 (6,312 เฟรม ภาพไม่ซ้ำ 3,203 ภาพ) | ไม่กดปุ่ม หยุดก่อน NAMCO PRESENTS. ครั้งที่สอง คือการบูตบวกโหมดสาธิตหนึ่งรอบ ([timeline](scenarios/idle.md)) |
| `coin-start` | 0–2,999 (ภาพไม่ซ้ำ 1,139 ภาพ เหตุการณ์ปุ่ม 12 รายการ) | หยอดเหรียญเมื่อเห็นไตเติล (มีผลเฟรม 805) กด start เมื่อเห็น PUSH START (870) รอ READY หายแล้วเดินขวา เปิดประตู เดินซ้าย เปิดประตู จากนั้นไม่กดอะไร Mappy น่าจะถูกจับสองครั้ง ([timeline](scenarios/coin-start.md)) |

**จังหวะของปุ่ม (วัดแล้ว)** MAME คัดลอกค่าปุ่มเข้าพอร์ตใน notifier ของ VBlank ที่ทำงานก่อน callback ของ Lua ค่าที่ตั้งใน callback ของ VBlank c จึงเข้าพอร์ตที่ VBlank c + 1 และชิป I/O อ่าน 50 µs หลัง VBlank เหตุการณ์ของเฟรม F (ให้การอ่านปุ่มหลัง VBlank F − 1 เห็น) จึงตั้งใน callback ของ VBlank F − 2 ด้วย `field:set_value` ผลบนจอช้าไปอีกหนึ่งเฟรมตามลักษณะของเกม: หยอดเหรียญสำหรับเฟรม 805 ภาพเริ่มต่างจาก `idle` ที่เฟรม 806 เลื่อนเป็นเฟรม 806 ภาพเริ่มต่างที่ 807

**scripted-play** สคริปต์ถูกแปลงเป็นคำสั่งง่ายๆ (`until [!]NAME LIMIT`, `down`, `up`, `wait`) ให้ `trace.lua` รันทุก VBlank ภาพที่ใช้ตรวจใน callback ของ VBlank c คือภาพของเฟรม c − 1 การกดที่สั่งในตอนนั้นมีผลตั้งแต่เฟรม c + 2 เหตุการณ์ที่กดจริงถูกเขียนออกมาและบันทึกเป็น `NAME.inputs` เล่นเหตุการณ์ชุดนี้เป็นลำดับเฟรมตายตัวแล้วได้ภาพตรงกับตอนรันสคริปต์ทุกเฟรม ถ้าฉากจบขณะที่สคริปต์ยังมีขั้นค้าง การบันทึกล้มเหลว

**sound hook ของ MAME รั่ว** ใน `mame0289` ทุกครั้งที่ MAME ส่งเสียงให้ Lua ผ่าน `register_sound_update` ตารางที่สร้างไม่ถูกปล่อย หน่วยความจำของ Lua โตราว 100 KB ต่อเฟรมแม้ callback ไม่ทำอะไร (6,000 เฟรมราว 1.1 GB) `master-record` จึงปิด hook (`MAPPY_AUDIO=0`) record มี 0 Hz และ 0 ตัวอย่าง ใช้หน่วยความจำคงที่ราว 43 MB ส่วน `pixel-diff --live-mame` และ `check_mame_trace.py` ยังเปิด hook เพราะรันสั้น

| เครื่องมือ | หน้าที่ |
| --- | --- |
| `tools/master-record.py NAME` และ `--scripted-play NAME` | รัน MAME ที่ไม่แก้ไขครั้งเดียวตามไฟล์ฉาก เขียนภาพที่ยังไม่มี อ่านภาพไม่ซ้ำทุกภาพกลับมาตรวจ แล้วเทียบ digest, hash ของไฟล์ฉาก และเหตุการณ์ปุ่มกับที่อยู่ใน Git ถ้าต่างจะบอกสิ่งแรกที่ต่างและคืนสถานะ 1 ส่วน `--update` บันทึกใหม่และลบภาพที่ไม่ใช้แล้ว ใช้ตัวเลือก `--scripted-play` ให้ตรงกับชนิดของฉาก `idle` ใช้ราว 15 วินาทีเมื่อมีภาพอยู่แล้ว |
| `tools/lib/master.py`, `tools/lib/play.py` | อ่านไฟล์ digest และ PNG / อ่านไฟล์ฉาก ตัวตรวจสถานการณ์ แปลงสคริปต์ และอ่านเหตุการณ์ปุ่ม |
| `tools/pixel-diff.py --program PROGRAM [--master NAME] [--master-start M] [--from A --to B \| --checkpoint ID]` | เทียบภาพกับ master ที่บันทึกไว้ รันโปรแกรมด้วย `--headless N --trace-av --input FILE` โดย `--master-start M` ผูกเฟรม `0` ของโปรแกรมเข้ากับเฟรม `M` ของ master (และเลื่อนเลขเฟรมปุ่มกดใน `FILE` ลบด้วย `M`) เฟรมนอกช่วงที่เลือกอ่านและตรวจ header แต่ไม่เทียบพิกเซล ปฏิเสธเมื่อไฟล์ฉากหรือไฟล์เหตุการณ์ถูกแก้หลังบันทึก รายงานพิกเซลแรกที่ต่าง หรือ digest ถ้าไม่มีภาพ `--live-mame` รัน MAME สดแทน สถานะออก 0, 1, 2 ตามเดิม |
| `tools/master-replay.py` | โปรแกรมแทนที่ส่งภาพของ master เป็น trace (เสียงเงียบ) แทรกความผิดได้ รับ `--input` แต่ไม่ใช้ |
| `tools/timeline-sheet.py NAME` | สร้างตาราง timeline และภาพตัวอย่างจาก `NAME.timeline.yaml` |
| `tools/rom-probe.py {dasm,trace,watch,ram}` | รัน MAME ด้วย `-debug -debugger none` และ `tools/mame/probe.lua` เพื่อถอดคำสั่ง บันทึก trace เฝ้าดู RAM และถ่ายค่า RAM รายเฟรม เก็บผลดิบนอก Git ใน `build/probe/` และตรวจภาพเฟรมท้ายเทียบกับ master อัตโนมัติ `watch --poke FRAME:ADDR=VAL` ตั้งค่าไบต์ก่อนเฟรมนั้นเพื่อพาเกมไปยังสถานะที่ master ไปไม่ถึง (ตรวจภาพเทียบ master เฉพาะเฟรมก่อนตั้งค่า) |
| `tools/asset-rip.py [--update]` | ถอดเฉพาะ assets ที่ใช้งานจริงแยกเป็นหมวดหมู่ใน `assets/` (`sprites/{mappy,goro,meowky,items,item_scores,multipliers}.png`, `ui/{mappy_logo,namco_logo}.png`, `house/{roof,walls,beam,foundation,foundation_caps,door_normal,door_power,door_power_open}.png`, `fonts/mappy.ttf`, `data/boot_sprite_test.tsv`) เทียบ SHA-256 กับ `tests/masters/assets.sha256` และเก็บไฟล์อ้างอิงดิบที่ยังไม่ได้ใช้ (`sprites.png`, `tiles.png`, `palette.json`, `waveforms.wav`) แยกไว้นอก Git ใน `tmp/` |
| `tools/sound-cut.py [--update]` | ตัดเสียงประกอบและเพลงจากสัญญาณ Namco 15XX ของ MAME master (`192 kHz` -> `48 kHz` 16-bit mono WAV) ไว้ใน `assets/audio/` (`sfx_trampoline.wav`, `sfx_microwave.wav`, `sfx_item.wav`) และตรวจ SHA-256 กับ `tests/masters/sounds.sha256` |

## ชุดทดสอบ

| ชุดทดสอบ | สิ่งที่ตรวจ | เวลา |
| --- | --- | ---: |
| `tests/check_mame_trace.py` | MAME สดหนึ่งรอบได้ digest ภาพและเสียงตรงกับค่าอ้างอิง alpha, จอดำ, จุดตรวจ, เสียงแรก และหน่วยความจำของตัวอ่านไม่เพิ่มตามจำนวนเฟรม trace ที่สั้น ยาว หรือสคริปต์ล้มเหลว ต้องเป็น `TraceError` และ MAME สดต้องตรงกับ master ที่บันทึกไว้ทั้งภาพและเสียงตลอด 2,153 เฟรมแรก `--twice` เทียบ MAME สองโปรเซสเพิ่ม ใช้เมื่อเลื่อน revision | ราว 25 วินาที |
| `tests/check_scenarios.py` | งาน B: ตัวตรวจสถานการณ์บน `idle`, `coin-start` เหมือน `idle` จนถึงเฟรม 805 และต่างตั้งแต่ 806, ไฟล์ฉากที่ผิดถูกปฏิเสธ, ไฟล์ฉากหรือเหตุการณ์ที่ถูกแก้ถูกปฏิเสธ ส่วน `--with-mame` เพิ่มการบันทึกซ้ำให้ตรงกับ Git, การเลื่อนเหรียญหนึ่งเฟรมเลื่อนผลหนึ่งเฟรม, สคริปต์ที่รอสถานการณ์ที่ไม่มาต้องล้มเหลว และช่วง `from 3700 to 3800` ตรงกับ `idle` | ราว 5 วินาที / ราว 2 นาที |
| `tests/check_master_av.py` | ตัวเปรียบเทียบกับ master ที่บันทึกไว้ 19 กรณี: ตรงครบ 13 และ 6,312 เฟรม (ทั้งฉาก `idle`), พลิกพิกเซลที่เฟรม 0, 12, 5,000 และ 6,311, รายงานจาก digest เมื่อไม่มีภาพ, สลับเฟรม, tick ผิด, ขาดใน header กลางพิกเซล และกลางตัวอย่างเสียง, ขาดเฟรมสุดท้าย, เกินหนึ่งเฟรม, โปรเซสออกด้วยสถานะ 3 หรือ SIGSEGV, พบค่าต่างแล้วโปรเซสล้ม, และขอเฟรมเกินกว่าที่ master มี ค่าพิกเซลที่คาดหมายอ่านจากภาพด้วย Pillow ไม่ใช่ตัวอ่านของตัวเปรียบเทียบ | ราว 35 วินาที |
| `tests/check_rom_probe.py` | ตรวจอาร์กิวเมนต์ของ `rom-probe`, ตรวจ YAML frontmatter และความสมบูรณ์ของ `knowledge/` และ `knowledge/maps/*.yaml` ส่วน `--with-mame` ตรวจ `dasm`, `trace`, `watch`, `watch --poke` และ `ram` เทียบกับ master ทั้ง `idle` และ `coin-start` | < 1 วินาที / ราว 6 วินาที |
| `tests/check_range_and_assets.py` | ตรวจงาน C (`--master-start`, `--from`, `--to`, `--checkpoint` ของ `pixel-diff`), ตรวจผลของ `asset-rip` และตรวจว่า `reimpl/mappy` เล่นฉากเรียงต่อเนื่องช่วง `410–1,973` (`boot-sprite-test` ถึง `starring`) ตรงกับ master ทุกพิกเซล | ราว 12 วินาที |

## งานที่ยังค้าง

- **เสียงใน master ที่บันทึกไว้** เก็บ digest ของ PCM รายเฟรมไว้ใน Git และข้อมูลดิบไว้นอก Git แบบเดียวกับภาพ ต้องระวังหน่วยความจำรั่วของ sound hook ตอนนี้เทียบเสียงได้เฉพาะเมื่อใช้ `--live-mame`
- **ตัวตรวจสถานการณ์เพิ่ม** เช่น การเล่น การตาย และการผ่านด่าน ซึ่งควรตรวจจาก RAM เมื่อคลังความรู้รู้ตำแหน่งแล้ว
- **บันทึกการเล่นจริง** ด้วย `-record` ของ MAME แล้วแปลงเป็นเหตุการณ์ปุ่ม
